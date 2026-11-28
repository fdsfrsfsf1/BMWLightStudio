
import Foundation
import Combine
import CoreBluetooth

// MARK: - BMW K-Line profiles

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

// MARK: - BMW KWP2000 frame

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
            return "Payload превышает допустимую длину"
        case .frameTooShort:
            return "Кадр слишком короткий"
        case .invalidLength:
            return "Неверная длина KWP2000-кадра"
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

        var frame: [UInt8] = [
            format,
            target,
            tester
        ]

        frame.append(contentsOf: payload)
        frame.append(calculateChecksum(frame))

        return frame
    }

    static func calculateChecksum(_ bytes: [UInt8]) -> UInt8 {
        UInt8(bytes.reduce(0) {
            ($0 + Int($1)) & 0xFF
        })
    }

    static func parseFrame(
        _ bytes: [UInt8]
    ) throws -> BMWKWPFrame {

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

        let payload = Array(bytes[3..<(3 + payloadLength)])

        return BMWKWPFrame(
            format: format,
            target: bytes[1],
            source: bytes[2],
            payload: payload,
            raw: bytes
        )
    }

    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")
    }
}

// MARK: - BMW K-Line response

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

// MARK: - Bluetooth Manager

final class BluetoothManager: NSObject, ObservableObject {

    @Published private(set) var stateText = "Не подключено"
    @Published private(set) var adapterName = "Адаптер не выбран"
    @Published private(set) var isConnected = false
    @Published private(set) var discoveredNames: [String] = []
    @Published private(set) var gattDetails: [String] = []

    @Published private(set) var obdReady = false
    @Published private(set) var obdLog: [String] = []
    @Published private(set) var obdTestRunning = false

    @Published private(set) var selectedBMWProtocol = "Не выбран"

    private var selectedProfile: BMWKLineProfile?
    private var lastBMWResponse: BMWKLineResponse?
    private var bmwProtocolInitialized = false

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?

    private var obdWriteCharacteristic: CBCharacteristic?
    private var obdNotifyCharacteristic: CBCharacteristic?
    private var bmwNativeCharacteristic: CBCharacteristic?

    private let obdServiceUUID = CBUUID(string: "18F0")
    private let obdWriteUUID = CBUUID(string: "2AF1")
    private let obdNotifyUUID = CBUUID(string: "2AF0")

    private let bmwNativeServiceUUID = CBUUID(
        string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2"
    )

    private let bmwNativeCharacteristicUUID = CBUUID(
        string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"
    )

    private var testTask: Task<Void, Never>?
    private var responseBuffer = ""

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Diagnostic response analyzer

    private func appendAnalyzedDiagnosticResponse(_ response: String) {
        let normalized = response
            .uppercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let compact = normalized
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: ">", with: "")

        let label: String
        let explanation: String

        if compact.isEmpty {
            label = "EMPTY"
            explanation = "Пустой ответ"

        } else if [
            "ELM327",
            "VLINKER",
            "OK",
            "SEARCHING...",
            "NODATA",
            "UNABLETOCONNECT",
            "STOPPED",
            "CANERROR",
            "BUSERROR",
            "BUFFERFULL"
        ].contains(where: { compact.contains($0) }) || compact == "?" {
            label = "ADAPTER"
            explanation = "Сообщение или статус адаптера"

        } else if compact.hasPrefix("41")
            || compact.hasPrefix("7F") {
            label = "OBD"
            explanation = "Ответ стандартного OBD-протокола. Связь с FRM1 не подтверждена"

        } else {
            let hexString = compact.replacingOccurrences(
                of: "0X",
                with: ""
            )

            let bytes = parseDiagnosticHex(hexString)

            if bytes.count >= 5,
               (try? BMWKWPCodec.parseFrame(bytes)) != nil {
                label = "POSSIBLE BMW FRAME"
                explanation = "Формат кадра прошёл проверку. FRM1 не подтверждён"
            } else {
                label = "UNKNOWN"
                explanation = "Тип ответа не определён"
            }
        }

        obdLog.append("[\(label)] \(normalized)")
        obdLog.append(explanation)

