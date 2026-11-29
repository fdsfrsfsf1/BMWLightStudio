
import Foundation
import Combine
import CoreBluetooth

// MARK: - BMW K-Line profiles
// Оставлены для совместимости с существующим интерфейсом.
// Пока не используются для отправки команд в автомобиль.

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
        case .iso9141: return "ISO 9141-2"
        case .kwpSlow: return "KWP2000 с медленной инициализацией"
        case .kwpFast: return "KWP2000 с быстрой инициализацией"
        }
    }
}

// MARK: - BMW KWP2000 frame
// Только локальный тест кодека. Не является подтверждённым
// протоколом обмена с FRM1 конкретного автомобиля.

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
        case .emptyPayload: return "Пустой KWP2000 payload"
        case .payloadTooLong: return "Payload превышает допустимую длину"
        case .frameTooShort: return "Кадр слишком короткий"
        case .invalidLength: return "Неверная длина KWP2000-кадра"
        case .invalidChecksum: return "Неверная контрольная сумма"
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
        let calculatedChecksum = calculateChecksum(Array(bytes.dropLast()))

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
        bytes.map { String(format: "%02X", $0) }
            .joined(separator: " ")
    }
}

// MARK: - BMW response models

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

    // MARK: Published state

    @Published private(set) var stateText = "Не подключено"
    @Published private(set) var adapterName = "Адаптер не выбран"
    @Published private(set) var isConnected = false
    @Published private(set) var discoveredNames: [String] = []
    @Published private(set) var gattDetails: [String] = []

    @Published private(set) var obdReady = false
    @Published private(set) var obdLog: [String] = []
    @Published private(set) var obdTestRunning = false

    @Published private(set) var selectedBMWProtocol = "Не выбран"

    @Published private(set) var additionalChannelStatus =
        "Дополнительный канал не проверен"

    @Published private(set) var adapterInformation: [String] = []

    // MARK: Protocol selection

    private var selectedProfile: BMWKLineProfile?
    private var lastBMWResponse: BMWKLineResponse?

    // MARK: Bluetooth

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?

    private var obdWriteCharacteristic: CBCharacteristic?
    private var obdNotifyCharacteristic: CBCharacteristic?
    private var bmwNativeCharacteristic: CBCharacteristic?

    private var deviceInformationCharacteristics: [CBCharacteristic] = []

    // MARK: UUID

    private let obdServiceUUID = CBUUID(string: "18F0")
    private let obdWriteUUID = CBUUID(string: "2AF1")
    private let obdNotifyUUID = CBUUID(string: "2AF0")

    private let deviceInformationServiceUUID = CBUUID(string: "180A")

    private let bmwNativeServiceUUID = CBUUID(
        string: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2"
    )

    private let bmwNativeCharacteristicUUID = CBUUID(
        string: "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"
    )

    // MARK: Internal state

    private var responseBuffer = ""

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Logging

    private func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: Date())
    }

    private func log(_ message: String) {
        obdLog.append("[\(timestamp())] \(message)")
        trimDiagnosticLog()
    }

    private func trimDiagnosticLog() {
        if obdLog.count > 300 {
            obdLog.removeFirst(obdLog.count - 300)
        }

        if gattDetails.count > 300 {
            gattDetails.removeFirst(gattDetails.count - 300)
        }
    }

    private func hexString(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }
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

        if properties.contains(.read) { flags.append("READ") }
        if properties.contains(.write) { flags.append("WRITE") }
        if properties.contains(.writeWithoutResponse) {
            flags.append("WRITE WITHOUT RESPONSE")
        }
        if properties.contains(.notify) { flags.append("NOTIFY") }
        if properties.contains(.indicate) { flags.append("INDICATE") }
        if properties.contains(.broadcast) { flags.append("BROADCAST") }
        if properties.contains(.authenticatedSignedWrites) {
            flags.append("SIGNED WRITE")
        }
        if properties.contains(.extendedProperties) {
            flags.append("EXTENDED")
        }

        return flags.isEmpty ? "NO PROPERTIES" : flags.joined(separator: ", ")
    }

    // MARK: - Device information

    private func deviceInformationName(for uuid: CBUUID) -> String {
        switch uuid.uuidString.uppercased() {
        case "2A24": return "Модель адаптера"
        case "2A25": return "Серийный номер"
        case "2A27": return "Аппаратная версия"
        case "2A28": return "Версия прошивки"
        case "2A29": return "Производитель"
        default: return "Информация устройства"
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

        let line = "\(deviceInformationName(for: characteristic.uuid)): \(displayValue)"

        adapterInformation.removeAll {
            $0.hasPrefix(deviceInformationName(for: characteristic.uuid) + ":")
        }

        adapterInformation.append(line)
        gattDetails.append(line)

        log("DEVICE INFO: \(line)")
    }

    // MARK: - Additional channel

    private func inspectAdditionalChannel(
        _ peripheral: CBPeripheral,
        characteristic: CBCharacteristic
    ) {
        bmwNativeCharacteristic = characteristic

        let properties = characteristicProperties(characteristic)

        gattDetails.append("Дополнительный BLE-канал найден")
        gattDetails.append("UUID: \(characteristic.uuid.uuidString)")
        gattDetails.append("Свойства: \(properties)")

        additionalChannelStatus = "Характеристика найдена"

        log("ДОПОЛНИТЕЛЬНЫЙ BLE-КАНАЛ НАЙДЕН")
        log("UUID: \(characteristic.uuid.uuidString)")
        log("Свойства: \(properties)")

        if characteristic.properties.contains(.read) {
            log("Запрашиваю чтение дополнительной характеристики")
            peripheral.readValue(for: characteristic)
        } else {
            log("Дополнительная характеристика не поддерживает READ")
        }

        if characteristic.properties.contains(.notify)
            || characteristic.properties.contains(.indicate) {
            log("Включаю уведомления дополнительной характеристики")
            peripheral.setNotifyValue(true, for: characteristic)
        } else {
            log("Дополнительная характеристика не поддерживает NOTIFY")
        }
    }

    // MARK: - Safe GATT reading

    /// Повторное чтение доступных характеристик.
    /// Метод не отправляет команды в автомобиль.
    func readAdapterInformation() {
        guard let peripheral = connectedPeripheral,
              peripheral.state == .connected else {
            log("ЧТЕНИЕ: адаптер не подключён")
            return
        }

        log("========== GATT READ ==========")

        guard let services = peripheral.services else {
            log("Сервисы ещё не обнаружены")
            peripheral.discoverServices(nil)
            return
        }

        for service in services {
            guard let characteristics = service.characteristics else {
                continue
            }

            for characteristic in characteristics {
                if characteristic.properties.contains(.read) {
                    log("READ REQUEST: \(characteristic.uuid.uuidString)")
                    peripheral.readValue(for: characteristic)
                }
            }
        }

        log("Запросы чтения GATT отправлены")
        log("Это чтение характеристик адаптера, не запрос к FRM")
        log("===============================")
    }

    /// Отдельное повторное чтение дополнительной характеристики.
    /// Никакие данные в неё не записываются.
    func readAdditionalChannel() {
        guard let peripheral = connectedPeripheral,
              peripheral.state == .connected else {
            log("Дополнительный канал: адаптер не подключён")
            return
        }

        guard let characteristic = bmwNativeCharacteristic else {
            log("Дополнительный канал: характеристика ещё не найдена")
            additionalChannelStatus = "Характеристика не найдена"
            return
        }

        guard characteristic.properties.contains(.read) else {
            log("Дополнительный канал не поддерживает чтение")
            additionalChannelStatus = "READ не поддерживается"
            return
        }

        additionalChannelStatus = "Ожидание ответа на READ"
        log("Повторное чтение дополнительного канала")
        peripheral.readValue(for: characteristic)
    }

    // MARK: - Protocol selection

    func selectBMWProtocol(_ profile: BMWKLineProfile) {
        selectedProfile = profile
        selectedBMWProtocol = profile.rawValue
        lastBMWResponse = nil

        log("Выбран профиль: \(profile.rawValue)")
        log("Профиль сохранён для будущей диагностики")
        log("Команды переключения протокола не отправлялись")
    }

    func resetBMWProtocol() {
        selectedProfile = nil
        selectedBMWProtocol = "Не выбран"
        lastBMWResponse = nil

        log("Выбор профиля сброшен")
    }

    // MARK: - Offline KWP self-test

    func runBMWKWPCodecSelfTest() {
        log("========== BMW KWP2000 LOCAL TEST ==========")

        do {
            let candidateAddress: UInt8 = 0x72

            let request = try BMWKWPCodec.makeRequest(
                payload: [0x1A, 0x80],
                target: candidateAddress
            )

            log("TX FRAME SAMPLE: \(BMWKWPCodec.hex(request))")

            var response: [UInt8] = [
                0x82,
                BMWKWPCodec.testerAddress,
                candidateAddress,
                0x5A,
                0x80
            ]

            response.append(BMWKWPCodec.calculateChecksum(response))

            let parsed = try BMWKWPCodec.parseFrame(response)

            log("RX FIXTURE: \(BMWKWPCodec.hex(parsed.raw))")
            log("PAYLOAD: \(BMWKWPCodec.hex(parsed.payload))")
            log("CHECKSUM: OK")
            log("KWP CODEC TEST: PASSED")

        } catch let error as BMWKWPCodecError {
            log("KWP CODEC ERROR: \(error.description)")
        } catch {
            log("KWP CODEC ERROR: \(error.localizedDescription)")
        }

        log("ЛОКАЛЬНЫЙ ТЕСТ. В АВТОМОБИЛЬ НИЧЕГО НЕ ОТПРАВЛЯЛОСЬ.")
        log("===========================================")
    }

    // MARK: - Adapter check

    /// Старое имя метода оставлено для совместимости с HomeView.
    /// Теперь это безопасная проверка GATT, без AT-команд и OBD-запросов.
    func identifyOBDAdapter() {
        guard isConnected else {
            log("Проверка невозможна: адаптер не подключён")
            return
        }

        guard !obdTestRunning else {
            log("Проверка уже выполняется")
            return
        }

        obdTestRunning = true
        log("НАЧАТА БЕЗОПАСНАЯ ПРОВЕРКА BLE/GATT")

        readAdapterInformation()
        readAdditionalChannel()

        obdTestRunning = false

        log("Проверка GATT завершена")
        log("Связь с FRM1 не подтверждена")
        log("Команды в автомобиль не отправлялись")
    }

    // MARK: - Response parser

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
            .filter { !$0.isEmpty }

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

    // MARK: - Bluetooth scanning

    func scan() {
        guard central.state == .poweredOn else {
            stateText = "Включи Bluetooth"
            log("СКАНИРОВАНИЕ: Bluetooth не включён")
            return
        }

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
            log("vLinker не найден среди обнаруженных устройств")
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
            log("Отключение: активного соединения нет")
            return
        }

        log("Запрошено отключение BLE")
        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: - Log controls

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
            log("Невозможно обновить GATT: устройство не подключено")
            return
        }

        gattDetails.removeAll()
        adapterInformation.removeAll()

        log("Повторное обнаружение BLE-сервисов")
        peripheral.discoverServices(nil)
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            stateText = "Bluetooth готов"
            log("Bluetooth включён")

        case .poweredOff:
            stateText = "Bluetooth выключен"
            log("Bluetooth выключен")

        case .unauthorized:
            stateText = "Нет разрешения Bluetooth"
            log("Нет разрешения на использование Bluetooth")

        case .unsupported:
            stateText = "Bluetooth недоступен"
            log("Устройство не поддерживает Bluetooth")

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
            log("Найдено BLE-устройство: \(name), RSSI: \(RSSI)")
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
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil
        deviceInformationCharacteristics.removeAll()
        adapterInformation.removeAll()

        gattDetails = [
            "BLE-соединение установлено",
            "Устройство: \(adapterName)",
            "ID: \(peripheral.identifier.uuidString)",
            "Запрашиваю список сервисов…"
        ]

        stateText = "BLE подключён. Изучаю сервисы…"

        log("BLE СОЕДИНЕНИЕ УСТАНОВЛЕНО")
        log("Устройство: \(adapterName)")
        log("UUID устройства: \(peripheral.identifier.uuidString)")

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
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil
        deviceInformationCharacteristics.removeAll()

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
            stateText = "Ошибка чтения BLE-сервисов: \(error.localizedDescription)"
            gattDetails.append("Ошибка: \(error.localizedDescription)")
            log("ОШИБКА DISCOVER SERVICES: \(error.localizedDescription)")
            return
        }

        guard let services = peripheral.services,
              !services.isEmpty else {
            stateText = "BLE подключён, сервисы не обнаружены"
            log("BLE: сервисы не обнаружены")
            return
        }

        gattDetails = ["Найдено сервисов: \(services.count)"]
        log("Найдено BLE-сервисов: \(services.count)")

        for service in services {
            let uuid = service.uuid.uuidString

            gattDetails.append("Сервис: \(uuid)")
            log("GATT SERVICE: \(uuid)")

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
            log("ОШИБКА DISCOVER CHARACTERISTICS: \(error.localizedDescription)")
            return
        }

        guard let characteristics = service.characteristics else {
            log("Сервис \(service.uuid.uuidString): характеристики отсутствуют")
            return
        }

        log(
            "Сервис \(service.uuid.uuidString): найдено характеристик \(characteristics.count)"
        )

        for characteristic in characteristics {
            let properties = characteristicProperties(characteristic)

            gattDetails.append(
                "• \(characteristic.uuid.uuidString) [\(properties)]"
            )

            log("GATT CHARACTERISTIC: \(characteristic.uuid.uuidString)")
            log("PROPERTIES: \(properties)")

            // Стандартная информация об адаптере.
            if service.uuid == deviceInformationServiceUUID {
                deviceInformationCharacteristics.append(characteristic)

                if characteristic.properties.contains(.read) {
                    log("DEVICE INFO READ: \(characteristic.uuid.uuidString)")
                    peripheral.readValue(for: characteristic)
                }
            }

            // Дополнительный канал vLinker.
            if service.uuid == bmwNativeServiceUUID,
               characteristic.uuid == bmwNativeCharacteristicUUID {
                inspectAdditionalChannel(
                    peripheral,
                    characteristic: characteristic
                )
            }

            // Стандартный BLE OBD-канал.
            if service.uuid == obdServiceUUID {
                if characteristic.uuid == obdWriteUUID {
                    obdWriteCharacteristic = characteristic
                    gattDetails.append("Канал 2AF1 найден")
                    log("OBD TX CHARACTERISTIC НАЙДЕНА: 2AF1")
                }

                if characteristic.uuid == obdNotifyUUID {
                    obdNotifyCharacteristic = characteristic
                    gattDetails.append("Включаю уведомления 2AF0")
                    log("OBD RX CHARACTERISTIC НАЙДЕНА: 2AF0")
                    peripheral.setNotifyValue(true, for: characteristic)
                }
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            let message =
                "Ошибка уведомлений \(characteristic.uuid): \(error.localizedDescription)"

            gattDetails.append(message)
            log(message)

            if characteristic.uuid == obdNotifyUUID {
                obdReady = false
            }

            if characteristic.uuid == bmwNativeCharacteristicUUID {
                additionalChannelStatus = "Ошибка включения Notify"
            }

            return
        }

        log(
            "NOTIFY STATE \(characteristic.uuid.uuidString): \(characteristic.isNotifying ? "ON" : "OFF")"
        )

        if characteristic.uuid == obdNotifyUUID {
            if characteristic.isNotifying,
               obdWriteCharacteristic != nil {
                obdReady = true
                stateText = "BLE подключён. OBD BLE-канал доступен"
                gattDetails.append("Уведомления 2AF0 включены")
                log("OBD BLE-КАНАЛ ДОСТУПЕН")
                log("Это не подтверждает связь с FRM1")
            } else {
                obdReady = false
            }
        }

        if characteristic.uuid == bmwNativeCharacteristicUUID {
            if characteristic.isNotifying {
                additionalChannelStatus = "Notify включён, ожидаю данные"
                gattDetails.append("Дополнительные уведомления включены")
            } else {
                additionalChannelStatus = "Notify выключен"
                gattDetails.append("Дополнительные уведомления выключены")
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            let message =
                "Ошибка READ/RX \(characteristic.uuid): \(error.localizedDescription)"

            log(message)
            gattDetails.append(message)

            if characteristic.uuid == bmwNativeCharacteristicUUID {
                additionalChannelStatus = "Ошибка чтения"
            }

            return
        }

        guard let data = characteristic.value else {
            log("BLE RX: значение отсутствует \(characteristic.uuid.uuidString)")
            return
        }

        logBLE("RX", characteristic: characteristic, data: data)

        // Информация об адаптере.
        if characteristic.service?.uuid == deviceInformationServiceUUID {
            processDeviceInformation(characteristic, data: data)
            return
        }

        // Дополнительная характеристика.
        if characteristic.uuid == bmwNativeCharacteristicUUID {
            if data.isEmpty {
                additionalChannelStatus = "Получено пустое значение"
                log("ADDITIONAL CHANNEL: READ завершён, данных нет")
            } else {
                additionalChannelStatus = "Получены данные: \(data.count) байт"
                log("ADDITIONAL CHANNEL: получены данные")
                log("HEX: \(hexString(data))")
            }

            return
        }

        // Стандартный OBD RX.
        if characteristic.uuid == obdNotifyUUID {
            guard let text = String(data: data, encoding: .utf8) else {
                log("OBD RX HEX: \(hexString(data))")
                return
            }

            responseBuffer += text
            return
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            log(
                "BLE WRITE ERROR \(characteristic.uuid): \(error.localizedDescription)"
            )
        } else {
            log("BLE WRITE CONFIRMED: \(characteristic.uuid.uuidString)")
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
