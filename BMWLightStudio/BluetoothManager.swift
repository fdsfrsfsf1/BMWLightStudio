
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
        UInt8(
            bytes.reduce(0) {
                ($0 + Int($1)) & 0xFF
            }
        )
    }

    static func parseFrame(_ bytes: [UInt8]) throws -> BMWKWPFrame {

        guard bytes.count >= 5 else {
            throw BMWKWPCodecError.frameTooShort
        }

        let format = bytes[0]
        let addressMode = format & 0xC0

        // This transport currently implements only the standard 3-byte KWP
        // header used by the captured vLinker session. Do not misparse
        // extended/functional addressing as the same frame layout.
        guard addressMode == 0x80 else {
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

    /// Извлекает полные KWP-кадры из строк ELM327.
    static func extractFrames(from response: String) -> [BMWKWPFrame] {
        var result: [BMWKWPFrame] = []

        for line in response.uppercased().components(separatedBy: .newlines) {
            let tokens = line.split(whereSeparator: { !$0.isHexDigit }).map(String.init)
            let compact: String

            if !tokens.isEmpty && tokens.allSatisfy({ $0.count == 2 }) {
                compact = tokens.joined()
            } else if tokens.count == 1,
                      tokens[0].count >= 10,
                      tokens[0].count.isMultiple(of: 2) {
                compact = tokens[0]
            } else {
                continue
            }

            guard compact.count >= 10,
                  compact.count.isMultiple(of: 2),
                  compact.allSatisfy({ $0.isHexDigit }) else {
                continue
            }

            var bytes: [UInt8] = []
            var index = compact.startIndex
            while index < compact.endIndex {
                let next = compact.index(index, offsetBy: 2)
                guard let byte = UInt8(compact[index..<next], radix: 16) else {
                    bytes.removeAll()
                    break
                }
                bytes.append(byte)
                index = next
            }

            var offset = 0
            while offset + 4 < bytes.count {
                let format = bytes[offset]
                let mode = format & 0xC0
                guard mode == 0x80 else {
                    offset += 1
                    continue
                }

                let payloadLength = Int(format & 0x3F)
                guard payloadLength > 0 else {
                    offset += 1
                    continue
                }

                let frameLength = payloadLength + 4
                guard offset + frameLength <= bytes.count else {
                    break
                }

                let candidate = Array(bytes[offset..<(offset + frameLength)])
                if let frame = try? parseFrame(candidate) {
                    result.append(frame)
                    offset += frameLength
                } else {
                    offset += 1
                }
            }
        }

        return result
    }
}

// MARK: - BMW K-Line response

enum BMWKLineResponseStatus: Equatable {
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

final class BluetoothManager: NSObject, ObservableObject, BMWKLineTransport {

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
    @Published private(set) var frmProbeStatus = "FRM ещё не проверен"
    @Published private(set) var frmAddressResponded = false
    @Published private(set) var frmIdentityConfirmed = false
    @Published private(set) var frmResponseHex = ""
    @Published private(set) var frmResponseFrames: [String] = []
    @Published private(set) var frmIdentificationDataHex = ""
    @Published private(set) var frmIdentificationASCII = ""
    @Published private(set) var frmIdentificationByteCount = 0
    @Published private(set) var frmChecksumValidated = false
    @Published private(set) var frmIdentificationRecords: [BMWECUIdentificationRecord] = []
    @Published private(set) var savedDiagnosticReport: String? = UserDefaults.standard.string(forKey: "BMWLightStudio.lastDiagnosticReport")
    @Published private(set) var diagnosticShareCompleted =
        UserDefaults.standard.bool(forKey: "BMWLightStudio.diagnosticShareCompleted")

    // Only an active BLE connection may refresh the persisted diagnostic snapshot.
    // Scanning after disconnect must never replace a successful ECU report with an empty one.
    private var diagnosticSessionActive = false
    // Only a finished diagnostic attempt may replace the report awaiting export.
    // A reconnect or a partial/cancelled probe must preserve the previous TXT.
    private var diagnosticReportCommitAllowed = false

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
    private let elmManager = ELM327Manager()
    private var pendingWriteContinuation: CheckedContinuation<Void, Error>?
    private var pendingWriteID: UUID?
    private var writeChannelNeedsReconnect = false
    private var pendingWriteTimeout: DispatchWorkItem?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)

        // Restore a shareable TXT file from the last persisted report.
        if let savedDiagnosticReport {
            writeDiagnosticReportToDisk(savedDiagnosticReport)
        }
    }

    /// Stable local file used by the iOS share sheet.
    var savedDiagnosticReportFileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BMWLightStudio-Diagnostic-Report.txt")
    }

    /// Atomically writes the report and verifies the exact UTF-8 snapshot on disk.
    @discardableResult
    private func writeDiagnosticReportToDisk(_ report: String) -> Bool {
        let url = savedDiagnosticReportFileURL

        do {
            try Data(report.utf8).write(to: url, options: .atomic)
            let written = try String(contentsOf: url, encoding: .utf8)
            return written == report
        } catch {
            // Keep the UserDefaults checkpoint if disk export is temporarily unavailable.
            return false
        }
    }

    /// Prepare the latest complete report and verify its exact contents before sharing.
    func prepareDiagnosticReportForSharing() -> URL? {
        persistDiagnosticReportIfAvailable()
        guard let report = savedDiagnosticReport, !report.isEmpty,
              writeDiagnosticReportToDisk(report) else {
            return nil
        }

        let url = savedDiagnosticReportFileURL
        guard FileManager.default.fileExists(atPath: url.path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              size.intValue == Data(report.utf8).count else {
            return nil
        }
        return url
    }

    /// Records completion of the selected iOS share activity, not confirmed delivery.
    /// A successful callback is accepted only while the local TXT still matches the
    /// exact latest report snapshot that was prepared for sharing.
    func recordDiagnosticShareCompletion(_ completed: Bool) {
        let reportStillMatches = savedDiagnosticReport.map { report in
            (try? String(contentsOf: savedDiagnosticReportFileURL, encoding: .utf8)) == report
        } ?? false
        let acceptedCompletion = completed && reportStillMatches

        diagnosticShareCompleted = acceptedCompletion
        UserDefaults.standard.set(
            acceptedCompletion,
            forKey: "BMWLightStudio.diagnosticShareCompleted"
        )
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
        persistDiagnosticReportIfAvailable()
    }

    private func persistDiagnosticReportIfAvailable() {
        // Do not let connection setup, scanning, or a partial/cancelled probe
        // replace the last completed diagnostic report awaiting manual export.
        guard diagnosticSessionActive, diagnosticReportCommitAllowed else { return }
        guard !obdLog.isEmpty ||
              frmAddressResponded ||
              !frmIdentificationRecords.isEmpty else {
            return
        }

        let report = fullDiagnosticReport
        guard savedDiagnosticReport != report else { return }

        savedDiagnosticReport = report
        UserDefaults.standard.set(
            report,
            forKey: "BMWLightStudio.lastDiagnosticReport"
        )

        // Any changed report must be exported again. Completion of a previous
        // Share Sheet action does not apply to a newer TXT snapshot.
        if diagnosticShareCompleted {
            diagnosticShareCompleted = false
            UserDefaults.standard.set(
                false,
                forKey: "BMWLightStudio.diagnosticShareCompleted"
            )
        }
        // Keep the on-disk TXT in sync with the newest committed snapshot.
        // If it changed after sharing, the export flag above is reset.
        writeDiagnosticReportToDisk(report)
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
        // Keep the complete diagnostic exchange for the mandatory manual TXT export.
        // GATT discovery details are bounded separately because they are metadata,
        // not the chronological ECU/adapter communication log.
        if gattDetails.count > 300 {
            gattDetails.removeFirst(gattDetails.count - 300)
        }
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

        if properties.contains(.broadcast) {
            flags.append("BROADCAST")
        }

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

    // MARK: - Hex helpers

    private func parseDiagnosticHex(_ value: String) -> [UInt8] {

        let cleaned = value
            .uppercased()
            .filter { !$0.isWhitespace && $0 != ">" }

        guard cleaned.count >= 2,
              cleaned.count.isMultiple(of: 2),
              cleaned.allSatisfy({ $0.isHexDigit }) else {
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

            label = "DIAGNOSTIC"
            explanation = "Диагностический ответ. Требуется определить источник"

        } else {

            let bytes = parseDiagnosticHex(compact)

            if bytes.count >= 5,
               (try? BMWKWPCodec.parseFrame(bytes)) != nil {

                label = "POSSIBLE KWP FRAME"
                explanation = "Кадр прошёл проверку формата и контрольной суммы"

            } else {

                label = "UNKNOWN"
                explanation = "Тип ответа не определён"
            }
        }

        log("[\(label)] \(normalized)")
        log(explanation)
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

    // MARK: - Offline KWP self-test

    func runBMWKWPCodecSelfTest() {
        log("========== BMW KWP2000 TEST ==========")

        do {
            // ИСПРАВЛЕНО: добавлен try.
            let request = try BMWKWPCodec.makeRequest(
                payload: [0x1A, 0x80],
                target: BMWFRM1Diagnostic.targetAddress
            )

            log("TX SAMPLE: \(BMWKWPCodec.hex(request))")

            var response: [UInt8] = [
                0x82,
                BMWFRM1Diagnostic.testerAddress,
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

            // Regression checks: checksum rejection, ECU addressing and ELM text extraction.
            var corruptedResponse = response
            corruptedResponse[corruptedResponse.count - 1] ^= 0x01
            var checksumRejectionPassed = false
            do {
                _ = try BMWKWPCodec.parseFrame(corruptedResponse)
                log("KWP TEST FAILED: повреждённая контрольная сумма принята")
            } catch BMWKWPCodecError.invalidChecksum {
                checksumRejectionPassed = true
                log("KWP TEST PASSED: повреждённая контрольная сумма отклонена")
            }

            let validIdentity = BMWFRM1Diagnostic.isPositiveIdentificationResponse(response)
            log("KWP TEST \(validIdentity ? "PASSED" : "FAILED"): проверка адресов F1/72 и payload 5A 80")

            let wrongAddress = (try? BMWKWPCodec.makeRequest(
                payload: [0x5A, 0x80],
                target: 0xF1,
                tester: 0x73
            )) ?? []
            let wrongAddressRejected = !BMWFRM1Diagnostic.isPositiveIdentificationResponse(wrongAddress)
            log("KWP TEST \(wrongAddressRejected ? "PASSED" : "FAILED"): чужой адрес ECU отклонён")

            let extracted = BMWKWPCodec.extractFrames(
                from: "SEARCHING...\r\n" + BMWKWPCodec.hex(response) + "\r\n>"
            )
            let extractionPassed = extracted.count == 1 && extracted[0].raw == response
            log("KWP TEST \(extractionPassed ? "PASSED" : "FAILED"): извлечение кадра из ответа ELM")

            let allPassed = checksumRejectionPassed && validIdentity &&
                wrongAddressRejected && extractionPassed
            log("KWP CODEC TEST: \(allPassed ? "PASSED" : "CHECK REQUIRED")")

        } catch let error as BMWKWPCodecError {
            log("KWP CODEC ERROR: \(error.description)")
        } catch {
            log("KWP CODEC ERROR: \(error.localizedDescription)")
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
        // Enforce the export requirement in the transport layer as well as UI.
        // Scanning is allowed; a new connection is not.
        if savedDiagnosticReport != nil && !diagnosticShareCompleted {
            stateText = "Сначала экспортируй диагностический отчёт"
            log("ПОДКЛЮЧЕНИЕ ЗАБЛОКИРОВАНО: отчёт предыдущей сессии не экспортирован")
            return
        }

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

        guard !writeChannelNeedsReconnect else {
            log("TX BLOCKED: предыдущая BLE-запись не получила подтверждение; переподключи адаптер")
            return nil
        }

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

        elmManager.reset()

        let data = Data((command + "\r").utf8)
        log("ELM TX: \(command)")
        logBLE("TX", characteristic: characteristic, data: data)

        if writeType == .withResponse {
            do {
                try await withCheckedThrowingContinuation {
                    (continuation: CheckedContinuation<Void, Error>) in

                    let writeID = UUID()
                    pendingWriteID = writeID
                    pendingWriteContinuation = continuation

                    // CoreBluetooth normally completes a write quickly, but a
                    // missing delegate callback must not leave the diagnostic
                    // task suspended forever.
                    let timeoutWorkItem = DispatchWorkItem { [weak self] in
                        guard let self,
                              self.pendingWriteID == writeID else {
                            return
                        }

                        let pending = self.pendingWriteContinuation
                        self.pendingWriteContinuation = nil
                        self.pendingWriteID = nil
                        self.pendingWriteTimeout = nil
                        self.writeChannelNeedsReconnect = true
                        self.log("BLE WRITE TIMEOUT: \(command)")
                        self.log("BLE WRITE CHANNEL: повторные команды заблокированы до переподключения")
                        pending?.resume(
                            throwing: BMWKLineTransportError.timeout
                        )
                    }

                    pendingWriteTimeout?.cancel()
                    pendingWriteTimeout = timeoutWorkItem
                    DispatchQueue.main.asyncAfter(
                        deadline: .now() + .seconds(5),
                        execute: timeoutWorkItem
                    )

                    peripheral.writeValue(
                        data,
                        for: characteristic,
                        type: writeType
                    )
                }
            } catch {
                pendingWriteTimeout?.cancel()
                pendingWriteTimeout = nil
                pendingWriteContinuation = nil
                pendingWriteID = nil
                log("BLE WRITE ERROR: \(error.localizedDescription)")
                return nil
            }
        } else {
            peripheral.writeValue(data, for: characteristic, type: writeType)
        }

        return await waitForPrompt(timeoutNanoseconds: timeoutNanoseconds)
    }

    // MARK: - BMW K-Line transport over ELM327

    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8] {

        guard obdReady,
              connectedPeripheral?.state == .connected,
              bmwProtocolInitialized else {
            throw BMWKLineTransportError.realTransportNotConfigured
        }

        let request = try BMWKWPCodec.parseFrame(frame)
        let header = "ATSH" + frame.prefix(3).map {
            String(format: "%02X", $0)
        }.joined()

        guard let headerReply = await sendELMCommand(
            header,
            timeoutNanoseconds: 3_000_000_000
        ) else {
            throw BMWKLineTransportError.timeout
        }

        guard headerReply.uppercased().contains("OK") else {
            throw BMWKLineTransportError.adapterRejectedHeader
        }

        let payloadCommand = request.payload.map {
            String(format: "%02X", $0)
        }.joined()

        guard let rawResponse = await sendELMCommand(
            payloadCommand,
            timeoutNanoseconds: timeoutNanoseconds
        ) else {
            throw BMWKLineTransportError.timeout
        }

        let frames = BMWKWPCodec.extractFrames(from: rawResponse)
        guard let response = frames.first(where: {
            $0.target == request.source && $0.source == request.target
        }) else {
            log("KWP: в ответе нет кадра с ожидаемыми адресами")
            throw BMWKLineTransportError.noResponse
        }

        return response.raw
    }

    // MARK: - Adapter setup + read-only FRM probe

    func identifyOBDAdapter() {

        guard obdReady else {
            log("Ошибка: OBD-канал ещё не готов")
            return
        }

        guard !obdTestRunning else {
            log("Диагностическая проверка уже выполняется")
            return
        }

        guard connectedPeripheral?.state == .connected,
              obdWriteCharacteristic != nil else {
            log("Ошибка: канал отправки не найден или BLE отключён")
            return
        }

        selectedProfile = .kwpFast
        selectedBMWProtocol = "BMW GT1 / KWP Fast Init"

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false
        lastBMWResponse = nil
        frmAddressResponded = false
        frmIdentityConfirmed = false
        frmResponseHex = ""
        frmResponseFrames.removeAll()
        frmIdentificationDataHex = ""
        frmIdentificationASCII = ""
        frmIdentificationByteCount = 0
        frmChecksumValidated = false
        frmIdentificationRecords.removeAll()
        frmProbeStatus = "Настройка адаптера…"
        diagnosticReportCommitAllowed = false

        obdTestRunning = true
        stateText = "Настройка адаптера и проверка FRM…"

        log("========== BMW DIAGNOSTIC TEST ==========")
        log("Адаптер: \(adapterName)")
        log("Транспорт: BLE / ELM327")
        log("Профиль: KWP Fast Init (ATSP5)")
        log("Следующий запрос к ECU будет только на чтение.")

        testTask = Task { @MainActor [weak self] in
            guard let self else { return }

            defer {
                self.obdTestRunning = false
                self.testTask = nil

                // Commit only after this diagnostic attempt has finished. A
                // cancelled task must leave the previous exportable report intact.
                if !Task.isCancelled {
                    self.diagnosticReportCommitAllowed = true
                    self.persistDiagnosticReportIfAvailable()
                }
            }

            let setupCommands: [(String, UInt64)] = [
                ("ATE0", 3_000_000_000),
                ("ATL0", 3_000_000_000),
                ("ATS0", 3_000_000_000),
                ("ATH1", 3_000_000_000),
                ("ATSP5", 5_000_000_000),
                ("ATST40", 3_000_000_000),
                ("ATDP", 3_000_000_000),
                ("ATDPN", 3_000_000_000)
            ]

            var replies: [String: String] = [:]

            for (command, timeout) in setupCommands {
                guard !Task.isCancelled else {
                    self.log("Проверка отменена")
                    return
                }

                guard let response = await self.sendELMCommand(
                    command,
                    timeoutNanoseconds: timeout
                ) else {
                    if Task.isCancelled { return }
                    self.log("ELM TIMEOUT: \(command)")
                    self.stateText = "Тайм-аут настройки адаптера"
                    self.frmProbeStatus = "Настройка адаптера не завершена"
                    return
                }

                replies[command] = response
                self.log("ELM RX \(command): \(response)")

                // Keep a recoverable checkpoint after each completed adapter
                // command in case iOS terminates the app mid-diagnostic.
                self.persistDiagnosticReportIfAvailable()
            }

            let protocolSet = (replies["ATSP5"] ?? "")
                .uppercased().contains("OK")
            let timeoutSet = (replies["ATST40"] ?? "")
                .uppercased().contains("OK")

            let protocolNumber = (replies["ATDPN"] ?? "")
                .uppercased()
                .filter { !$0.isWhitespace && $0 != ">" }

            let protocolDescription = (replies["ATDP"] ?? "").uppercased()
            let reportsKWPFast =
                protocolNumber == "5" ||
                protocolNumber == "A5" ||
                protocolDescription.contains("KWP FAST")

            self.bmwGT1ProfileReady = protocolSet && timeoutSet && reportsKWPFast
            self.bmwProtocolInitialized = self.bmwGT1ProfileReady

            guard self.bmwGT1ProfileReady else {
                self.stateText = "Профиль KWP Fast Init не подтверждён"
                self.frmProbeStatus = "FRM не проверялся: профиль адаптера не подтверждён"
                self.log("Профиль адаптера не подтверждён. Запрос к FRM не отправлен.")
                self.log("Проверь ответы ATSP5, ATST40, ATDP и ATDPN.")
                return
            }

            self.log("Профиль ELM настроен. Это ещё не подтверждает связь с ECU.")
            self.stateText = "Адаптер настроен. Проверка адреса FRM…"
            self.frmProbeStatus = "Адаптер настроен; ожидается ответ адреса 0x72"

            guard !Task.isCancelled else { return }

            do {
                let request = try BMWFRM1Diagnostic.makeIdentificationFrame()
                self.log("FRM TX FRAME: \(BMWKWPCodec.hex(request))")
                self.log("Проверяемый адрес ECU: 0x72 (адрес профиля, требует подтверждения)")
                self.log("Адрес тестера: 0xF1")
                self.log("Сервис чтения: 1A 80")

                let responseBytes = try await self.exchange(
                    frame: request,
                    timeoutNanoseconds: 5_000_000_000
                )

                let frame = try BMWKWPCodec.parseFrame(responseBytes)
                self.frmAddressResponded = true
                self.frmResponseHex = BMWKWPCodec.hex(frame.raw)
                self.frmResponseFrames = [self.frmResponseHex]
                self.frmChecksumValidated = true

                self.log("FRM RX FRAME: \(self.frmResponseHex)")
                self.log("KWP PAYLOAD: \(BMWKWPCodec.hex(frame.payload))")
                self.log("KWP CHECKSUM: OK (\(String(format: "%02X", frame.raw.last ?? 0)))")

                // Persist the raw ECU response before any later parsing can fail.
                self.persistDiagnosticReportIfAvailable()

                if let record = BMWECUIdentificationRecord.parse(payload: frame.payload, option: 0x80) {
                    self.frmIdentificationDataHex = record.hex
                    self.frmIdentificationASCII = record.printableASCII
                    self.frmIdentificationByteCount = record.byteCount

                    self.log("IDENTIFICATION DATA BYTES: \(record.byteCount)")
                    self.log("IDENTIFICATION DATA HEX: \(record.hex)")
                    self.log("IDENTIFICATION DATA ASCII VIEW: \(record.printableASCII)")

                    if record.containsExplicitFRMMarker {
                        self.frmIdentityConfirmed = true
                        self.frmProbeStatus = "В данных ответа найден явный маркер FRM"
                        self.stateText = "Найден текстовый идентификатор FRM"
                        self.log("FRM IDENTITY MARKER: FRM")
                    } else {
                        self.frmProbeStatus = "Адрес 0x72 ответил положительно; данные получены, тип ECU не подтверждён"
                        self.stateText = "Получен положительный ответ KWP от адреса 0x72"
                        self.log("Положительный ответ 5A 80 получен. Название ECU по этим байтам пока не расшифровано.")
                    }

                    self.frmIdentificationRecords = [record]
                    await self.readAdditionalFRMIdentification()
                } else if frame.payload.starts(with: [0x7F, 0x1A]) {
                    self.frmProbeStatus = "Адрес 0x72 ответил отрицательно на сервис 1A 80"
                    self.stateText = "Ответ ECU получен, запрос отклонён"
                    self.log("Отрицательный ответ 7F 1A: адрес отвечает, идентификация не выполнена.")
                } else {
                    self.frmProbeStatus = "Адрес 0x72 ответил; payload требует проверки"
                    self.stateText = "Получен KWP-ответ от адреса 0x72"
                    self.log("Получен корректный кадр от ожидаемого адреса, но сервисный ответ не подтверждён.")
                }

            } catch {
                // A disconnect cancels the probe and is handled by the BLE delegate.
                // Do not overwrite its disconnected state with a late timeout/error.
                if Task.isCancelled { return }
                self.frmAddressResponded = false
                self.frmIdentityConfirmed = false
                self.frmProbeStatus = "Нет подтверждённого ответа FRM: \(error.localizedDescription)"
                self.stateText = "FRM не подтверждён"
                self.log("FRM PROBE ERROR: \(error.localizedDescription)")
            }

            self.log("========== DIAGNOSTIC TEST FINISHED ==========")
        }
    }

    // MARK: - Additional read-only ECU identification

    /// These KWP 1A options are read-only identification records.
    /// Unsupported options are logged and do not abort the successful 1A 80 result.
    private func readAdditionalFRMIdentification() async {
        // Keep option meanings neutral until matched to a verified BMW specification.
        let options: [UInt8] = [0x87, 0x89, 0x91]

        for option in options {
            guard !Task.isCancelled else { return }

            do {
                let request = try BMWKWPCodec.makeRequest(
                    payload: [0x1A, option],
                    target: BMWFRM1Diagnostic.targetAddress,
                    tester: BMWFRM1Diagnostic.testerAddress
                )

                log("IDENT TX 1A \(String(format: "%02X", option)): \(BMWKWPCodec.hex(request))")

                let response = try await exchange(
                    frame: request,
                    timeoutNanoseconds: 4_000_000_000
                )

                let frame = try BMWKWPCodec.parseFrame(response)
                let frameHex = BMWKWPCodec.hex(frame.raw)
                if !frmResponseFrames.contains(frameHex) {
                    frmResponseFrames.append(frameHex)
                }

                // Preserve every validated response, including unsupported
                // identification options, for the eventual diagnostic handoff.
                persistDiagnosticReportIfAvailable()

                if let record = BMWECUIdentificationRecord.parse(
                    payload: frame.payload,
                    option: option
                ) {
                    if !frmIdentificationRecords.contains(where: { $0.option == option }) {
                        frmIdentificationRecords.append(record)
                    }

                    log("IDENT 1A \(String(format: "%02X", option)) DATA HEX: \(record.hex)")
                    log("IDENT ASCII \(String(format: "%02X", option)): \(record.printableASCII)")

                    if let partNumber = record.decodedBMWManufacturerPartNumber {
                        log("BMW MANUFACTURER HARDWARE NUMBER 1A 91: \(partNumber)")
                    }

                    if record.confirmsKnownBMWFRMPartNumber {
                        frmIdentityConfirmed = true
                        frmProbeStatus = "BMW FRM подтверждён по номеру блока 9128184 (ответ 1A 91)"
                        stateText = "BMW FRM подтверждён"
                        log("FRM IDENTITY CONFIRMED: BMW part number 9128184 via KWP 1A 91")
                    }
                } else if frame.payload.starts(with: [0x7F, 0x1A]) {
                    let nrc = frame.payload.count > 2
                        ? String(format: "%02X", frame.payload[2])
                        : "??"
                    log("IDENT 1A \(String(format: "%02X", option)) not supported by ECU (NRC \(nrc))")
                } else {
                    log("IDENT 1A \(String(format: "%02X", option)): unexpected payload \(BMWKWPCodec.hex(frame.payload))")
                }
                // Save after parsing/logging so the checkpoint includes both
                // the validated raw frame and its interpreted identification record.
                persistDiagnosticReportIfAvailable()
            } catch {
                // A disconnect cancels the active request. Do not record cancellation
                // as an ECU rejection or continue the remaining identification reads.
                if Task.isCancelled { return }
                log("IDENT 1A \(String(format: "%02X", option)) failed: \(error.localizedDescription)")
            }
        }

        guard !Task.isCancelled else { return }

        if !frmIdentityConfirmed && frmIdentificationRecords.count > 1 {
            frmProbeStatus = "Адрес 0x72 ответил; получены дополнительные данные идентификации. Тип ECU требует сопоставления."
        }

        persistDiagnosticReportIfAvailable()
    }

    // MARK: - Wait for ELM prompt

    private func waitForPrompt(
        timeoutNanoseconds: UInt64
    ) async -> String? {

        let start = DispatchTime.now().uptimeNanoseconds

        while !Task.isCancelled {
            if let response = elmManager.takeCompletedResponse() {
                return response
            }

            let elapsed =
                DispatchTime.now().uptimeNanoseconds - start

            if elapsed >= timeoutNanoseconds {
                let partial = elmManager.takePartialResponse()
                if !partial.isEmpty {
                    log("ELM RESPONSE TIMEOUT. Partial: \(partial)")
                    appendAnalyzedDiagnosticResponse(partial)
                }
                return nil
            }

            try? await Task.sleep(nanoseconds: 20_000_000)
        }

        _ = elmManager.takePartialResponse()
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
            gattDetails.append("Запрашиваю чтение дополнительного канала")
            peripheral.readValue(for: characteristic)
            log("BLE READ запрошен")
        }

        if characteristic.properties.contains(.notify)
            || characteristic.properties.contains(.indicate) {

            gattDetails.append("Включаю уведомления дополнительного канала")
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
        // Clearing the live log must not erase the last completed report.
        diagnosticReportCommitAllowed = false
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
        diagnosticSessionActive = true
        diagnosticReportCommitAllowed = false
        writeChannelNeedsReconnect = false

        // A successful connection starts a fresh diagnostic session.
        // Its first report snapshot must require export before the next session.
        diagnosticShareCompleted = false
        UserDefaults.standard.set(
            false,
            forKey: "BMWLightStudio.diagnosticShareCompleted"
        )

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
        guard connectedPeripheral == nil ||
              connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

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
        // Ignore delayed callbacks from an older peripheral session.
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

        // Stop any in-flight probe first. Its cancelled defer must not replace
        // the final report snapshot created below.
        testTask?.cancel()
        testTask = nil

        isConnected = false
        obdReady = false
        obdTestRunning = false
        stateText = "Соединение разорвано"

        if let error {
            log("BLE ОТКЛЮЧЁН С ОШИБКОЙ: \(error.localizedDescription)")
        } else {
            log("BLE СОЕДИНЕНИЕ ЗАКРЫТО")
        }

        // Save the final snapshot while ECU response fields and GATT details
        // are intact, then freeze it before clearing transient connection state.
        persistDiagnosticReportIfAvailable()
        diagnosticSessionActive = false

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false

        connectedPeripheral = nil
        writeChannelNeedsReconnect = false

        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil

        elmManager.reset()
        pendingWriteTimeout?.cancel()
        pendingWriteTimeout = nil
        pendingWriteID = nil
        pendingWriteContinuation?.resume(
            throwing: BMWKLineTransportError.cancelled
        )
        pendingWriteContinuation = nil
        frmAddressResponded = false
        frmIdentityConfirmed = false
        frmResponseHex = ""
        frmResponseFrames.removeAll()
        frmIdentificationDataHex = ""
        frmIdentificationASCII = ""
        frmIdentificationByteCount = 0
        frmChecksumValidated = false
        frmIdentificationRecords.removeAll()
        frmProbeStatus = "FRM ещё не проверен"
        gattDetails.removeAll()
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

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
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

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
                let supportsWrite =
                    characteristic.properties.contains(.write) ||
                    characteristic.properties.contains(.writeWithoutResponse)

                if supportsWrite {
                    obdWriteCharacteristic = characteristic
                    gattDetails.append("Канал отправки 2AF1 найден и поддерживает запись")
                    log("OBD TX CHARACTERISTIC НАЙДЕНА: 2AF1")
                } else {
                    obdWriteCharacteristic = nil
                    gattDetails.append("2AF1 найдена, но запись не поддерживается")
                    log("OBD TX CHARACTERISTIC 2AF1: НЕТ WRITE PROPERTY")
                }
            }

            if characteristic.uuid == obdNotifyUUID {
                let supportsNotifications =
                    characteristic.properties.contains(.notify) ||
                    characteristic.properties.contains(.indicate)

                if supportsNotifications {
                    obdNotifyCharacteristic = characteristic
                    gattDetails.append("Включаю уведомления 2AF0")
                    log("OBD RX CHARACTERISTIC НАЙДЕНА: 2AF0")

                    peripheral.setNotifyValue(
                        true,
                        for: characteristic
                    )
                } else {
                    obdNotifyCharacteristic = nil
                    obdReady = false
                    gattDetails.append("2AF0 найдена, но NOTIFY/INDICATE не поддерживается")
                    log("OBD RX CHARACTERISTIC 2AF0: НЕТ NOTIFY/INDICATE PROPERTY")
                }
            }
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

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
               obdWriteCharacteristic != nil,
               obdNotifyCharacteristic != nil {

                obdReady = true
                stateText = "BLE подключён. OBD-канал готов"

                gattDetails.append("Уведомления 2AF0 включены; канал записи 2AF1 доступен")
                log("OBD-КАНАЛ ГОТОВ")
            } else {
                obdReady = false
                if !characteristic.isNotifying {
                    log("OBD RX NOTIFY НЕ АКТИВИРОВАН: канал 18F0 не готов")
                }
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
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard characteristic.uuid == obdWriteUUID,
              connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

        pendingWriteTimeout?.cancel()
        pendingWriteTimeout = nil
        pendingWriteID = nil

        let continuation = pendingWriteContinuation
        pendingWriteContinuation = nil

        if let error {
            log("BLE WRITE ERROR \(characteristic.uuid): \(error.localizedDescription)")
            continuation?.resume(throwing: error)
        } else {
            log("BLE WRITE CONFIRMED: \(characteristic.uuid.uuidString)")
            continuation?.resume()
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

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

            elmManager.receive(text)
            return
        }

        if characteristic.uuid == bmwNativeCharacteristicUUID {
            logAdditionalData(characteristic)
        }
    }



    func peripheral(
        _ peripheral: CBPeripheral,
        didReadRSSI RSSI: NSNumber,
        error: Error?
    ) {
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            return
        }

        if let error {
            log("RSSI ERROR: \(error.localizedDescription)")
        } else {
            log("BLE RSSI: \(RSSI) dBm")
        }
    }
}
