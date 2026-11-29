
import Foundation
import Combine
import CoreBluetooth

// MARK: - BMW protocol profiles

enum BMWKLineProfile: String, CaseIterable, Identifiable {
    case iso9141 = "ISO 9141-2"
    case kwpSlow = "KWP2000 Slow Init"
    case kwpFast = "KWP2000 Fast Init"

    var id: String { rawValue }

    var elmCommand: String {
        switch self {
        case .iso9141: return "ATSP3"
        case .kwpSlow: return "ATSP4"
        case .kwpFast: return "ATSP5"
        }
    }

    var description: String {
        switch self {
        case .iso9141:
            return "ISO 9141-2"
        case .kwpSlow:
            return "KWP2000 с медленной инициализацией"
        case .kwpFast:
            return "KWP2000 с быстрой инициализацией"
        }
    }
}

// MARK: - KWP codec

struct BMWKWPFrame {
    let format: UInt8
    let target: UInt8
    let source: UInt8
    let payload: [UInt8]
    let raw: [UInt8]
}

enum BMWKWPCodecError: Error {
    case emptyPayload
    case payloadTooLong
    case frameTooShort
    case invalidLength
    case invalidChecksum

    var description: String {
        switch self {
        case .emptyPayload:
            return "Пустой KWP2000 payload"
        case .payloadTooLong:
            return "Payload слишком длинный"
        case .frameTooShort:
            return "Кадр слишком короткий"
        case .invalidLength:
            return "Неверная длина кадра"
        case .invalidChecksum:
            return "Неверная контрольная сумма"
        }
    }
}

enum BMWKWPCodec {
    static let testerAddress: UInt8 = 0xF1

    static func makeRequest(
        payload: [UInt8],
        target: UInt8,
        tester: UInt8 = testerAddress
    ) throws -> [UInt8] {
        guard !payload.isEmpty else {
            throw BMWKWPCodecError.emptyPayload
        }

        guard payload.count <= 0x3F else {
            throw BMWKWPCodecError.payloadTooLong
        }

        let format = UInt8(0x80 | payload.count)
        var frame: [UInt8] = [format, target, tester]
        frame.append(contentsOf: payload)
        frame.append(calculateChecksum(frame))

        return frame
    }

    static func calculateChecksum(_ bytes: [UInt8]) -> UInt8 {
        UInt8(bytes.reduce(0) {
            ($0 + Int($1)) & 0xFF
        })
    }

    static func parseFrame(_ bytes: [UInt8]) throws -> BMWKWPFrame {
        guard bytes.count >= 5 else {
            throw BMWKWPCodecError.frameTooShort
        }

        let format = bytes[0]
        let addressMode = format & 0xC0

        guard addressMode == 0x80 || addressMode == 0xC0 else {
            throw BMWKWPCodecError.invalidLength
        }

        let payloadLength = Int(format & 0x3F)

        guard payloadLength > 0 else {
            throw BMWKWPCodecError.invalidLength
        }

        let expectedLength = 3 + payloadLength + 1

        guard bytes.count == expectedLength else {
            throw BMWKWPCodecError.invalidLength
        }

        let receivedChecksum = bytes[bytes.count - 1]
        let calculatedChecksum = calculateChecksum(
            Array(bytes.dropLast())
        )

        guard receivedChecksum == calculatedChecksum else {
            throw BMWKWPCodecError.invalidChecksum
        }

        return BMWKWPFrame(
            format: format,
            target: bytes[1],
            source: bytes[2],
            payload: Array(bytes[3..<(3 + payloadLength)]),
            raw: bytes
        )
    }

    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map {
            String(format: "%02X", $0)
        }
        .joined(separator: " ")
    }
}

// MARK: - Response models

enum BMWKLineResponseStatus {
    case success
    case noData
    case unableToConnect
    case adapterError
    case timeout
    case unknown
}

struct BMWKLineResponse {
    let raw: String
    let lines: [String]
    let status: BMWKLineResponseStatus

    var isSuccessful: Bool {
        status == .success
    }
}

// MARK: - Diagnostic command

private struct BMWDiagnosticCommand {
    let title: String
    let command: String
}

// MARK: - Bluetooth Manager

final class BluetoothManager: NSObject, ObservableObject {

    // MARK: Published state

    @Published private(set) var stateText = "Не подключено"
    @Published private(set) var adapterName = "Адаптер не выбран"
    @Published private(set) var isConnected = false
    @Published private(set) var discoveredNames: [String] = []
    @Published private(set) var gattDetails: [String] = []

    @Published private(set) var obdReady = false
    @Published private(set) var obdLog: [String] = []
    @Published private(set) var obdTestRunning = false

    @Published private(set) var selectedBMWProtocol = "Автоопределение"

    @Published private(set) var additionalChannelStatus =
        "Дополнительный канал не проверен"

    @Published private(set) var adapterInformation: [String] = []

    // MARK: Protocol

