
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
        case .iso9141: return "ISO 9141-2"
        case .kwpSlow: return "KWP2000 с медленной инициализацией"
        case .kwpFast: return "KWP2000 с быстрой инициализацией"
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

        let expectedLength = 4 + payloadLength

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

    @Published private(set) var selectedBMWProtocol =
        "BMW GT1 / KWP Fast Init"

    @Published private(set) var bmwGT1ProfileReady = false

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

    private func logBLE(
        _ direction: String,
        characteristic: CBCharacteristic,
        data: Data
    ) {
        let hex = data.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")

        let utf8 = String(data: data, encoding: .utf8)
            ?? "<не UTF-8>"

        log("""
        BLE \(direction)
        UUID: \(characteristic.uuid.uuidString)
        LENGTH: \(data.count)
        HEX: \(hex)
        TEXT: \(utf8)
        """)
    }

    private func trimDiagnosticLog() {
        if obdLog.count > 300 {
            obdLog.removeFirst(obdLog.count - 300)
        }

        if gattDetails.count > 300 {
            gattDetails.removeFirst(gattDetails.count - 300)
        }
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

        return flags.isEmpty
            ? "NO PROPERTIES"
            : flags.joined(separator: ", ")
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

        } else if compact.hasPrefix("41") || compact.hasPrefix("7F") {
            label = "OBD"
            explanation = "Ответ диагностического протокола. FRM не подтверждён"

        } else {
            let bytes = parseDiagnosticHex(compact)

            if bytes.count >= 5,
               (try? BMWKWPCodec.parseFrame(bytes)) != nil {
                label = "POSSIBLE BMW FRAME"
                explanation = "KWP-кадр прошёл проверку. Требуется проверка адреса"
            } else {
                label = "UNKNOWN"
                explanation = "Тип ответа не определён"
            }
        }

        log("[\(label)] \(normalized)")
        log(explanation)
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

    // MARK: - BMW protocol selection

    func selectBMWProtocol(_ profile: BMWKLineProfile) {
        selectedProfile = profile
        selectedBMWProtocol = profile.rawValue

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false
        lastBMWResponse = nil

        log("Выбран BMW-протокол: \(profile.rawValue)")
        log("Описание: \(profile.description)")
        log("Профиль ELM: \(profile.elmCommand)")

        runBMWKWPCodecSelfTest()
    }

    func resetBMWProtocol() {
        selectedProfile = nil
        selectedBMWProtocol = "Не выбран"

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false
        lastBMWResponse = nil

        log("BMW-протокол сброшен")
    }

    // MARK: - Offline KWP test

    func runBMWKWPCodecSelfTest() {
        log("========== BMW KWP2000 TEST ==========")

        do {
            let request = try BMWKWPCodec.makeRequest(
                payload: [0x1A, 0x80],
                target: BMWFRM1Diagnostic.targetAddress
            )

            log("TX FRAME SAMPLE: \(BMWKWPCodec.hex(request))")

            var response: [UInt8] = [
                0x82,
                BMWKWPCodec.testerAddress,
                BMWFRM1Diagnostic.targetAddress,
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
            log("KWP2000 CODEC TEST: PASSED")

        } catch let error as BMWKWPCodecError {
            log("KWP2000 CODEC ERROR: \(error.description)")
        } catch {
            log("KWP2000 CODEC ERROR: \(error.localizedDescription)")
        }

        log("Тест локальный. Передачи в автомобиль не было.")
        log("======================================")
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
        testTask?.cancel()
        testTask = nil

        guard let peripheral = connectedPeripheral else {
            log("Отключение: активного соединения нет")
            return
        }

        log("Запрошено отключение BLE")
        central.cancelPeripheralConnection(peripheral)
    }

    // MARK: - Generic ELM command

    private func sendELMCommand(
        _ command: String,
        timeoutNanoseconds: UInt64
    ) async -> String? {

        guard let peripheral = connectedPeripheral,
              let characteristic = obdWriteCharacteristic,
              peripheral.state == .connected else {
            log("TX ERROR: BLE-канал недоступен")
            return nil
        }

        let properties = characteristic.properties

        let writeType: CBCharacteristicWriteType

        if properties.contains(.write) {
            writeType = .withResponse
        } else if properties.contains(.writeWithoutResponse) {
            writeType = .withoutResponse
        } else {
            log("TX ERROR: характеристика не поддерживает запись")
            return nil
        }

        responseBuffer = ""

        let data = Data((command + "\r").utf8)

        log("ELM TX: \(command)")
        logBLE("TX", characteristic: characteristic, data: data)

        peripheral.writeValue(
            data,
            for: characteristic,
            type: writeType
        )

        return await waitForPrompt(
            timeoutNanoseconds: timeoutNanoseconds
        )
    }

    // MARK: - OBD adapter identification

    func identifyOBDAdapter() {
        guard obdReady else {
            log("Ошибка: OBD-канал ещё не готов")
            return
        }

        guard !obdTestRunning else {
            log("Проверка уже выполняется")
            return
        }

        guard connectedPeripheral != nil,
              obdWriteCharacteristic != nil else {
            log("Ошибка: канал отправки не найден")
            return
        }

        selectedProfile = .kwpFast
        selectedBMWProtocol = "BMW GT1 / KWP Fast Init"

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false
        lastBMWResponse = nil

        obdTestRunning = true

        log("========== BMW GT1 PROFILE ==========")
        log("Адаптер: vLinker BM+ / ELM327")
        log("Профиль: KWP Fast Init")
        log("Настройка адаптера. Запросов к FRM пока нет.")

        let commands: [(String, UInt64)] = [
            ("ATE0", 3_000_000_000),
            ("ATL0", 3_000_000_000),
            ("ATS0", 3_000_000_000),
            ("ATH1", 3_000_000_000),
            ("ATSP5", 5_000_000_000),
            ("ATST40", 3_000_000_000),
            ("ATDP", 3_000_000_000),
            ("ATDPN", 3_000_000_000)
        ]

        testTask = Task { @MainActor [weak self] in
            guard let self else { return }

            var replies: [String: String] = [:]

            for (command, timeout) in commands {
                if Task.isCancelled {
                    break
                }

                guard let response = await self.sendELMCommand(
                    command,
                    timeoutNanoseconds: timeout
                ) else {
                    self.log("GT1 TIMEOUT: \(command)")
                    continue
                }

                replies[command] = response
                self.log("GT1 RX \(command): \(response)")
            }

            let protocolSet = (replies["ATSP5"] ?? "")
                .uppercased()
                .contains("OK")

            let timeoutSet = (replies["ATST40"] ?? "")
                .uppercased()
                .contains("OK")

            let protocolNumber = (replies["ATDPN"] ?? "")
                .uppercased()
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")
                .replacingOccurrences(of: ">", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            let protocolDescription = (replies["ATDP"] ?? "")
                .uppercased()

            let reportsKWPFast =
                protocolNumber == "5"
                || protocolNumber == "A5"
                || protocolDescription.contains("KWP FAST")

            self.bmwGT1ProfileReady =
                protocolSet && timeoutSet && reportsKWPFast

            self.bmwProtocolInitialized =
                self.bmwGT1ProfileReady

            if self.bmwGT1ProfileReady {
                self.stateText =
                    "Профиль GT1 настроен. FRM ещё не проверен"

                self.log("GT1 PROFILE: OK")
            } else {
                self.stateText =
                    "Профиль GT1 не подтверждён"

                self.log("GT1 PROFILE: NOT CONFIRMED")
            }

            self.log(
                "Настройка ELM не является подтверждением связи с FRM."
            )

            self.obdTestRunning = false
            self.testTask = nil
        }
    }

    // MARK: - FRM1 read-only diagnostic request

    func probeFRM1ReadOnly() {
        guard isConnected,
              obdReady,
              bmwGT1ProfileReady else {
            log("FRM1: сначала подключи адаптер и настрой KWP Fast Init")
            return
        }

        guard !obdTestRunning else {
            log("FRM1: другая диагностическая операция выполняется")
            return
        }

        obdTestRunning = true
        stateText = "Проверка диагностического адреса FRM..."

        log("========== FRM1 READ-ONLY PROBE ==========")
        log("Целевой адрес: 0x72")
        log("Адрес тестера: 0xF1")
        log("Запрос: KWP2000 1A 80")
        log("Режим: только чтение")

        let expectedFrame =
            BMWFRM1Diagnostic.makeIdentificationFrame()

        log(
            "Ожидаемый кадр: \(BMWKWPCodec.hex(expectedFrame))"
        )

        testTask = Task { @MainActor [weak self] in
            guard let self else { return }

            defer {
                self.obdTestRunning = false
                self.testTask = nil
            }

            let setupCommands = [
                "ATSP5",
                "ATST40",
                "ATH1",
                BMWFRM1Diagnostic.elmHeaderCommand
            ]

            for command in setupCommands {
                if Task.isCancelled {
                    return
                }

                guard let response = await self.sendELMCommand(
                    command,
                    timeoutNanoseconds: 3_000_000_000
                ) else {
                    self.log("FRM SETUP TIMEOUT: \(command)")
                    self.stateText = "Ошибка настройки диагностического запроса"
                    return
                }

                self.log("FRM SETUP RX: \(response)")

                let normalized = response.uppercased()

                if !normalized.contains("OK") {
                    self.log("FRM SETUP FAILED: \(command)")
                    self.stateText = "Адаптер не принял настройку"
                    return
                }
            }

            if Task.isCancelled {
                return
            }

            self.log(
                "FRM TX: \(BMWFRM1Diagnostic.elmRequestCommand)"
            )

            guard let response = await self.sendELMCommand(
                BMWFRM1Diagnostic.elmRequestCommand,
                timeoutNanoseconds: 5_000_000_000
            ) else {
                self.log("FRM RX: тайм-аут, ответ не получен")
                self.stateText = "Ответ от адреса FRM не получен"
                return
            }

            self.log("FRM RAW RESPONSE: \(response)")
            self.appendAnalyzedDiagnosticResponse(response)

            let compact = response
                .uppercased()
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")
                .replacingOccurrences(of: ">", with: "")

            let bytes = self.parseDiagnosticHex(compact)

            guard let frame = try? BMWKWPCodec.parseFrame(bytes) else {
                if compact.contains("NODATA")
                    || compact.contains("UNABLETOCONNECT") {
                    self.stateText = "FRM не ответил на запрос"
                } else {
                    self.stateText =
                        "Получен ответ, но KWP-кадр не подтверждён"
                }

                self.log("FRM: полный корректный KWP-кадр не обнаружен")
                return
            }

            self.log("KWP RX FRAME: \(BMWKWPCodec.hex(frame.raw))")

            self.log(
                String(
                    format: "RESPONSE TARGET: %02X SOURCE: %02X",
                    frame.target,
                    frame.source
                )
            )

            self.log(
                "RESPONSE PAYLOAD: \(BMWKWPCodec.hex(frame.payload))"
            )

            guard frame.target == BMWFRM1Diagnostic.testerAddress,
                  frame.source == BMWFRM1Diagnostic.targetAddress else {
                self.stateText =
                    "Получен KWP-ответ от другого адреса"

                self.log("Адрес ответа не совпал с ожидаемым FRM 0x72")
                return
            }

            if frame.payload.starts(with: [0x5A, 0x80]) {
                self.stateText =
                    "Получен положительный ответ адреса FRM 0x72"

                self.log("FRM ADDRESS 0x72: POSITIVE IDENTIFICATION RESPONSE")

            } else if frame.payload.starts(with: [0x7F, 0x1A]) {
                self.stateText =
                    "Блок 0x72 ответил отрицательно на запрос"

                self.log("FRM ADDRESS 0x72: NEGATIVE RESPONSE")

            } else {
                self.stateText =
                    "Блок 0x72 ответил. Требуется анализ идентификации"

                self.log("Ответ от адреса 0x72 получен, payload требует разбора")
            }

            self.log("==========================================")
        }
    }

    // MARK: - Wait for ELM prompt

    private func waitForPrompt(
        timeoutNanoseconds: UInt64
    ) async -> String? {

        let start = DispatchTime.now().uptimeNanoseconds

        while !Task.isCancelled {
            if let promptIndex = responseBuffer.firstIndex(of: ">") {
                let endIndex = responseBuffer.index(
                    after: promptIndex
                )

                let response = String(
                    responseBuffer[..<endIndex]
                )

                responseBuffer = String(
                    responseBuffer[endIndex...]
                )

                return response
            }

            let elapsed =
                DispatchTime.now().uptimeNanoseconds - start

            if elapsed >= timeoutNanoseconds {
                let partial = responseBuffer
                responseBuffer = ""

                if !partial.isEmpty {
                    log("Частичный ответ: \(partial)")
                    appendAnalyzedDiagnosticResponse(partial)
                }

                return nil
            }

            try? await Task.sleep(
                nanoseconds: 20_000_000
            )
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
        gattDetails.append(
            "UUID: \(characteristic.uuid.uuidString)"
        )

        gattDetails.append(
            "Свойства: \(characteristicProperties(characteristic))"
        )

        log("Обнаружена дополнительная характеристика")
        log("UUID: \(characteristic.uuid.uuidString)")

        if characteristic.properties.contains(.read) {
            peripheral.readValue(for: characteristic)
            log("BLE READ запрошен")
        }

        if characteristic.properties.contains(.notify)
            || characteristic.properties.contains(.indicate) {
            peripheral.setNotifyValue(true, for: characteristic)
            log("BLE NOTIFY запрошен")
        }
    }

    private func logAdditionalData(
        _ characteristic: CBCharacteristic
    ) {
        guard let data = characteristic.value else {
            log("Дополнительный BLE RX: пустое значение")
            return
        }

        logBLE(
            "RX ADDITIONAL",
            characteristic: characteristic,
            data: data
        )

        appendAnalyzedDiagnosticResponse(
            data.map {
                String(format: "%02X", $0)
            }.joined(separator: " ")
        )
    }

    // MARK: - Diagnostic controls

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

        gattDetails = [
            "Соединение BLE установлено",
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
        testTask?.cancel()
        testTask = nil

        isConnected = false
        obdReady = false
        obdTestRunning = false

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false

        connectedPeripheral = nil

        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil

        responseBuffer = ""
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
            stateText =
                "Ошибка чтения BLE-сервисов: \(error.localizedDescription)"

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

        gattDetails = [
            "Найдено сервисов: \(services.count)"
        ]

        log("Найдено BLE-сервисов: \(services.count)")

        for service in services {
            let uuid = service.uuid.uuidString

            gattDetails.append("Сервис: \(uuid)")
            log("GATT SERVICE: \(uuid)")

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
            gattDetails.append(
                "Ошибка характеристик: \(error.localizedDescription)"
            )

            log(
                "ОШИБКА DISCOVER CHARACTERISTICS: \(error.localizedDescription)"
            )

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
            let properties =
                characteristicProperties(characteristic)

            gattDetails.append(
                "• \(characteristic.uuid.uuidString) [\(properties)]"
            )

            log("GATT CHARACTERISTIC: \(characteristic.uuid.uuidString)")
            log("PROPERTIES: \(properties)")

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
                log("OBD TX CHARACTERISTIC НАЙДЕНА: 2AF1")
            }

            if characteristic.uuid == obdNotifyUUID {
                obdNotifyCharacteristic = characteristic

                gattDetails.append("Включаю уведомления 2AF0")
                log("OBD RX CHARACTERISTIC НАЙДЕНА: 2AF0")

                peripheral.setNotifyValue(
                    true,
                    for: characteristic
                )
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

            return
        }

        log(
            "NOTIFY STATE \(characteristic.uuid.uuidString): \(characteristic.isNotifying ? "ON" : "OFF")"
        )

        if characteristic.uuid == obdNotifyUUID {
            if characteristic.isNotifying,
               obdWriteCharacteristic != nil {
                obdReady = true
                stateText = "BLE подключён. OBD-канал готов"

                gattDetails.append("Уведомления 2AF0 включены")
                log("OBD-КАНАЛ ГОТОВ")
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
            let message =
                "Ошибка RX \(characteristic.uuid): \(error.localizedDescription)"

            log(message)
            gattDetails.append(message)
            return
        }

        guard let data = characteristic.value else {
            log("BLE RX: пустое значение \(characteristic.uuid.uuidString)")
            return
        }

        logBLE(
            "RX",
            characteristic: characteristic,
            data: data
        )

        if characteristic.uuid == obdNotifyUUID {
            guard let text = String(
                data: data,
                encoding: .utf8
            ) else {
                let hex = data.map {
                    String(format: "%02X", $0)
                }.joined(separator: " ")

                log("OBD RX HEX: \(hex)")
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
            log(
                "BLE WRITE ERROR \(characteristic.uuid): \(error.localizedDescription)"
            )
        } else {
            log(
                "BLE WRITE CONFIRMED: \(characteristic.uuid.uuidString)"
            )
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