        trimDiagnosticLog()
    }

    private func parseDiagnosticHex(_ value: String) -> [UInt8] {
        let cleaned = value.filter {
            $0.isHexDigit
        }

        guard cleaned.count >= 2,
              cleaned.count.isMultiple(of: 2) else {
            return []
        }

        var bytes: [UInt8] = []
        var index = cleaned.startIndex

        while index < cleaned.endIndex {
            let nextIndex = cleaned.index(index, offsetBy: 2)

            let byteString = String(cleaned[index..<nextIndex])

            guard let byte = UInt8(byteString, radix: 16) else {
                return []
            }

            bytes.append(byte)
            index = nextIndex
        }

        return bytes
    }

    private func trimDiagnosticLog() {
        if obdLog.count > 200 {
            obdLog.removeFirst(obdLog.count - 200)
        }
    }

    // MARK: - BMW protocol selection

    func selectBMWProtocol(_ profile: BMWKLineProfile) {
        selectedProfile = profile
        selectedBMWProtocol = profile.rawValue
        bmwProtocolInitialized = false
        lastBMWResponse = nil

        obdLog.append("Выбран BMW-протокол: \(profile.rawValue)")
        obdLog.append("Описание: \(profile.description)")
        obdLog.append("Профиль ELM: \(profile.elmCommand)")

        runBMWKWPCodecSelfTest()
    }

    func resetBMWProtocol() {
        selectedProfile = nil
        selectedBMWProtocol = "Не выбран"
        bmwProtocolInitialized = false
        lastBMWResponse = nil

        obdLog.append("BMW-протокол сброшен")
    }

    // MARK: - Offline KWP2000 self-test

    func runBMWKWPCodecSelfTest() {

        obdLog.append("========== BMW KWP2000 TEST ==========")

        do {
            // Адрес 0x72 используется только как тестовый пример.
            // Это не подтверждённый адрес FRM1 данного автомобиля.
            let candidateAddress: UInt8 = 0x72

            // Локальное формирование кадра без передачи в автомобиль.
            let request = try BMWKWPCodec.makeRequest(
                payload: [0x1A, 0x80],
                target: candidateAddress
            )

            obdLog.append(
                "TX FRAME SAMPLE: \(BMWKWPCodec.hex(request))"
            )

            let requestChecksum = request.last ?? 0

            obdLog.append(
                String(
                    format: "TX CHECKSUM: %02X",
                    requestChecksum
                )
            )

            // Синтетический ответ для проверки парсера.
            // Это не ответ реального блока.
            var response: [UInt8] = [
                0x82,
                BMWKWPCodec.testerAddress,
                candidateAddress,
                0x5A,
                0x80
            ]

            response.append(
                BMWKWPCodec.calculateChecksum(response)
            )

            let parsed = try BMWKWPCodec.parseFrame(response)

            obdLog.append(
                "RX FIXTURE: \(BMWKWPCodec.hex(parsed.raw))"
            )

            obdLog.append(
                String(
                    format: "TARGET: %02X SOURCE: %02X",
                    parsed.target,
                    parsed.source
                )
            )

            obdLog.append(
                "PAYLOAD: \(BMWKWPCodec.hex(parsed.payload))"
            )

            obdLog.append("CHECKSUM: OK")
            obdLog.append("KWP2000 CODEC TEST: PASSED")

        } catch let error as BMWKWPCodecError {
            obdLog.append(
                "KWP2000 CODEC ERROR: \(error.description)"
            )
        } catch {
            obdLog.append(
                "KWP2000 CODEC ERROR: \(error.localizedDescription)"
            )
        }

        obdLog.append(
            "Тест локальный. Передачи в автомобиль не было."
        )

        obdLog.append("======================================")
    }

    // MARK: - ELM response parser

    private func parseBMWResponse(_ raw: String) -> BMWKLineResponse {
        let normalized = raw
            .uppercased()
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: ">", with: "")

        let lines = normalized
            .components(separatedBy: .newlines)
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter {
                !$0.isEmpty
            }

        let content = lines.joined(separator: " ")

        let status: BMWKLineResponseStatus

        if content.contains("UNABLE TO CONNECT")
            || content.contains("UNABLETOCONNECT") {
            status = .unableToConnect

        } else if content.contains("NO DATA")
            || content.contains("NODATA") {
            status = .noData

        } else if content.contains("BUS ERROR")
            || content.contains("CAN ERROR")
            || content.contains("BUFFER FULL")
            || content.contains("?") {
            status = .adapterError

        } else if lines.contains(where: {
            $0.range(
                of: "^[0-9A-F]{2}([0-9A-F]{2})+$",
                options: .regularExpression
            ) != nil
        }) {
            status = .success

        } else {
            status = .unknown
        }

        let response = BMWKLineResponse(
            raw: raw,
            lines: lines,
            status: status
        )

        lastBMWResponse = response
        return response
    }

    private func responseStatusText(
        _ status: BMWKLineResponseStatus
    ) -> String {
        switch status {
        case .success:
            return "Получен ответ"
        case .noData:
            return "Нет данных"
        case .unableToConnect:
            return "Не удалось подключиться"
        case .adapterError:
            return "Ошибка адаптера или протокола"
        case .timeout:
            return "Истекло время ожидания"
        case .unknown:
            return "Ответ не распознан"
        }
    }

    // MARK: - Bluetooth

    func scan() {
        guard central.state == .poweredOn else {
            stateText = "Включи Bluetooth"
            return
        }

        discoveredNames.removeAll()
        peripherals.removeAll()
        gattDetails.removeAll()

        stateText = "Поиск адаптеров…"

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
            return
        }

        stateText = "Подключение…"
        central.stopScan()

        match.delegate = self
        central.connect(match, options: nil)
    }

    func disconnect() {
        testTask?.cancel()
        testTask = nil

        guard let peripheral = connectedPeripheral else {
            return
        }

        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: - OBD test

    func identifyOBDAdapter() {
        guard obdReady else {
            obdLog.append("Ошибка: OBD-канал ещё не готов")
            return
        }

        guard !obdTestRunning else {
            obdLog.append("Проверка уже выполняется")
            return
        }

        guard connectedPeripheral != nil,
              obdWriteCharacteristic != nil else {
            obdLog.append("Ошибка: канал отправки не найден")
            return
        }

        guard let profile = selectedProfile else {
            obdLog.append("Ошибка: сначала выбери BMW-протокол")
            return
        }

        obdTestRunning = true
        obdLog.append("Начинаю проверку адаптера")
        obdLog.append("Выбран профиль: \(profile.description)")

        let commands: [(String, UInt64)] = [
            ("ATZ", 5_000_000_000),
            ("ATE0", 3_000_000_000),
            ("ATL0", 3_000_000_000),
            ("ATS0", 3_000_000_000),
            ("ATH1", 3_000_000_000),
            (profile.elmCommand, 5_000_000_000),
            ("ATDP", 3_000_000_000),
            ("ATDPN", 3_000_000_000),
            ("0100", 8_000_000_000)
        ]

        testTask = Task { @MainActor [weak self] in
            guard let self else { return }

            for (command, timeout) in commands {
                if Task.isCancelled {
                    break
                }

                guard self.isConnected,
                      let peripheral = self.connectedPeripheral,
                      let characteristic = self.obdWriteCharacteristic,
                      peripheral.state == .connected else {
                    self.obdLog.append("Ошибка: соединение потеряно")
                    break
                }

                self.responseBuffer = ""
                self.obdLog.append("TX: \(command)")

                let data = Data((command + "\r").utf8)
                let properties = characteristic.properties

                let writeType: CBCharacteristicWriteType

                if properties.contains(.write) {
                    writeType = .withResponse
                } else if properties.contains(.writeWithoutResponse) {
                    writeType = .withoutResponse
                } else {
                    self.obdLog.append("Ошибка: запись не поддерживается")
                    break
                }

                peripheral.writeValue(
                    data,
                    for: characteristic,
                    type: writeType
                )

                let response = await self.waitForPrompt(
                    timeoutNanoseconds: timeout
                )

                if Task.isCancelled {
                    break
                }

                if let response {
                    let cleaned = response.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )

                    if !cleaned.isEmpty {
                        self.obdLog.append("RX: \(cleaned)")

                        self.appendAnalyzedDiagnosticResponse(cleaned)

                        let parsed = self.parseBMWResponse(cleaned)

                        self.obdLog.append(
                            "Анализ OBD: \(self.responseStatusText(parsed.status))"
                        )
                    }

                    self.processOBDResponse(cleaned)

                } else {
                    self.obdLog.append(
                        "TIMEOUT: \(command) — ответ не получен"
                    )
                }
            }

            self.obdTestRunning = false
            self.testTask = nil

            self.obdLog.append("Проверка завершена")
            self.obdLog.append(
                "0100 проверяет стандартный OBD, не FRM"
            )
        }
    }

    // MARK: - Wait for ELM327 prompt

    private func waitForPrompt(
        timeoutNanoseconds: UInt64
    ) async -> String? {

        let start = DispatchTime.now().uptimeNanoseconds

        while !Task.isCancelled {
            if let promptIndex = responseBuffer.firstIndex(of: ">") {
                let endIndex = responseBuffer.index(after: promptIndex)
                let response = String(responseBuffer[..<endIndex])

                responseBuffer = String(responseBuffer[endIndex...])
                return response
            }

            let elapsed = DispatchTime.now().uptimeNanoseconds - start

            if elapsed >= timeoutNanoseconds {
                let partial = responseBuffer
                responseBuffer = ""

                if !partial.isEmpty {
                    obdLog.append("Частичный ответ: \(partial)")
                    appendAnalyzedDiagnosticResponse(partial)
                }

                return nil
            }

            try? await Task.sleep(nanoseconds: 20_000_000)
        }

        responseBuffer = ""
        return nil
    }

    // MARK: - OBD response

    private func processOBDResponse(_ text: String) {
        let normalized = text
            .uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: ">", with: "")

        if normalized.contains("4100") {
            stateText = "Ответ автомобиля на OBD-запрос получен"

        } else if normalized.contains("NODATA") {
            stateText = "Адаптер отвечает, данных от ЭБУ нет"

        } else if normalized.contains("UNABLETOCONNECT") {
            stateText = "Не удалось подключиться к ЭБУ"

        } else if normalized.contains("CANERROR") {
            stateText = "Ошибка CAN-соединения"
        }
    }

    // MARK: - Additional BLE channel

    private func inspectAdditionalChannel(
        _ peripheral: CBPeripheral,
        characteristic: CBCharacteristic
    ) {
        bmwNativeCharacteristic = characteristic

        gattDetails.append("Дополнительный BLE-канал найден")
        gattDetails.append("UUID: \(characteristic.uuid.uuidString)")

        let properties = characteristic.properties

        if properties.contains(.read) {
            gattDetails.append("Запрашиваю чтение дополнительного канала")
            peripheral.readValue(for: characteristic)
        }

        if properties.contains(.notify) || properties.contains(.indicate) {
            gattDetails.append("Включаю уведомления дополнительного канала")
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    private func logAdditionalData(
        _ characteristic: CBCharacteristic
    ) {
        guard let data = characteristic.value else {
            return
        }

        let hex = data.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")

        let utf8 = String(data: data, encoding: .utf8) ?? "не UTF-8"

        obdLog.append(
            """
            Дополнительный BLE RX
            UUID: \(characteristic.uuid.uuidString)
            HEX: \(hex)
            TEXT: \(utf8)
            """
        )

        appendAnalyzedDiagnosticResponse(hex)
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "Bluetooth готов"
        case .poweredOff:
            stateText = "Bluetooth выключен"
        case .unauthorized:
            stateText = "Нет разрешения Bluetooth"
        case .unsupported:
            stateText = "Bluetooth недоступен"
        case .resetting:
            stateText = "Перезапуск Bluetooth…"
        case .unknown:
            stateText = "Состояние неизвестно"
        @unknown default:
            stateText = "Неизвестное состояние"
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

        gattDetails = [
            "Соединение BLE установлено",
            "Запрашиваю список сервисов…"
        ]

        stateText = "BLE подключён. Изучаю сервисы…"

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

        stateText = "Ошибка подключения: \(error?.localizedDescription ?? "неизвестно")"
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        testTask?.cancel()
        testTask = nil

        isConnected = false
        obdReady = false
        obdTestRunning = false

        connectedPeripheral = nil
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil

        responseBuffer = ""
        gattDetails.removeAll()

        stateText = "Соединение разорвано"
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        if let error {
            stateText = "Ошибка чтения BLE-сервисов: \(error.localizedDescription)"
            gattDetails.append("Ошибка: \(error.localizedDescription)")
            return
        }

        guard let services = peripheral.services,
              !services.isEmpty else {
            stateText = "BLE подключён, сервисы не обнаружены"
            return
        }

        gattDetails = ["Найдено сервисов: \(services.count)"]

        for service in services {
            gattDetails.append("Сервис: \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        if let error {
            gattDetails.append(
                "Ошибка характеристик: \(error.localizedDescription)"
            )
            return
        }

        guard let characteristics = service.characteristics else {
            return
        }

        for characteristic in characteristics {
            let properties = characteristic.properties
            var flags: [String] = []

            if properties.contains(.read) {
                flags.append("read")
            }
            if properties.contains(.write) {
                flags.append("write")
            }
            if properties.contains(.writeWithoutResponse) {
                flags.append("writeWithoutResponse")
            }
            if properties.contains(.notify) {
                flags.append("notify")
            }
            if properties.contains(.indicate) {
                flags.append("indicate")
            }

            gattDetails.append(
                "• \(characteristic.uuid.uuidString) [\(flags.joined(separator: ", "))]"
            )

            if service.uuid == bmwNativeServiceUUID,
               characteristic.uuid == bmwNativeCharacteristicUUID {
                inspectAdditionalChannel(
                    peripheral,
                    characteristic: characteristic
                )
            }
        }

        guard service.uuid == obdServiceUUID else {
            return
        }

        for characteristic in characteristics {
            if characteristic.uuid == obdWriteUUID {
                obdWriteCharacteristic = characteristic
                gattDetails.append("Канал отправки 2AF1 найден")
            }

            if characteristic.uuid == obdNotifyUUID {
                obdNotifyCharacteristic = characteristic
                gattDetails.append("Включаю уведомления 2AF0")
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            let message = "Ошибка уведомлений \(characteristic.uuid): \(error.localizedDescription)"
            gattDetails.append(message)
            obdLog.append(message)

            if characteristic.uuid == obdNotifyUUID {
                obdReady = false
            }

            return
        }

        if characteristic.uuid == obdNotifyUUID {
            if characteristic.isNotifying,
               obdWriteCharacteristic != nil {
                obdReady = true
                stateText = "BLE подключён. OBD-канал готов"
                gattDetails.append("Уведомления 2AF0 включены")
            }
        }

        if characteristic.uuid == bmwNativeCharacteristicUUID {
            gattDetails.append(
                characteristic.isNotifying
                    ? "Дополнительные уведомления включены"
                    : "Дополнительные уведомления выключены"
            )
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            let message = "Ошибка RX \(characteristic.uuid): \(error.localizedDescription)"
            obdLog.append(message)
            gattDetails.append(message)
            return
        }

        guard let data = characteristic.value else {
            return
        }

        if characteristic.uuid == obdNotifyUUID {
            guard let text = String(data: data, encoding: .utf8) else {
                let hex = data.map {
                    String(format: "%02X", $0)
                }.joined(separator: " ")

                obdLog.append("OBD RX HEX: \(hex)")
                appendAnalyzedDiagnosticResponse(hex)
                return
            }

            responseBuffer += text
            return
        }

        if characteristic.uuid == bmwNativeCharacteristicUUID {
            logAdditionalData(characteristic)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            obdLog.append("Ошибка TX: \(error.localizedDescription)")
        }
    }
}