    private var selectedProfile: BMWKLineProfile?
    private var lastBMWResponse: BMWKLineResponse?

    // MARK: Bluetooth

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?

    // Selected transport

    private var transportWriteCharacteristic: CBCharacteristic?
    private var transportNotifyCharacteristic: CBCharacteristic?

    // Native vLinker channel.
    // Обнаруживаем, но не отправляем туда команды,
    // пока не подтверждён его протокол.

    private var bmwNativeCharacteristic: CBCharacteristic?

    // Standard BLE OBD UART 18F0

    private var obdWriteCharacteristic: CBCharacteristic?
    private var obdNotifyCharacteristic: CBCharacteristic?

    private var transportNotifyReady = false
    private var transportConfigured = false

    // MARK: UUID

    private let obdServiceUUID = CBUUID(string: "18F0")
    private let obdWriteUUID = CBUUID(string: "2AF1")
    private let obdNotifyUUID = CBUUID(string: "2AF0")

    private let deviceInformationServiceUUID = CBUUID(
        string: "180A"
    )

    private let bmwNativeServiceUUID = CBUUID(
        string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2"
    )

    private let bmwNativeCharacteristicUUID = CBUUID(
        string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"
    )

    // MARK: GATT discovery

    private var discoveredServiceCount = 0
    private var completedServiceDiscovery = Set<String>()

    // MARK: Command engine

    private var commandQueue: [BMWDiagnosticCommand] = []
    private var activeCommand: BMWDiagnosticCommand?
    private var responseBuffer = ""
    private var commandTimeoutID: UUID?

    private var adapterIdentificationCompleted = false

    // MARK: Initialization

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: Logging

    private func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }

    private func log(_ message: String) {
        obdLog.append("[\(timestamp())] \(message)")
    }

    private func hexString(_ data: Data) -> String {
        data.map {
            String(format: "%02X", $0)
        }
        .joined(separator: " ")
    }

    private func logBLE(
        _ direction: String,
        characteristic: CBCharacteristic,
        data: Data
    ) {
        let text = String(data: data, encoding: .utf8) ?? "<не UTF-8>"

        log("""
        BLE \(direction)
        UUID: \(characteristic.uuid.uuidString)
        LENGTH: \(data.count)
        HEX: \(hexString(data))
        TEXT: \(text)
        """)
    }

    private func characteristicProperties(
        _ characteristic: CBCharacteristic
    ) -> String {
        let properties = characteristic.properties
        var flags: [String] = []

        if properties.contains(.read) {
            flags.append("READ")
        }

        if properties.contains(.write) {
            flags.append("WRITE")
        }

        if properties.contains(.writeWithoutResponse) {
            flags.append("WRITE WITHOUT RESPONSE")
        }

        if properties.contains(.notify) {
            flags.append("NOTIFY")
        }

        if properties.contains(.indicate) {
            flags.append("INDICATE")
        }

        return flags.isEmpty
            ? "NO PROPERTIES"
            : flags.joined(separator: ", ")
    }

    // MARK: Device information

    private func deviceInformationName(for uuid: CBUUID) -> String {
        switch uuid.uuidString.uppercased() {
        case "2A24":
            return "Модель адаптера"
        case "2A25":
            return "Серийный номер"
        case "2A27":
            return "Аппаратная версия"
        case "2A28":
            return "Версия прошивки"
        case "2A29":
            return "Производитель"
        default:
            return "Информация устройства"
        }
    }

    private func processDeviceInformation(
        _ characteristic: CBCharacteristic,
        data: Data
    ) {
        let value = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let displayValue: String

        if let value, !value.isEmpty {
            displayValue = value
        } else if data.isEmpty {
            displayValue = "<пустое значение>"
        } else {
            displayValue = hexString(data)
        }

        let name = deviceInformationName(for: characteristic.uuid)
        let line = "\(name): \(displayValue)"

        adapterInformation.removeAll {
            $0.hasPrefix(name + ":")
        }

        adapterInformation.append(line)
        gattDetails.append(line)

        log("DEVICE INFO: \(line)")
    }

    // MARK: Full Diagnostic Report

    var fullDiagnosticReport: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"

        let adapterInfo = adapterInformation.isEmpty
            ? "Информация не получена"
            : adapterInformation.joined(separator: "\n")

        let devices = discoveredNames.isEmpty
            ? "Нет данных"
            : discoveredNames.joined(separator: "\n")

        let gattInfo = gattDetails.isEmpty
            ? "Нет данных"
            : gattDetails.joined(separator: "\n")

        let exchangeLog = obdLog.isEmpty
            ? "Журнал пуст"
            : obdLog.joined(separator: "\n")

        let initialProtocol = adapterInformation.first {
            $0.hasPrefix("ATDP начальный:")
        } ?? "Не получен"

        let initialProtocolNumber = adapterInformation.first {
            $0.hasPrefix("ATDPN начальный:")
        } ?? "Не получен"

        let postOBDProtocol = adapterInformation.first {
            $0.hasPrefix("ATDP после OBD:")
        } ?? "Не получен"

        let postOBDProtocolNumber = adapterInformation.first {
            $0.hasPrefix("ATDPN после OBD:")
        } ?? "Не получен"

        return """
        ==================================================
        BMW LIGHT STUDIO
        ПОЛНЫЙ ДИАГНОСТИЧЕСКИЙ ОТЧЁТ
        ==================================================

        Дата формирования: \(formatter.string(from: Date()))

        ================= СОЕДИНЕНИЕ =================

        Адаптер: \(adapterName)
        Состояние: \(stateText)
        BLE подключён: \(isConnected ? "ДА" : "НЕТ")
        OBD-канал готов: \(obdReady ? "ДА" : "НЕТ")
        Диагностика выполняется: \(obdTestRunning ? "ДА" : "НЕТ")

        ================= ПРОТОКОЛ =================

        Выбранный профиль: \(selectedBMWProtocol)

        ================= ПРОВЕРКА BMW D-BUS =================

        Начальный протокол:
        \(initialProtocol)

        Начальный номер протокола:
        \(initialProtocolNumber)

        Протокол после OBD-запроса:
        \(postOBDProtocol)

        Номер протокола после OBD-запроса:
        \(postOBDProtocolNumber)

        BMW D-Bus: НЕ ПОДТВЕРЖДЁН
        FRM1: НЕ ИДЕНТИФИЦИРОВАН

        ================= ДОПОЛНИТЕЛЬНЫЙ КАНАЛ =================

        \(additionalChannelStatus)

        ================= ИНФОРМАЦИЯ АДАПТЕРА =================

        \(adapterInfo)

        ================= НАЙДЕННЫЕ УСТРОЙСТВА =================

        \(devices)

        ================= GATT / BLE =================

        \(gattInfo)

        ================= ПОЛНЫЙ ЖУРНАЛ ОБМЕНА =================

        \(exchangeLog)

        ================= ИТОГОВЫЙ СТАТУС =================

        BLE: \(isConnected ? "ПОДКЛЮЧЁН" : "НЕ ПОДКЛЮЧЁН")
        Транспорт 18F0: \(obdReady ? "ГОТОВ" : "НЕ ГОТОВ")
        BMW D-Bus: НЕ ПОДТВЕРЖДЁН
        FRM1: НЕ ПРОВЕРЯЛСЯ
        Управление светом: НЕ РЕАЛИЗОВАНО

        ==================================================
        КОНЕЦ ОТЧЁТА
        ==================================================
        """
    }

    // MARK: GATT transport selection

    private func configureTransportIfReady() {
        guard !transportConfigured else {
            return
        }

        guard let peripheral = connectedPeripheral,
              let services = peripheral.services else {
            return
        }

        guard completedServiceDiscovery.count >= services.count else {
            return
        }

        transportConfigured = true

        if bmwNativeCharacteristic != nil {
            additionalChannelStatus =
                "Нативный канал обнаружен, протокол не проверен"

            log("NATIVE CHANNEL FOUND: без записи")
        } else {
            additionalChannelStatus =
                "Нативный канал не найден"
        }

        guard let tx = obdWriteCharacteristic,
              let rx = obdNotifyCharacteristic else {
            obdReady = false
            stateText = "BLE подключён, канал 18F0 не найден"

            log("ОШИБКА: 18F0 TX/RX НЕ НАЙДЕН")
            return
        }

        let canWrite =
            tx.properties.contains(.write)
            || tx.properties.contains(.writeWithoutResponse)

        guard canWrite,
              rx.properties.contains(.notify) else {
            obdReady = false
            stateText =
                "Канал 18F0 не поддерживает нужные операции"

            log("ОШИБКА: НЕПОДХОДЯЩИЕ СВОЙСТВА 18F0")
            return
        }

        transportWriteCharacteristic = tx
        transportNotifyCharacteristic = rx

        additionalChannelStatus =
            "Для ELM выбран канал 18F0"

        log("ВЫБРАН КАНАЛ 18F0")
        log("TX: \(tx.uuid.uuidString)")
        log("RX: \(rx.uuid.uuidString)")
        log("Включаю уведомления RX")

        peripheral.setNotifyValue(true, for: rx)
    }

    // MARK: Safe GATT reading

    func readAdapterInformation() {
        guard let peripheral = connectedPeripheral,
              peripheral.state == .connected else {
            log("READ: адаптер не подключён")
            return
        }

        guard let services = peripheral.services else {
            log("READ: сервисы ещё не обнаружены")
            peripheral.discoverServices(nil)
            return
        }

        log("========== GATT READ ==========")

        for service in services {
            guard service.uuid == deviceInformationServiceUUID,
                  let characteristics = service.characteristics else {
                continue
            }

            for characteristic in characteristics
            where characteristic.properties.contains(.read) {
                log("READ REQUEST: \(characteristic.uuid.uuidString)")
                peripheral.readValue(for: characteristic)
            }
        }

        log("Чтение стандартной информации адаптера запрошено")
        log("===============================")
    }

    func readAdditionalChannel() {
        guard let peripheral = connectedPeripheral,
              peripheral.state == .connected else {
            log("Дополнительный канал: адаптер не подключён")
            return
        }

        guard let characteristic = bmwNativeCharacteristic else {
            log("Дополнительный канал не найден")
            additionalChannelStatus = "Характеристика не найдена"
            return
        }

        guard characteristic.properties.contains(.read) else {
            log("Дополнительный канал не поддерживает READ")
            additionalChannelStatus = "READ не поддерживается"
            return
        }

        log("Повторное чтение характеристики vLinker")
        peripheral.readValue(for: characteristic)
    }

    // MARK: Protocol selection

    func selectBMWProtocol(_ profile: BMWKLineProfile) {
        selectedProfile = profile
        selectedBMWProtocol = profile.rawValue
        lastBMWResponse = nil

        log("Выбран профиль: \(profile.rawValue)")
        log("Профиль сохранён. Команда автомобилю не отправлялась.")
        log("Фактическое переключение протокола не выполнялось.")
    }

    func resetBMWProtocol() {
        selectedProfile = nil
        selectedBMWProtocol = "Автоопределение"
        lastBMWResponse = nil

        log("Выбор профиля сброшен")
    }

    // MARK: Local codec test

    func runBMWKWPCodecSelfTest() {
        log("========== BMW KWP LOCAL TEST ==========")

        do {
            let target: UInt8 = 0x72

            let request = try BMWKWPCodec.makeRequest(
                payload: [0x1A, 0x80],
                target: target
            )

            log("TX FIXTURE: \(BMWKWPCodec.hex(request))")

            var response: [UInt8] = [
                0x82,
                BMWKWPCodec.testerAddress,
                target,
                0x5A,
                0x80
            ]

            response.append(
                BMWKWPCodec.calculateChecksum(response)
            )

            let parsed = try BMWKWPCodec.parseFrame(response)

            log("RX FIXTURE: \(BMWKWPCodec.hex(parsed.raw))")
            log("PAYLOAD: \(BMWKWPCodec.hex(parsed.payload))")
            log("CHECKSUM: OK")
            log("LOCAL TEST PASSED")

        } catch let error as BMWKWPCodecError {
            log("KWP ERROR: \(error.description)")
        } catch {
            log("KWP ERROR: \(error.localizedDescription)")
        }

        log("Это локальный тест. В автомобиль ничего не отправлялось.")
        log("========================================")
    }

    // MARK: Adapter identification

    func identifyOBDAdapter() {
        guard isConnected else {
            log("Проверка невозможна: адаптер не подключён")
            return
        }

        guard !obdTestRunning else {
            log("Диагностика уже выполняется")
            return
        }

        guard transportNotifyReady,
              transportWriteCharacteristic != nil,
              transportNotifyCharacteristic != nil else {
            log("Канал 18F0 ещё не готов")
            return
        }

        obdTestRunning = true
        adapterIdentificationCompleted = false

        // Удаляем предыдущие результаты проверки протокола,
        // чтобы не перепутать старые и новые измерения.

        adapterInformation.removeAll {
            $0.hasPrefix("ATDP начальный:")
            || $0.hasPrefix("ATDPN начальный:")
            || $0.hasPrefix("ATDP после OBD:")
            || $0.hasPrefix("ATDPN после OBD:")
        }

        commandQueue = [
            BMWDiagnosticCommand(
                title: "Сброс адаптера",
                command: "ATZ"
            ),
            BMWDiagnosticCommand(
                title: "Отключение эха",
                command: "ATE0"
            ),
            BMWDiagnosticCommand(
                title: "Отключение переносов строк",
                command: "ATL0"
            ),
            BMWDiagnosticCommand(
                title: "Формат пробелов",
                command: "ATS0"
            ),
            BMWDiagnosticCommand(
                title: "Заголовки",
                command: "ATH1"
            ),
            BMWDiagnosticCommand(
                title: "Автоопределение протокола",
                command: "ATSP0"
            ),
            BMWDiagnosticCommand(
                title: "Идентификация адаптера",
                command: "ATI"
            ),
            BMWDiagnosticCommand(
                title: "Начальный протокол",
                command: "ATDP"
            ),
            BMWDiagnosticCommand(
                title: "Начальный номер протокола",
                command: "ATDPN"
            ),
            BMWDiagnosticCommand(
                title: "Стандартный OBD-запрос",
                command: "0100"
            ),
            BMWDiagnosticCommand(
                title: "Протокол после OBD",
                command: "ATDP"
            ),
            BMWDiagnosticCommand(
                title: "Номер протокола после OBD",
                command: "ATDPN"
            )
        ]

        log("")
        log("========== НАЧАЛО ПРОВЕРКИ ==========")
        log("Адаптер: \(adapterName)")
        log("Канал: 18F0")
        log("Нативный E781: не используется")
        log("FRM1: команды не отправляются")
        log("После OBD-запроса будет повторно проверен протокол")

        sendNextCommand()
    }

    // MARK: Command queue

    private func sendNextCommand() {
        guard obdTestRunning else {
            return
        }

        guard !commandQueue.isEmpty else {
            finishIdentification()
            return
        }

        guard let peripheral = connectedPeripheral,
              let characteristic = transportWriteCharacteristic else {
            log("ОШИБКА: BLE-соединение потеряно")
            finishIdentification()
            return
        }

        let command = commandQueue.removeFirst()

        activeCommand = command
        responseBuffer = ""

        log("")
        log("TX [\(command.title)]: \(command.command)")

        let data = Data((command.command + "\r").utf8)

        let writeType: CBCharacteristicWriteType

        if characteristic.properties.contains(.write) {
            writeType = .withResponse
        } else if characteristic.properties.contains(.writeWithoutResponse) {
            writeType = .withoutResponse
        } else {
            log("ОШИБКА: WRITE не поддерживается")
            finishIdentification()
            return
        }

        peripheral.writeValue(
            data,
            for: characteristic,
            type: writeType
        )

        let timeoutID = UUID()
        commandTimeoutID = timeoutID

        let timeout: TimeInterval

        switch command.command {
        case "ATZ":
            timeout = 15
        case "0100":
            timeout = 12
        default:
            timeout = 7
        }

        DispatchQueue.main.asyncAfter(
            deadline: .now() + timeout
        ) { [weak self] in
            guard let self,
                  self.commandTimeoutID == timeoutID,
                  self.activeCommand != nil else {
                return
            }

            self.handleCommandTimeout()
        }
    }

    private func handleCommandTimeout() {
        guard let command = activeCommand else {
            return
        }

        log("TIMEOUT: \(command.command)")

        if !responseBuffer.isEmpty {
            log("ЧАСТИЧНЫЙ ОТВЕТ: \(responseBuffer)")
        } else {
            log("Ответ не получен")
        }

        lastBMWResponse = BMWKLineResponse(
            raw: responseBuffer,
            lines: [],
            status: .timeout
        )

        activeCommand = nil
        commandTimeoutID = nil
        responseBuffer = ""

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.3
        ) { [weak self] in
            self?.sendNextCommand()
        }
    }

    // MARK: Response parsing

    private func responseStatusText(
        _ status: BMWKLineResponseStatus
    ) -> String {
        switch status {
        case .success:
            return "УСПЕШНЫЙ ОТВЕТ"
        case .noData:
            return "НЕТ ДАННЫХ"
        case .unableToConnect:
            return "НЕ УДАЛОСЬ ПОДКЛЮЧИТЬСЯ"
        case .adapterError:
            return "ОШИБКА АДАПТЕРА"
        case .timeout:
            return "ТАЙМАУТ"
        case .unknown:
            return "НЕИЗВЕСТНЫЙ ОТВЕТ"
        }
    }

    private func normalizedResponseLines(_ raw: String) -> [String] {
        raw.uppercased()
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: ">", with: "")
            .components(separatedBy: .newlines)
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter {
                !$0.isEmpty
            }
    }

    // Разбирает HEX-байты как с пробелами, так и без них.

    private func extractHexBytes(from raw: String) -> [UInt8] {
        let tokens = raw.uppercased()
            .components(separatedBy: .whitespacesAndNewlines)

        var result: [UInt8] = []

        for token in tokens {
            let cleaned = token.filter {
                $0.isHexDigit
            }

            guard !cleaned.isEmpty,
                  cleaned.count.isMultiple(of: 2) else {
                continue
            }

            var index = cleaned.startIndex

            while index < cleaned.endIndex {
                let nextIndex = cleaned.index(index, offsetBy: 2)
                let byteString = String(cleaned[index..<nextIndex])

                if let byte = UInt8(byteString, radix: 16) {
                    result.append(byte)
                }

                index = nextIndex
            }
        }

        return result
    }

    private func containsPositiveOBD0100Response(_ raw: String) -> Bool {
        let bytes = extractHexBytes(from: raw)

        guard bytes.count >= 2 else {
            return false
        }

        for index in 0..<(bytes.count - 1) {
            if bytes[index] == 0x41,
               bytes[index + 1] == 0x00 {
                return true
            }
        }

        return false
    }

    private func parseBMWResponse(
        _ raw: String,
        command: String
    ) -> BMWKLineResponse {
        let lines = normalizedResponseLines(raw)
        let content = lines.joined(separator: " ")

        let upperCommand = command.uppercased()
        let upperContent = content.uppercased()

        let status: BMWKLineResponseStatus

        if upperContent.contains("UNABLE TO CONNECT")
            || upperContent.contains("UNABLETOCONNECT") {
            status = .unableToConnect

        } else if upperContent.contains("NO DATA")
                    || upperContent.contains("NODATA") {
            status = .noData

        } else if upperContent.contains("BUS ERROR")
                    || upperContent.contains("CAN ERROR")
                    || upperContent.contains("BUFFER FULL")
                    || upperContent.contains("STOPPED")
                    || upperContent.contains("?") {
            status = .adapterError

        } else if upperCommand == "0100" {
            status = containsPositiveOBD0100Response(raw)
                ? .success
                : .unknown

        } else if upperCommand.hasPrefix("AT") {
            if upperContent.contains("OK")
                || upperContent.contains("ELM")
                || (upperCommand == "ATDP" && !upperContent.isEmpty)
                || (upperCommand == "ATDPN" && !upperContent.isEmpty) {
                status = .success
            } else {
                status = .unknown
            }

        } else {
            let bytes = extractHexBytes(from: raw)
            status = bytes.count >= 2 ? .success : .unknown
        }

        let result = BMWKLineResponse(
            raw: raw,
            lines: lines,
            status: status
        )

        lastBMWResponse = result
        return result
    }

    private func handlePromptReceived(raw: String) {
        guard let command = activeCommand else {
            log("RX: приглашение получено без активной команды")
            return
        }

        commandTimeoutID = nil

        let parsed = parseBMWResponse(
            raw,
            command: command.command
        )

        log("RX [\(command.title)]")
        log(raw.isEmpty ? "<пустой ответ>" : raw)
        log("STATUS: \(responseStatusText(parsed.status))")

        // Сохраняем информацию об адаптере.

        if command.command == "ATI" {
            let info = raw.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            if !info.isEmpty {
                adapterInformation.removeAll {
                    $0.hasPrefix("ELM: ")
                }

                adapterInformation.append("ELM: \(info)")
            }
        }

        // Первоначальные и повторные значения ATDP / ATDPN
        // хранятся отдельно.

        if command.command == "ATDP" || command.command == "ATDPN" {
            let value = raw.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            if !value.isEmpty {
                let isPostOBD = command.title.contains("после OBD")

                let informationName: String

                if isPostOBD {
                    informationName = "\(command.command) после OBD"
                } else {
                    informationName = "\(command.command) начальный"
                }

                adapterInformation.removeAll {
                    $0.hasPrefix(informationName + ":")
                }

                adapterInformation.append(
                    "\(informationName): \(value)"
                )

                log("СОХРАНЕНО: \(informationName) = \(value)")
            }
        }

        // Отдельная проверка стандартного OBD-запроса.

        if command.command == "0100" {
            if containsPositiveOBD0100Response(raw) {
                log("ПОЛУЧЕН ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ НА OBD 0100")
                log("Ответ Mode 01 PID 00 подтверждён")
                log("Это подтверждает ответ диагностической сети автомобиля")
                log("Это НЕ подтверждает связь с FRM1")
            } else {
                log("ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ НА OBD 0100 НЕ НАЙДЕН")
            }
        }

        activeCommand = nil
        responseBuffer = ""

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.25
        ) { [weak self] in
            self?.sendNextCommand()
        }
    }

    private func finishIdentification() {
        commandQueue.removeAll()
        activeCommand = nil
        commandTimeoutID = nil
        responseBuffer = ""

        obdTestRunning = false
        adapterIdentificationCompleted = true

        log("")
        log("========== ДИАГНОСТИКА ЗАВЕРШЕНА ==========")
        log("BLE-транспорт 18F0: \(transportNotifyReady ? "ГОТОВ" : "НЕТ")")
        log("Проверка протокола после OBD: завершена")
        log("BMW D-Bus: пока не подтверждён")
        log("FRM1: не идентифицирован")
        log("===========================================")
    }

    // MARK: Bluetooth scanning

    func scan() {
        guard central.state == .poweredOn else {
            stateText = "Включи Bluetooth"
            log("Bluetooth не включён")
            return
        }

        central.stopScan()

        discoveredNames.removeAll()
        peripherals.removeAll()
        gattDetails.removeAll()

        stateText = "Поиск адаптеров…"
        log("Начато BLE-сканирование")

        central.scanForPeripherals(
            withServices: nil,
            options: [
                CBCentralManagerScanOptionAllowDuplicatesKey: false
            ]
        )
    }

    func connectFirstVLinker() {
        guard let match = peripherals.values.first(where: {
            let name = $0.name ?? ""

            return name.localizedCaseInsensitiveContains("vLinker")
                || name.localizedCaseInsensitiveContains("V-LINK")
        }) else {
            stateText = "vLinker не найден. Запусти поиск."
            log("vLinker не найден")
            return
        }

        stateText = "Подключение…"
        log("Подключение к \(match.name ?? "vLinker")")

        central.stopScan()
        match.delegate = self
        central.connect(match, options: nil)
    }

    func disconnect() {
        guard let peripheral = connectedPeripheral else {
            log("Активного соединения нет")
            return
        }

        log("Запрошено отключение BLE")
        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: Log controls

    func clearDiagnosticLog() {
        obdLog.removeAll()
        log("Журнал очищен")
    }

    func clearGATTDetails() {
        gattDetails.removeAll()
        log("Список GATT очищен")
    }

    func refreshGATTServices() {
        guard let peripheral = connectedPeripheral,
              peripheral.state == .connected else {
            log("Адаптер не подключён")
            return
        }

        gattDetails.removeAll()
        adapterInformation.removeAll()

        transportConfigured = false
        transportNotifyReady = false
        obdReady = false

        transportWriteCharacteristic = nil
        transportNotifyCharacteristic = nil

        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil

        completedServiceDiscovery.removeAll()

        log("Повторное обнаружение BLE-сервисов")
        peripheral.discoverServices(nil)
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(
        _ central: CBCentralManager
    ) {
        switch central.state {
        case .poweredOn:
            stateText = "Bluetooth готов"
            log("Bluetooth включён")

        case .poweredOff:
            stateText = "Bluetooth выключен"
            log("Bluetooth выключен")

        case .unauthorized:
            stateText = "Нет разрешения Bluetooth"
            log("Нет разрешения Bluetooth")

        case .unsupported:
            stateText = "Bluetooth недоступен"
            log("Bluetooth не поддерживается")

        case .resetting:
            stateText = "Перезапуск Bluetooth…"
            log("Bluetooth перезапускается")

        case .unknown:
            stateText = "Состояние неизвестно"
            log("Неизвестное состояние Bluetooth")

        @unknown default:
            stateText = "Неизвестное состояние"
            log("Неизвестное состояние Bluetooth")
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        peripherals[peripheral.identifier] = peripheral

        let name = peripheral.name ?? "Неизвестное устройство"

        if !discoveredNames.contains(name) {
            discoveredNames.append(name)
            log("Найдено: \(name), RSSI: \(RSSI)")
        }

        if name.localizedCaseInsensitiveContains("vLinker")
            || name.localizedCaseInsensitiveContains("V-LINK") {
            adapterName = name
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didConnect peripheral: CBPeripheral
    ) {
        isConnected = true
        connectedPeripheral = peripheral

        adapterName = peripheral.name ?? "vLinker"
        peripheral.delegate = self

        obdReady = false
        obdTestRunning = false

        transportWriteCharacteristic = nil
        transportNotifyCharacteristic = nil
        transportNotifyReady = false
        transportConfigured = false

        bmwNativeCharacteristic = nil
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil

        discoveredServiceCount = 0
        completedServiceDiscovery.removeAll()

        adapterInformation.removeAll()
        commandQueue.removeAll()
        activeCommand = nil
        commandTimeoutID = nil
        responseBuffer = ""

        additionalChannelStatus = "Поиск каналов…"

        gattDetails = [
            "BLE-соединение установлено",
            "Устройство: \(adapterName)",
            "ID: \(peripheral.identifier.uuidString)",
            "Запрашиваю сервисы…"
        ]

        stateText = "BLE подключён. Изучаю сервисы…"

        log("BLE СОЕДИНЕНИЕ УСТАНОВЛЕНО")
        log("Устройство: \(adapterName)")
        log("UUID: \(peripheral.identifier.uuidString)")

        peripheral.discoverServices(nil)
    }

    func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        connectedPeripheral = nil
        obdReady = false

        let reason = error?.localizedDescription ?? "неизвестно"
        stateText = "Ошибка подключения: \(reason)"

        log("ОШИБКА ПОДКЛЮЧЕНИЯ: \(reason)")
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        isConnected = false
        obdReady = false
        obdTestRunning = false

        connectedPeripheral = nil

        transportWriteCharacteristic = nil
        transportNotifyCharacteristic = nil
        transportNotifyReady = false
        transportConfigured = false

        bmwNativeCharacteristic = nil
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil

        commandQueue.removeAll()
        activeCommand = nil
        commandTimeoutID = nil
        responseBuffer = ""

        additionalChannelStatus = "Соединение разорвано"
        gattDetails.removeAll()

        stateText = "Соединение разорвано"

        if let error {
            log("BLE ОТКЛЮЧЁН С ОШИБКОЙ: \(error.localizedDescription)")
        } else {
            log("BLE СОЕДИНЕНИЕ ЗАКРЫТО")
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        if let error {
            stateText = "Ошибка BLE-сервисов: \(error.localizedDescription)"
            log("DISCOVER SERVICES ERROR: \(error.localizedDescription)")
            return
        }

        guard let services = peripheral.services,
              !services.isEmpty else {
            stateText = "Сервисы не обнаружены"
            log("BLE: сервисы не обнаружены")
            return
        }

        discoveredServiceCount = services.count
        completedServiceDiscovery.removeAll()

        gattDetails = [
            "Найдено сервисов: \(services.count)"
        ]

        log("Найдено BLE-сервисов: \(services.count)")

        for service in services {
            gattDetails.append(
                "Сервис: \(service.uuid.uuidString)"
            )

            log("GATT SERVICE: \(service.uuid.uuidString)")

            peripheral.discoverCharacteristics(
                nil,
                for: service
            )
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        if let error {
            log("CHARACTERISTICS ERROR: \(error.localizedDescription)")

            completedServiceDiscovery.insert(
                service.uuid.uuidString
            )

            configureTransportIfReady()
            return
        }

        guard let characteristics = service.characteristics else {
            completedServiceDiscovery.insert(
                service.uuid.uuidString
            )

            configureTransportIfReady()
            return
        }

        log(
            "Сервис \(service.uuid): характеристик \(characteristics.count)"
        )

        for characteristic in characteristics {
            let properties = characteristicProperties(characteristic)

            gattDetails.append(
                "• \(characteristic.uuid.uuidString) [\(properties)]"
            )

            log("CHARACTERISTIC: \(characteristic.uuid.uuidString)")
            log("PROPERTIES: \(properties)")

            // Device Information

            if service.uuid == deviceInformationServiceUUID,
               characteristic.properties.contains(.read) {
                peripheral.readValue(for: characteristic)
            }

            // Native vLinker channel: discovery only

            if service.uuid == bmwNativeServiceUUID,
               characteristic.uuid == bmwNativeCharacteristicUUID {
                bmwNativeCharacteristic = characteristic

                additionalChannelStatus =
                    "Нативная характеристика найдена"

                log("VLINKER NATIVE CHARACTERISTIC FOUND")
                log("Запись в нативный канал отключена")
            }

            // Standard BLE OBD UART

            if service.uuid == obdServiceUUID {
                if characteristic.uuid == obdWriteUUID {
                    obdWriteCharacteristic = characteristic
                    log("18F0 TX FOUND")
                }

                if characteristic.uuid == obdNotifyUUID {
                    obdNotifyCharacteristic = characteristic
                    log("18F0 RX FOUND")
                }
            }
        }

        completedServiceDiscovery.insert(
            service.uuid.uuidString
        )

        configureTransportIfReady()
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log(
                "NOTIFY ERROR \(characteristic.uuid): \(error.localizedDescription)"
            )

            transportNotifyReady = false
            obdReady = false

            stateText = "Ошибка включения уведомлений"
            return
        }

        log(
            "NOTIFY \(characteristic.uuid): \(characteristic.isNotifying ? "ON" : "OFF")"
        )

        guard characteristic.uuid == obdNotifyCharacteristic?.uuid else {
            return
        }

        if characteristic.isNotifying {
            transportNotifyReady = true
            obdReady = true

            stateText = "BLE-канал 18F0 готов"
            additionalChannelStatus = "Канал 18F0 готов"

            log("BLE UART 18F0 ГОТОВ")
            log("Это готовность транспорта, не связь с FRM")
        } else {
            transportNotifyReady = false
            obdReady = false

            stateText = "Ожидание BLE-канала"
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log(
                "READ/RX ERROR \(characteristic.uuid): \(error.localizedDescription)"
            )

            if characteristic.uuid == bmwNativeCharacteristicUUID {
                additionalChannelStatus = "Ошибка чтения"
            }

            return
        }

        guard let data = characteristic.value else {
            log("RX: значение отсутствует \(characteristic.uuid)")
            return
        }

        logBLE(
            "RX",
            characteristic: characteristic,
            data: data
        )

        // Device Information

        if characteristic.service?.uuid == deviceInformationServiceUUID {
            processDeviceInformation(
                characteristic,
                data: data
            )

            return
        }

        // Только выбранный RX-канал обрабатывается как текст ELM.

        guard characteristic.uuid == transportNotifyCharacteristic?.uuid else {
            if characteristic.uuid == bmwNativeCharacteristicUUID,
               data.isEmpty {
                additionalChannelStatus = "Пустой ответ на READ"
            }

            return
        }

        guard !data.isEmpty else {
            log("RX: получен пустой пакет")
            return
        }

        guard let text = String(data: data, encoding: .utf8) else {
            log("RX НЕ UTF-8: \(hexString(data))")
            return
        }

        responseBuffer += text

        // Обрабатываем все приглашения, пришедшие в пакете.

        while let promptRange = responseBuffer.range(of: ">") {
            let completeResponse = String(
                responseBuffer[..<promptRange.lowerBound]
            )

            responseBuffer = String(
                responseBuffer[promptRange.upperBound...]
            )

            handlePromptReceived(raw: completeResponse)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log(
                "WRITE ERROR \(characteristic.uuid): \(error.localizedDescription)"
            )
        } else {
            log("WRITE CONFIRMED: \(characteristic.uuid.uuidString)")
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didReadRSSI RSSI: NSNumber,
        error: Error?
    ) {
        if let error {
            log("RSSI ERROR: \(error.localizedDescription)")
        } else {
            log("BLE RSSI: \(RSSI) dBm")
        }
    }
}
