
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

        guard addressMode == 0x80 || addressMode == 0xC0 else {
            throw BMWKWPCodecError.invalidLength
        }

        let shortPayloadLength = Int(format & 0x3F)
        let payloadStart: Int
        let payloadLength: Int
        let expectedLength: Int

        if shortPayloadLength > 0 {
            // Standard KWP frame: the payload length is stored in the
            // six low bits of the format byte.
            payloadStart = 3
            payloadLength = shortPayloadLength
            expectedLength = 4 + payloadLength
        } else {
            // Extended KWP frame: a zero length in the format byte means
            // the payload length follows the two address bytes.
            guard bytes.count >= 6 else {
                throw BMWKWPCodecError.invalidLength
            }
            payloadStart = 4
            payloadLength = Int(bytes[3])
            guard payloadLength > 0 else {
                throw BMWKWPCodecError.invalidLength
            }
            expectedLength = 5 + payloadLength
        }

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
            payload: Array(bytes[payloadStart..<(payloadStart + payloadLength)]),
            raw: bytes
        )
    }

    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")
    }
}

// MARK: - FRM diagnostic parameters

private enum BMWFRMProbe {

    static let targetAddress: UInt8 = 0x72
    static let testerAddress: UInt8 = 0xF1

    static let headerCommand = "ATSH8272F1"
    static let identificationCommand = "1A80"

    static func makeSampleRequest() -> [UInt8] {
        var frame: [UInt8] = [
            0x82,
            targetAddress,
            testerAddress,
            0x1A,
            0x80
        ]

        frame.append(
            BMWKWPCodec.calculateChecksum(frame)
        )

        return frame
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

// MARK: - Structured ECU identification results

enum BMWECUProbeStatus: String {
    case positive = "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ"
    case negative = "ОТРИЦАТЕЛЬНЫЙ ОТВЕТ ECU"
    case timeout = "ТАЙМ-АУТ / НЕТ ОТВЕТА"
    case malformed = "НЕКОРРЕКТНЫЙ KWP-КАДР"
    case addressMismatch = "НЕСОВПАДЕНИЕ АДРЕСОВ"
    case unexpectedResponse = "НЕОЖИДАННЫЙ ОТВЕТ"
    case blocked = "ЗАБЛОКИРОВАНО · КОМАНДА НЕ ОТПРАВЛЕНА"
}

struct BMWECUIdentificationRecord {
    let command: String
    let option: UInt8?
    let status: BMWECUProbeStatus
    let timestamp: String
    let durationMilliseconds: Int?
    let rawResponse: String
    let rawFrameHex: String
    let identifierHex: String
    let identifierASCII: String
    let identifierBytes: [UInt8]
    let targetAddress: UInt8?
    let sourceAddress: UInt8?
    let checksumValid: Bool

    var identification: BMWECUIdentificationPayload? {
        guard status == .positive,
              hasValidAddressedKWPFrame,
              let option else { return nil }
        return BMWECUIdentificationPayload.parse(
            payload: [0x5A, option] + identifierBytes,
            option: option
        )
    }

    var decodedECUHardwareNumber: String? {
        identification?.decodedECUHardwareNumber
    }

    var decodedSupplierSerial: String? {
        identification?.decodedSupplierSerial
    }

    var decodedBMWManufacturerPartNumber: String? {
        identification?.decodedBMWManufacturerPartNumber
    }

    var leadingBMWPartNumberCandidate: String? {
        identification?.leadingBMWPartNumberCandidate
    }

    var hasValidAddressedKWPFrame: Bool {
        checksumValid && targetAddress == 0xF1 && sourceAddress == 0x72
    }

    var confirmsECUAddressResponse: Bool {
        command == "1A80" &&
            option == 0x80 &&
            status == .positive &&
            hasValidAddressedKWPFrame
    }

    var confirmsKnownBMWFRMPartNumber: Bool {
        identification?.confirmsKnownBMWFRMPartNumber == true
    }
}

struct BMWFRM87ServiceRecord {
    let command: String
    let requestHex: String
    let localIdentifier: UInt8
    let status: BMWECUProbeStatus
    let timestamp: String
    let durationMilliseconds: Int?
    let rawResponse: String
    let rawFrameHex: String
    let payloadHex: String
    let values: [UInt8]
    let targetAddress: UInt8?
    let sourceAddress: UInt8?
    let checksumValid: Bool
    let rawStatusEvidence: BMWFRM87RawStatusEvidence?

    var parsedValueCount: Int { values.count }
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
    @Published private(set) var ecuIdentificationRecords: [BMWECUIdentificationRecord] = []
    @Published private(set) var frm87ServiceRecords: [BMWFRM87ServiceRecord] = []
    @Published private(set) var frm87StatusRefreshRunning = false
    @Published private(set) var frm87LampSnapshot: BMWFRM87LampSnapshot = .empty
    @Published private(set) var lightTestRunning = false
    @Published private(set) var lastLampTestMessage = "Тест ламп не запускался"
    @Published private(set) var activeFRM87FunctionID: String?
    // Manual FRM_87 output control uses the documented SGBD ShortTermAdjustment
    // job and exact ECU identity gate. Acknowledgement is not proof of physical lamp output.
    private let frm87OutputControlVerified = false
    private let frm87ExperimentalOutputControlEnabled = true
    @Published private(set) var frm87ManualControlActive = false
    private let frm87SafetyLockoutKey = "BMWLightStudio.FRM87OutputSafetyLockout"
    @Published private(set) var frm87OutputSafetyLockout = UserDefaults.standard.bool(forKey: "BMWLightStudio.FRM87OutputSafetyLockout")

    @Published private(set) var selectedBMWProtocol =
        "BMW GT1 / KWP Fast Init"

    @Published private(set) var bmwGT1ProfileReady = false

    private var selectedProfile: BMWKLineProfile?
    private var lastBMWResponse: BMWKLineResponse?
    private var bmwProtocolInitialized = false

    private var central: CBCentralManager!

    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?
    private var connectingPeripheralID: UUID?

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

    @discardableResult
    private func recordECUProbe(
        command: String,
        option: UInt8? = nil,
        status: BMWECUProbeStatus,
        durationMilliseconds: Int? = nil,
        rawResponse: String = "",
        frame: BMWKWPFrame? = nil,
        identifier: [UInt8] = []
    ) -> BMWECUIdentificationRecord {
        let record = BMWECUIdentificationRecord(
            command: command,
            option: option,
            status: status,
            timestamp: timestamp(),
            durationMilliseconds: durationMilliseconds,
            rawResponse: rawResponse.trimmingCharacters(in: .whitespacesAndNewlines),
            rawFrameHex: frame.map { BMWKWPCodec.hex($0.raw) } ?? "",
            identifierHex: BMWKWPCodec.hex(identifier),
            identifierASCII: String(identifier.map {
                (32...126).contains($0) ? Character(UnicodeScalar($0)) : "."
            }),
            identifierBytes: identifier,
            targetAddress: frame?.target,
            sourceAddress: frame?.source,
            checksumValid: frame != nil
        )
        ecuIdentificationRecords.append(record)
        if ecuIdentificationRecords.count > 20 {
            ecuIdentificationRecords.removeFirst(ecuIdentificationRecords.count - 20)
        }
        return record
    }

    private func recordFRM87Service(
        command: String,
        requestHex: String = "",
        localIdentifier: UInt8,
        status: BMWECUProbeStatus,
        durationMilliseconds: Int?,
        rawResponse: String,
        frame: BMWKWPFrame?,
        values: [UInt8] = []
    ) -> BMWFRM87ServiceRecord {
        let record = BMWFRM87ServiceRecord(
            command: command,
            requestHex: requestHex,
            localIdentifier: localIdentifier,
            status: status,
            timestamp: timestamp(),
            durationMilliseconds: durationMilliseconds,
            rawResponse: rawResponse.trimmingCharacters(in: .whitespacesAndNewlines),
            rawFrameHex: frame.map { BMWKWPCodec.hex($0.raw) } ?? "",
            payloadHex: frame.map { BMWKWPCodec.hex($0.payload) } ?? "",
            values: values,
            targetAddress: frame?.target,
            sourceAddress: frame?.source,
            checksumValid: frame != nil,
            rawStatusEvidence: status == .positive ? frame.flatMap {
                BMWFRM87RawStatusDecoder.decode(
                    payload: $0.payload,
                    localIdentifier: localIdentifier
                )
            } : nil
        )
        frm87ServiceRecords.append(record)
        if frm87ServiceRecords.count > 12 {
            frm87ServiceRecords.removeFirst(frm87ServiceRecords.count - 12)
        }
        if status == .positive, !values.isEmpty {
            var updatedSnapshot = frm87LampSnapshot
            updatedSnapshot.update(localIdentifier: localIdentifier, values: values)
            frm87LampSnapshot = updatedSnapshot
        }
        return record
    }

    private func readFRM87StatusProbe(
        name: String,
        localIdentifier: UInt8
    ) async -> BMWFRM87ServiceRecord {
        var clearedSnapshot = frm87LampSnapshot
        clearedSnapshot.clear(localIdentifier: localIdentifier)
        frm87LampSnapshot = clearedSnapshot

        // KWP service 0x30 is InputOutputControlByLocalIdentifier.
        // Control option 0x01 means ReportCurrentState; 0x07 is ShortTermAdjustment
        // and can actuate an output. Status probes must remain fixed at 0x01.
        let command = String(format: "30%02X01", localIdentifier)
        let startedAt = DispatchTime.now().uptimeNanoseconds

        guard let raw = await sendELMCommand(
            command,
            timeoutNanoseconds: 3_000_000_000
        ) else {
            let elapsed = Int((DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000)
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .timeout,
                durationMilliseconds: elapsed,
                rawResponse: "",
                frame: nil
            )
            log("FRM_87 \(name): TIMEOUT")
            return record
        }

        let elapsed = Int((DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000)
        appendAnalyzedDiagnosticResponse(raw)
        guard let frameBytes = extractKWPFrame(from: raw),
              let frame = try? BMWKWPCodec.parseFrame(frameBytes) else {
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .malformed,
                durationMilliseconds: elapsed,
                rawResponse: raw,
                frame: nil
            )
            log("FRM_87 \(name): MALFORMED RESPONSE")
            return record
        }

        guard BMWFRM1Diagnostic.isFRMAddressResponse(frame.raw) else {
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .addressMismatch,
                durationMilliseconds: elapsed,
                rawResponse: raw,
                frame: frame
            )
            log("FRM_87 \(name): ADDRESS MISMATCH")
            return record
        }

        if frame.payload.starts(with: [0x7F, 0x30]) {
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .negative,
                durationMilliseconds: elapsed,
                rawResponse: raw,
                frame: frame
            )
            log("FRM_87 \(name): ECU NEGATIVE RESPONSE \(BMWKWPCodec.hex(frame.payload))")
            return record
        }

        guard frame.payload.count >= 2,
              frame.payload[0] == 0x70,
              frame.payload[1] == localIdentifier else {
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .unexpectedResponse,
                durationMilliseconds: elapsed,
                rawResponse: raw,
                frame: frame
            )
            log("FRM_87 \(name): UNEXPECTED RESPONSE \(BMWKWPCodec.hex(frame.payload))")
            return record
        }

        let values = BMWFRM87LampSnapshot.parse(
            payload: frame.payload,
            localIdentifier: localIdentifier
        ) ?? []
        let record = recordFRM87Service(
            command: name,
            requestHex: command,
            localIdentifier: localIdentifier,
            status: .positive,
            durationMilliseconds: elapsed,
            rawResponse: raw,
            frame: frame,
            values: values
        )
        if values.isEmpty {
            log("FRM_87 \(name): VALID POSITIVE RESPONSE, CHANNEL LAYOUT NOT DECODED, \(elapsed) ms")
            log("FRM_87 RAW PAYLOAD: \(BMWKWPCodec.hex(frame.payload))")
        } else {
            log("FRM_87 \(name): POSITIVE, \(values.count) channel values parsed, \(elapsed) ms")
        }
        return record
    }

    private func sendFRM87ControlRequest(
        name: String,
        request: [UInt8],
        localIdentifier: UInt8,
        positiveResponsePrefix: [UInt8]
    ) async -> BMWFRM87ServiceRecord {
        let command = BMWFRM87OutputControl.hexCommand(request)
        guard frm87ExperimentalOutputControlEnabled else {
            let message = "ЗАБЛОКИРОВАНО: экспериментальное управление FRM_87 выключено. Кандидат HEX: \(command)."
            log("FRM_87 CONTROL \(name): \(message)")
            return recordFRM87Service(
                command: name,
                requestHex: "",
                localIdentifier: localIdentifier,
                status: .blocked,
                durationMilliseconds: 0,
                rawResponse: message,
                frame: nil
            )
        }
        let startedAt = DispatchTime.now().uptimeNanoseconds

        guard let raw = await sendELMCommand(
            command,
            timeoutNanoseconds: 3_000_000_000
        ) else {
            let elapsed = Int((DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000)
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .timeout,
                durationMilliseconds: elapsed,
                rawResponse: "",
                frame: nil
            )
            log("FRM_87 CONTROL \(name): TIMEOUT")
            return record
        }

        let elapsed = Int((DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000)
        guard let frameBytes = extractKWPFrame(from: raw),
              let frame = try? BMWKWPCodec.parseFrame(frameBytes) else {
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .malformed,
                durationMilliseconds: elapsed,
                rawResponse: raw,
                frame: nil
            )
            log("FRM_87 CONTROL \(name): MALFORMED RESPONSE")
            return record
        }

        guard BMWFRM1Diagnostic.isFRMAddressResponse(frame.raw) else {
            let record = recordFRM87Service(
                command: name,
                requestHex: command,
                localIdentifier: localIdentifier,
                status: .addressMismatch,
                durationMilliseconds: elapsed,
                rawResponse: raw,
                frame: frame
            )
            log("FRM_87 CONTROL \(name): ADDRESS MISMATCH")
            return record
        }

        let status: BMWECUProbeStatus
        if let service = request.first,
           let nrc = BMWFRM87OutputControl.negativeResponseCode(frame.payload, service: service) {
            status = .negative
            log("FRM_87 CONTROL \(name): NRC 0x\(String(format: "%02X", nrc))")
        } else if frame.payload.starts(with: positiveResponsePrefix) {
            status = .positive
            log("FRM_87 CONTROL \(name): POSITIVE")
        } else {
            status = .unexpectedResponse
            log("FRM_87 CONTROL \(name): UNEXPECTED \(BMWKWPCodec.hex(frame.payload))")
        }

        return recordFRM87Service(
            command: name,
            requestHex: command,
            localIdentifier: localIdentifier,
            status: status,
            durationMilliseconds: elapsed,
            rawResponse: raw,
            frame: frame
        )
    }

    /// Reads only FRM_87 ReportCurrentState records.
    private func runFRM87StatusProbes() async {
        let probes: [(name: String, localIdentifier: UInt8)] = [
            ("STATUS_LAMPEN_DIGITAL", 0x02),
            ("STATUS_LAMPEN_KURZSCHLUSS", 0x14),
            ("STATUS_LAMPEN_KURZSCHLUSS_COUNTER", 0x16)
        ]
        for probe in probes {
            _ = await readFRM87StatusProbe(
                name: probe.name,
                localIdentifier: probe.localIdentifier
            )
        }
    }

    /// Refreshes the three documented FRM_87 status jobs using ReportCurrentState only.
    /// This is read-only: it never sends ShortTermAdjustment or reset commands.
    func refreshFRM87StatusForDisplay() async {
        let identityConfirmed = ecuIdentificationRecords.contains {
            $0.confirmsKnownBMWFRMPartNumber
        }
        guard isConnected,
              obdReady,
              bmwGT1ProfileReady,
              bmwProtocolInitialized,
              identityConfirmed,
              !obdTestRunning,
              !lightTestRunning,
              !frm87StatusRefreshRunning else {
            lastLampTestMessage = "Чтение статусов недоступно: проверь BLE/KWP-соединение, идентификацию FRM_87 и отсутствие другой диагностической операции."
            return
        }

        frm87StatusRefreshRunning = true
        obdTestRunning = true
        defer {
            obdTestRunning = false
            frm87StatusRefreshRunning = false
        }

        log("========== FRM_87 READ-ONLY STATUS REFRESH ==========")
        await runFRM87StatusProbes()
        log("========== FRM_87 STATUS REFRESH COMPLETE ==========")
    }

    private func setFRM87OutputSafetyLockout(_ locked: Bool) {
        frm87OutputSafetyLockout = locked
        UserDefaults.standard.set(locked, forKey: frm87SafetyLockoutKey)
    }

    func clearFRM87OutputSafetyLockoutAfterPowerCycle() {
        guard !isConnected, !lightTestRunning else {
            lastLampTestMessage = "Сначала отключи адаптер и дождись завершения теста."
            return
        }
        setFRM87OutputSafetyLockout(false)
        lastLampTestMessage = "Блокировка снята после подтверждённого отключения зажигания и адаптера."
    }

    func canRunFRM87Test(for function: LightFunction) -> Bool {
        // Identification and a positive KWP reply do not verify actuator safety.
        // This release intentionally exposes no output-control command.
        guard frm87OutputControlVerified else { return false }
        let channels = function.frm87LampReferenceIDs
        guard isConnected,
              !lightTestRunning,
              !obdTestRunning,
              !frm87OutputSafetyLockout,
              !channels.isEmpty,
              channels.count <= 4,
              Set(channels).count == channels.count,
              channels.allSatisfy({ $0 < 32 }),
              ecuIdentificationRecords.contains(where: { $0.confirmsKnownBMWFRMPartNumber }),
              frm87LampSnapshot.shortCircuitFlags != nil,
              frm87LampSnapshot.digitalStates != nil else {
            return false
        }
        return channels.allSatisfy { channel in
            frm87LampSnapshot.shortCircuitFlag(for: channel) == 0 &&
            (frm87LampSnapshot.digitalState(for: channel) == 0 ||
             frm87LampSnapshot.digitalState(for: channel) == 1)
        }
    }

    func performFRM87LampPulse(for function: LightFunction) async {
        guard canRunFRM87Test(for: function) else {
            lastLampTestMessage = "Тест заблокирован: протокол управления и структура статусов FRM_87 ещё не подтверждены."
            return
        }

        lightTestRunning = true
        defer { lightTestRunning = false }

        let channels = function.frm87LampReferenceIDs
        let shortCircuitRecord = await readFRM87StatusProbe(
            name: "STATUS_LAMPEN_KURZSCHLUSS_PRE_TEST",
            localIdentifier: 0x14
        )
        guard shortCircuitRecord.status == .positive,
              (shortCircuitRecord.parsedValueCount == 31 || shortCircuitRecord.parsedValueCount == 32),
              frm87LampSnapshot.shortCircuitFlags != nil else {
            lastLampTestMessage = "Тест отменён: FRM не вернул проверенный статус короткого замыкания."
            return
        }

        let digitalRecord = await readFRM87StatusProbe(
            name: "STATUS_LAMPEN_DIGITAL_PRE_TEST",
            localIdentifier: 0x02
        )
        guard digitalRecord.status == .positive,
              (digitalRecord.parsedValueCount == 31 || digitalRecord.parsedValueCount == 32),
              frm87LampSnapshot.digitalStates != nil else {
            lastLampTestMessage = "Тест отменён: не удалось проверить исходное состояние ламп."
            return
        }

        let originalStates = channels.compactMap {
            frm87LampSnapshot.digitalState(for: $0)
        }
        guard channels.allSatisfy({ frm87LampSnapshot.shortCircuitFlag(for: $0) == 0 }) else {
            let affected = channels.filter {
                frm87LampSnapshot.shortCircuitFlag(for: $0) != 0
            }
            .map { String(format: "0x%02X", $0) }
            .joined(separator: ", ")
            lastLampTestMessage = "Тест заблокирован: FRM сообщает о коротком замыкании на канале(ах) \(affected)."
            return
        }
        guard originalStates.count == channels.count,
              originalStates.allSatisfy({ $0 == 0 || $0 == 1 }) else {
            lastLampTestMessage = "Тест отменён: исходное состояние одного из каналов не распознано."
            return
        }

        var activationAttempted = false
        var activationSuccess = true
        for channel in channels {
            activationAttempted = true
            let request = BMWFRM87OutputControl.makeLampDigitalRequest(
                channelID: channel,
                enabled: true
            )
            let record = await sendFRM87ControlRequest(
                name: "STEUERN_LAMPEN_DIGITAL_ON_\(String(format: "%02X", channel))",
                request: request,
                localIdentifier: 0x01,
                positiveResponsePrefix: [0x70, 0x01]
            )
            if record.status != .positive {
                activationSuccess = false
                break
            }
        }

        if activationSuccess {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }

        var offSuccess = true
        if activationAttempted {
            for channel in channels {
                let request = BMWFRM87OutputControl.makeLampDigitalRequest(
                    channelID: channel,
                    enabled: false
                )
                let record = await sendFRM87ControlRequest(
                    name: "STEUERN_LAMPEN_DIGITAL_OFF_\(String(format: "%02X", channel))",
                    request: request,
                    localIdentifier: 0x01,
                    positiveResponsePrefix: [0x70, 0x01]
                )
                if record.status != .positive {
                    offSuccess = false
                }
            }

            var releaseRecord = await sendFRM87ControlRequest(
                name: "RETURN_CONTROL_TO_ECU",
                request: BMWFRM87OutputControl.returnControlRequest,
                localIdentifier: 0x01,
                positiveResponsePrefix: [0x70, 0x01]
            )
            var releaseSuccess = releaseRecord.status == .positive
            var sessionEndedByFallback = false

            if !releaseSuccess {
                releaseRecord = await sendFRM87ControlRequest(
                    name: "RETURN_CONTROL_TO_ECU_RETRY",
                    request: BMWFRM87OutputControl.returnControlRequest,
                    localIdentifier: 0x01,
                    positiveResponsePrefix: [0x70, 0x01]
                )
                releaseSuccess = releaseRecord.status == .positive
            }

            if !releaseSuccess {
                let stopRecord = await sendFRM87ControlRequest(
                    name: "STOP_DIAGNOSTIC_SESSION_FALLBACK",
                    request: BMWFRM87OutputControl.stopDiagnosticSessionRequest,
                    localIdentifier: 0xFF,
                    positiveResponsePrefix: [0x60]
                )
                releaseSuccess = stopRecord.status == .positive
                sessionEndedByFallback = releaseSuccess
            }

            guard releaseSuccess else {
                setFRM87OutputSafetyLockout(true)
                lastLampTestMessage = "КРИТИЧНО: не подтверждён возврат управления FRM. Новые тесты заблокированы. Выключи зажигание и отсоедини адаптер."
                return
            }

            if sessionEndedByFallback {
                setFRM87OutputSafetyLockout(true)
                lastLampTestMessage = "Возврат управления не ответил; FRM принял STOP_DIAGNOSTIC_SESSION. Блокировка сохранена до выключения зажигания и отключения адаптера."
                return
            }

            let afterRecord = await readFRM87StatusProbe(
                name: "STATUS_LAMPEN_DIGITAL_AFTER_TEST",
                localIdentifier: 0x02
            )
            let restored = afterRecord.status == .positive &&
                (afterRecord.parsedValueCount == 31 || afterRecord.parsedValueCount == 32) &&
                channels.enumerated().allSatisfy { index, channel in
                    frm87LampSnapshot.digitalState(for: channel) == originalStates[index]
                }

            if activationSuccess && offSuccess && restored {
                lastLampTestMessage = "FRM принял тест \(function.title): OFF и возврат управления подтверждены, исходное состояние восстановлено. Проверь лампу визуально."
            } else if restored {
                lastLampTestMessage = "Тест \(function.title) завершён и исходное состояние восстановлено, но не все ответы активации/выключения подтверждены."
            } else {
                setFRM87OutputSafetyLockout(true)
                lastLampTestMessage = "ВНИМАНИЕ: состояние каналов после теста отличается от исходного или не считано. Новые тесты заблокированы."
            }
        }
    }

    /// Legacy FRM_87 pulse implementation retained behind a hard-disabled feature flag.
    /// Uses the documented STEUERN_LAMPEN_DIGITAL request, then explicitly
    /// sends OFF and ReturnControlToECU. No opaque status bytes are interpreted.
    /// This is not field-verified and is exposed only after exact FRM identity,
    /// KWP Fast Init and the 0x72/0xF1 diagnostic header have been established.
    func canRunFRM87ExperimentalOutput(for function: LightFunction) -> Bool {
        let channels = function.frm87LampReferenceIDs
        return isConnected &&
            obdReady &&
            bmwGT1ProfileReady &&
            bmwProtocolInitialized &&
            !obdTestRunning &&
            !lightTestRunning &&
            !frm87OutputSafetyLockout &&
            frm87ExperimentalOutputControlEnabled &&
            channels.count > 0 &&
            channels.count <= 4 &&
            Set(channels).count == channels.count &&
            channels.allSatisfy { $0 <= 0x1F } &&
            ecuIdentificationRecords.contains(where: { $0.confirmsKnownBMWFRMPartNumber })
    }

    /// Direct FRM_87 output control using the documented STEUERN_LAMPEN_DIGITAL job.
    /// This keeps the KWP output-control override active until ReturnControlToECU.
    func canRunFRM87ManualOutput(for function: LightFunction) -> Bool {
        let channels = function.frm87LampReferenceIDs
        return isConnected &&
            obdReady &&
            bmwGT1ProfileReady &&
            bmwProtocolInitialized &&
            !obdTestRunning &&
            !lightTestRunning &&
            !frm87OutputSafetyLockout &&
            channels.count > 0 &&
            channels.count <= 4 &&
            Set(channels).count == channels.count &&
            channels.allSatisfy { $0 <= 0x1F } &&
            ecuIdentificationRecords.contains(where: { $0.confirmsKnownBMWFRMPartNumber })
    }

    func setFRM87ManualOutput(for function: LightFunction, enabled: Bool) async {
        guard canRunFRM87ManualOutput(for: function) ||
              (frm87ManualControlActive && isConnected && !lightTestRunning &&
               ecuIdentificationRecords.contains(where: { $0.confirmsKnownBMWFRMPartNumber })) else {
            lastLampTestMessage = "Команда не отправлена: нет активного KWP-соединения, точной идентификации FRM_87 или доступного канала."
            return
        }

        let channels = function.frm87LampReferenceIDs
        guard !channels.isEmpty, channels.count <= 4,
              Set(channels).count == channels.count,
              channels.allSatisfy({ $0 <= 0x1F }) else { return }

        lightTestRunning = true
        activeFRM87FunctionID = function.id
        // A timeout can still mean the ECU accepted the request. Treat the
        // control session as active until ReturnControlToECU is acknowledged.
        frm87ManualControlActive = true
        defer {
            activeFRM87FunctionID = nil
            lightTestRunning = false
        }

        for channel in channels {
            let request = BMWFRM87OutputControl.makeLampDigitalRequest(
                channelID: channel,
                enabled: enabled
            )
            let record = await sendFRM87ControlRequest(
                name: "MANUAL_\(enabled ? "ON" : "OFF")_\(String(format: "%02X", channel))",
                request: request,
                localIdentifier: 0x01,
                positiveResponsePrefix: [0x70, 0x01]
            )
            guard record.status == .positive else {
                setFRM87OutputSafetyLockout(true)
                lastLampTestMessage = "FRM не подтвердил команду для канала 0x\(String(format: "%02X", channel)). Сеанс управления оставлен активным; попробуй вернуть управление FRM."
                return
            }
        }

        lastLampTestMessage = "FRM положительно ответил на команду \(enabled ? "ON" : "OFF") для «\(function.title)». Управление остаётся у диагностического тестера до команды возврата."
    }

    func returnFRM87ManualControlToECU() async {
        guard isConnected, !lightTestRunning, frm87ManualControlActive else { return }
        lightTestRunning = true
        defer { lightTestRunning = false }
        let record = await sendFRM87ControlRequest(
            name: "MANUAL_RETURN_CONTROL_TO_ECU",
            request: BMWFRM87OutputControl.returnControlRequest,
            localIdentifier: 0x01,
            positiveResponsePrefix: [0x70, 0x01]
        )
        if record.status == .positive {
            frm87ManualControlActive = false
            lastLampTestMessage = "FRM подтвердил ReturnControlToECU. Управление выходами возвращено блоку автомобиля."
        } else {
            setFRM87OutputSafetyLockout(true)
            lastLampTestMessage = "Не удалось подтвердить ReturnControlToECU. Не отключай питание автомобиля; выключи зажигание и отсоедини адаптер для сброса диагностического управления."
        }
    }

    func performFRM87ExperimentalLampPulse(for function: LightFunction) async {
        guard canRunFRM87ExperimentalOutput(for: function) else {
            lastLampTestMessage = "Импульс не отправлен: нет активного KWP-соединения, подтверждённого FRM_87 или доступного канала."
            return
        }

        lightTestRunning = true
        activeFRM87FunctionID = function.id
        defer {
            activeFRM87FunctionID = nil
            lightTestRunning = false
        }

        let channels = function.frm87LampReferenceIDs
        log("========== EXPERIMENTAL FRM_87 OUTPUT ==========")
        log("Функция: \(function.title)")
        log("LampNrTexte ORT: \(channels.map { String(format: "%02X", $0) }.joined(separator: ", "))")
        log("Команда: STEUERN_LAMPEN_DIGITAL · ShortTermAdjustment 0x07")
        log("ВНИМАНИЕ: экспериментальный live output; статусные байты не декодируются.")

        // Low beam has a dedicated FRM_87 Tool32 job (local ID 0x22).
        // High beam and other mapped outputs continue to use individual LampNrTexte channels.
        let commands: [(name: String, on: [UInt8], off: [UInt8], localIdentifier: UInt8, positiveResponsePrefix: [UInt8])] =
            function.id == "front_low_beam"
            ? [(
                name: "STEUERN_AL_EINSCHALTEN",
                on: BMWFRM87OutputControl.makeLowBeamRequest(enabled: true),
                off: BMWFRM87OutputControl.makeLowBeamRequest(enabled: false),
                localIdentifier: 0x22,
                positiveResponsePrefix: [0x70, 0x22]
            )]
            : channels.map { channel in
                (
                    name: "STEUERN_LAMPEN_DIGITAL_\(String(format: "%02X", channel))",
                    on: BMWFRM87OutputControl.makeLampDigitalRequest(channelID: channel, enabled: true),
                    off: BMWFRM87OutputControl.makeLampDigitalRequest(channelID: channel, enabled: false),
                    localIdentifier: 0x01,
                    positiveResponsePrefix: [0x70, 0x01]
                )
            }

        log("Команды: \\(commands.map { $0.name }.joined(separator: ", "))")
        var attemptedCommands: [Int] = []
        var activationSuccess = true

        for (index, command) in commands.enumerated() {
            // Queue recovery before sending ON: even a timeout may mean the ECU
            // accepted the command and the response was lost.
            attemptedCommands.append(index)
            let record = await sendFRM87ControlRequest(
                name: "EXPERIMENTAL_ON_\\(command.name)",
                request: command.on,
                localIdentifier: command.localIdentifier,
                positiveResponsePrefix: command.positiveResponsePrefix
            )
            if record.status != .positive {
                activationSuccess = false
                break
            }
        }

        if activationSuccess {
            // Cancellation shortens the wait but must not skip the OFF recovery
            // sequence below. A force-quit or iOS process suspension can still
            // interrupt all in-process cleanup; the UI warns about this limit.
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
            } catch {
                log("EXPERIMENTAL OUTPUT: wait interrupted; continuing with OFF recovery")
            }
        }

        if Task.isCancelled {
            log("EXPERIMENTAL OUTPUT: task cancelled; OFF recovery will still be attempted")
        }

        var offSuccess = !attemptedCommands.isEmpty
        for index in attemptedCommands {
            let command = commands[index]
            let record = await sendFRM87ControlRequest(
                name: "EXPERIMENTAL_OFF_\\(command.name)",
                request: command.off,
                localIdentifier: command.localIdentifier,
                positiveResponsePrefix: command.positiveResponsePrefix
            )
            if record.status != .positive {
                offSuccess = false
            }
        }

        var release = await sendFRM87ControlRequest(
            name: "EXPERIMENTAL_RETURN_CONTROL_TO_ECU",
            request: BMWFRM87OutputControl.returnControlRequest,
            localIdentifier: 0x01,
            positiveResponsePrefix: [0x70, 0x01]
        )
        var releaseSuccess = release.status == .positive
        var usedSessionFallback = false

        if !releaseSuccess {
            release = await sendFRM87ControlRequest(
                name: "EXPERIMENTAL_RETURN_CONTROL_RETRY",
                request: BMWFRM87OutputControl.returnControlRequest,
                localIdentifier: 0x01,
                positiveResponsePrefix: [0x70, 0x01]
            )
            releaseSuccess = release.status == .positive
        }

        if !releaseSuccess {
            let stop = await sendFRM87ControlRequest(
                name: "EXPERIMENTAL_STOP_SESSION_FALLBACK",
                request: BMWFRM87OutputControl.stopDiagnosticSessionRequest,
                localIdentifier: 0xFF,
                positiveResponsePrefix: [0x60]
            )
            releaseSuccess = stop.status == .positive
            usedSessionFallback = releaseSuccess
        }

        guard releaseSuccess else {
            setFRM87OutputSafetyLockout(true)
            lastLampTestMessage = "КРИТИЧНО: не подтверждён возврат управления FRM. Дальнейшие команды заблокированы. Выключи зажигание и физически отключи адаптер."
            log("EXPERIMENTAL OUTPUT: RETURN CONTROL FAILED · SAFETY LOCKOUT")
            return
        }

        if BMWFRM87OutputControl.requiresSafetyLockout(
            offConfirmed: offSuccess,
            returnControlConfirmed: releaseSuccess,
            usedSessionFallback: usedSessionFallback
        ) {
            setFRM87OutputSafetyLockout(true)
            lastLampTestMessage = usedSessionFallback
                ? "FRM не подтвердил ReturnControlToECU; диагностическая сессия остановлена резервной командой. Блокировка до выключения зажигания и отключения адаптера."
                : "Не подтверждено выключение одного из каналов. Блокировка до выключения зажигания и отключения адаптера."
            return
        }

        lastLampTestMessage = activationSuccess
            ? "FRM положительно ответил на ON и OFF для \(function.title); возврат управления подтверждён. Фактическое свечение нужно оценить визуально."
            : "ON не получил положительного ответа; OFF отправлен для всех затронутых каналов, возврат управления подтверждён."
        log("EXPERIMENTAL OUTPUT COMPLETE · activation=\(activationSuccess) · off=\(offSuccess) · return=\(releaseSuccess)")
    }

    func lampStatusSummary(for function: LightFunction) -> String? {
        let referenceIDs = function.frm87LampReferenceIDs
        guard !referenceIDs.isEmpty else {
            return "Сопоставление с FRM_87 не подтверждено"
        }

        let formattedIDs = referenceIDs
            .map { String(format: "%02X", $0) }
            .joined(separator: ", ")
        return "Справочные ID LampNrTexte: \(formattedIDs) · live-каналы не подтверждены"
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

    // MARK: - KWP frame extraction

    /// Извлекает KWP-кадр из смешанного ответа ELM:
    /// BUS INIT / OK / HEX-данные / prompt могут приходить одним потоком
    /// и разбиваться BLE на произвольные фрагменты.
    private func extractKWPFrame(from response: String) -> [UInt8]? {
        let upper = response.uppercased()
        let pattern = "[0-9A-F]{10,}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }

        let nsString = upper as NSString
        let matches = regex.matches(
            in: upper,
            range: NSRange(location: 0, length: nsString.length)
        )

        for match in matches {
            let run = nsString.substring(with: match.range)
            guard run.count.isMultiple(of: 2) else { continue }

            let bytes = parseDiagnosticHex(run)
            guard let format = bytes.first else { continue }

            let addressMode = format & 0xC0
            guard addressMode == 0x80 || addressMode == 0xC0 else {
                continue
            }

            let shortPayloadLength = Int(format & 0x3F)
            let expectedLength: Int

            if shortPayloadLength > 0 {
                expectedLength = 4 + shortPayloadLength
            } else {
                // Extended KWP frames carry the payload length after
                // the two address bytes (byte index 3).
                guard bytes.count >= 6, bytes[3] > 0 else {
                    continue
                }
                expectedLength = 5 + Int(bytes[3])
            }

            guard expectedLength >= 6, bytes.count >= expectedLength else {
                continue
            }

            let candidate = Array(bytes.prefix(expectedLength))
            if (try? BMWKWPCodec.parseFrame(candidate)) != nil {
                return candidate
            }
        }

        return nil
    }

    // MARK: - Diagnostic response analyzer

    private func appendAnalyzedDiagnosticResponse(_ response: String) {
        // ELM may prepend BUS INIT / OK to a valid KWP frame. Extract the
        // frame first, then pass only its bytes to the shared analyzer.
        // This keeps the live log and the dedicated analyzer on one parser.
        let candidate: String
        if let frameBytes = extractKWPFrame(from: response) {
            candidate = BMWKWPCodec.hex(frameBytes)
        } else {
            candidate = response
        }

        let analysis = BMWDiagnosticResponseAnalyzer.analyze(candidate)
        log("[\(analysis.type.rawValue)] \(analysis.normalizedValue)")
        log(analysis.explanation)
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
                target: BMWFRMProbe.targetAddress
            )

            log("TX SAMPLE: \(BMWKWPCodec.hex(request))")

            var response: [UInt8] = [
                0x82,
                BMWFRMProbe.testerAddress,
                BMWFRMProbe.targetAddress,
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
            log("KWP CODEC TEST: PASSED")

            // Regression test based on the real vLinker response:
            // ELM status text + complete KWP frame + prompt.
            // Имитируем произвольное разбиение одного ответа на BLE-уведомления,
            // включая разрыв внутри HEX-байта.
            let liveResponseChunks = [
                "BUS INIT: OK\r\n9FF1725A8",
                "0000009128184101205C047582006040409000C04070000030300000000D6",
                "\r\n>"
            ]
            let liveResponseFixture = liveResponseChunks.joined()

            guard let extractedFrame = extractKWPFrame(from: liveResponseFixture) else {
                log("KWP STREAM EXTRACTION TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }

            let extracted = try BMWKWPCodec.parseFrame(extractedFrame)
            guard extracted.raw.count == 35,
                  extracted.target == 0xF1,
                  extracted.source == 0x72,
                  extracted.payload.starts(with: [0x5A, 0x80]),
                  extracted.raw.last == 0xD6 else {
                log("KWP STREAM EXTRACTION TEST: FAILED - frame mismatch")
                throw BMWKWPCodecError.invalidLength
            }

            log("KWP STREAM EXTRACTION TEST: PASSED")
            log("LIVE FIXTURE: 35 bytes, target F1, source 72, checksum D6")

            var corruptedFrame = extractedFrame
            corruptedFrame[corruptedFrame.count - 1] ^= 0x01

            guard (try? BMWKWPCodec.parseFrame(corruptedFrame)) == nil else {
                log("KWP CHECKSUM REJECTION TEST: FAILED")
                throw BMWKWPCodecError.invalidChecksum
            }

            log("KWP CHECKSUM REJECTION TEST: PASSED")

            // Regression fixture for the extended-length format observed
            // in the E90 FRM_87 30 02 01 / 30 16 01 status responses.
            let extendedPayload: [UInt8] = [0x70, 0x02] +
                Array(repeating: 0x00, count: 97)
            var extendedFrame: [UInt8] = [
                0x80, 0xF1, 0x72, UInt8(extendedPayload.count)
            ]
            extendedFrame.append(contentsOf: extendedPayload)
            extendedFrame.append(BMWKWPCodec.calculateChecksum(extendedFrame))

            let extendedParsed = try BMWKWPCodec.parseFrame(extendedFrame)
            guard extendedParsed.raw.count == 104,
                  extendedParsed.payload.count == 99,
                  extendedParsed.payload.starts(with: [0x70, 0x02]),
                  BMWFRM1Diagnostic.isFRMAddressResponse(extendedParsed.raw) else {
                log("KWP EXTENDED-LENGTH TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("KWP EXTENDED-LENGTH TEST: PASSED")

            // A valid checksum is not enough: the source/target must still
            // identify the expected FRM at 0x72 and tester at 0xF1.
            var wrongAddressFrame = extendedFrame
            wrongAddressFrame[1] = 0x70
            wrongAddressFrame[wrongAddressFrame.count - 1] =
                BMWKWPCodec.calculateChecksum(Array(wrongAddressFrame.dropLast()))
            guard (try? BMWKWPCodec.parseFrame(wrongAddressFrame)) != nil,
                  !BMWFRM1Diagnostic.isFRMAddressResponse(wrongAddressFrame) else {
                log("KWP ADDRESS REJECTION TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("KWP ADDRESS REJECTION TEST: PASSED")

            let truncatedExtendedFrame = Array(extendedFrame.dropLast())
            guard (try? BMWKWPCodec.parseFrame(truncatedExtendedFrame)) == nil else {
                log("KWP TRUNCATED FRAME REJECTION TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("KWP TRUNCATED FRAME REJECTION TEST: PASSED")

            var zeroLengthExtendedFrame: [UInt8] = [0x80, 0xF1, 0x72, 0x00, 0x00]
            zeroLengthExtendedFrame.append(
                BMWKWPCodec.calculateChecksum(zeroLengthExtendedFrame)
            )
            guard (try? BMWKWPCodec.parseFrame(zeroLengthExtendedFrame)) == nil else {
                log("KWP ZERO-LENGTH EXTENDED REJECTION TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("KWP ZERO-LENGTH EXTENDED REJECTION TEST: PASSED")

            var corruptedExtendedFrame = extendedFrame
            corruptedExtendedFrame[corruptedExtendedFrame.count - 1] ^= 0x01
            guard (try? BMWKWPCodec.parseFrame(corruptedExtendedFrame)) == nil else {
                log("KWP EXTENDED CHECKSUM REJECTION TEST: FAILED")
                throw BMWKWPCodecError.invalidChecksum
            }
            log("KWP EXTENDED CHECKSUM REJECTION TEST: PASSED")

            let extendedStreamFixture = "BUS INIT: OK\r\n" +
                BMWKWPCodec.hex(extendedFrame).replacingOccurrences(of: " ", with: "") +
                "\r\n>"
            guard let extractedExtended = extractKWPFrame(from: extendedStreamFixture),
                  extractedExtended == extendedFrame else {
                log("KWP EXTENDED STREAM EXTRACTION TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("KWP EXTENDED STREAM EXTRACTION TEST: PASSED")

            guard BMWFRM87RawStatusDecoder.capturedFixtureSelfTest() else {
                log("FRM_87 RAW STATUS STRUCTURE TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("FRM_87 RAW STATUS STRUCTURE TEST: PASSED")
            log("Indexed raw bytes validated; lamp-state meanings remain undecoded")

            guard BMWFRM87OutputControl.requestFixtureSelfTest() else {
                log("FRM_87 OUTPUT REQUEST BYTE TEST: FAILED")
                throw BMWKWPCodecError.invalidLength
            }
            log("FRM_87 OUTPUT REQUEST BYTE TEST: PASSED")
            log("ON/OFF, ReturnControlToECU and StopDiagnosticSession bytes match the documented SGBD schema")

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
        connectingPeripheralID = match.identifier
        log("Подключение к \(match.name ?? "vLinker")")

        central.stopScan()
        match.delegate = self
        central.connect(match, options: nil)
    }

    func disconnect() {
        guard !lightTestRunning else {
            lastLampTestMessage = "Отключение заблокировано до завершения теста и возврата управления FRM."
            log("BLE disconnect blocked while FRM_87 output test is running")
            return
        }

        if frm87ManualControlActive {
            Task {
                await returnFRM87ManualControlToECU()
                if !frm87ManualControlActive {
                    self.disconnect()
                }
            }
            lastLampTestMessage = "Сначала возвращаю управление FRM блоку автомобиля…"
            return
        }

        testTask?.cancel()
        testTask = nil

        if let peripheral = connectedPeripheral {
            log("Запрошено отключение BLE")
            central.cancelPeripheralConnection(peripheral)
            return
        }

        if let pendingID = connectingPeripheralID,
           let peripheral = peripherals[pendingID] {
            log("Отменено ожидающее BLE-подключение")
            central.cancelPeripheralConnection(peripheral)
            return
        }

        log("Отключение: активного или ожидающего соединения нет")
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

    // MARK: - One-click adapter setup + FRM1 probe

    func identifyOBDAdapter() {

        guard obdReady else {
            log("Ошибка: OBD-канал ещё не готов")
            return
        }

        guard !obdTestRunning else {
            log("Диагностическая проверка уже выполняется")
            return
        }

        guard !lightTestRunning else {
            log("Тест лампы ещё выполняется; параллельная диагностика заблокирована")
            return
        }

        guard let peripheral = connectedPeripheral,
              obdWriteCharacteristic != nil,
              peripheral.state == .connected else {

            log("Ошибка: канал отправки не найден или BLE отключён")
            return
        }

        selectedProfile = .kwpFast
        selectedBMWProtocol = "BMW GT1 / KWP Fast Init"

        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false
        lastBMWResponse = nil

        obdTestRunning = true
        stateText = "Настройка адаптера и проверка FRM..."

        runBMWKWPCodecSelfTest()

        log("========== BMW FULL DIAGNOSTIC TEST ==========")
        log("Адаптер: vLinker BM+")
        log("Транспорт: BLE / ELM327")
        log("Профиль: KWP Fast Init")
        log("После настройки будут выполнены запросы чтения идентификаторов ECU.")
        log("Режим запроса: только чтение.")

        testTask = Task { @MainActor [weak self] in

            guard let self else {
                return
            }

            defer {
                self.obdTestRunning = false
                self.testTask = nil
            }

            // Этап 1. Настройка ELM327.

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

                if Task.isCancelled {
                    self.log("Проверка отменена")
                    return
                }

                guard let response = await self.sendELMCommand(
                    command,
                    timeoutNanoseconds: timeout
                ) else {

                    self.log("GT1 TIMEOUT: \(command)")
                    self.stateText = "Тайм-аут настройки адаптера"
                    return
                }

                replies[command] = response

                self.log("GT1 RX \(command): \(response)")
            }

            // Этап 2. Проверка настройки протокола.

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

            guard self.bmwGT1ProfileReady else {

                self.stateText =
                    "KWP Fast Init не подтверждён"

                self.log("GT1 PROFILE: NOT CONFIRMED")
                self.log("FRM-запрос не отправлен.")
                self.log("Проверь ответы ATSP5, ATST40, ATDP, ATDPN.")

                return
            }

            self.log("GT1 PROFILE: OK")
            self.log("KWP Fast Init подтверждён настройками ELM.")
            self.stateText = "Настройка завершена. Подготовка запроса FRM..."

            if Task.isCancelled {
                return
            }

            // Этап 3. Установка диагностического заголовка.

            self.ecuIdentificationRecords.removeAll()
            self.frm87ServiceRecords.removeAll()
            self.frm87LampSnapshot = .empty
            self.log("========== FRM1 IDENTIFICATION ==========")
            self.log("Предполагаемый адрес FRM: 0x72")
            self.log("Адрес тестера: 0xF1")
            self.log("Команда чтения: 1A 80")

            let sampleFrame = BMWFRMProbe.makeSampleRequest()

            self.log(
                "Расчётный KWP-кадр: \(BMWKWPCodec.hex(sampleFrame))"
            )

            guard let headerResponse = await self.sendELMCommand(
                BMWFRMProbe.headerCommand,
                timeoutNanoseconds: 3_000_000_000
            ) else {

                self.log("FRM HEADER: TIMEOUT")
                self.stateText = "Тайм-аут установки заголовка FRM"
                return
            }

            self.log("FRM HEADER RX: \(headerResponse)")

            let headerNormalized = headerResponse
                .uppercased()
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")
                .replacingOccurrences(of: ">", with: "")

            guard headerNormalized.contains("OK") else {

                self.log("Адаптер не подтвердил заголовок FRM.")
                self.stateText = "Заголовок FRM не принят адаптером"
                return
            }

            if Task.isCancelled {
                return
            }

            // Этап 4. Отправка запроса идентификации.

            self.stateText = "Ожидание ответа диагностического блока..."

            self.log("FRM TX: \(BMWFRMProbe.identificationCommand)")
            let identificationStartedAt = DispatchTime.now().uptimeNanoseconds

            guard let response = await self.sendELMCommand(
                BMWFRMProbe.identificationCommand,
                timeoutNanoseconds: 5_000_000_000
            ) else {
                let elapsed = Int((DispatchTime.now().uptimeNanoseconds - identificationStartedAt) / 1_000_000)
                self.recordECUProbe(
                    command: "1A80",
                    option: 0x80,
                    status: .timeout,
                    durationMilliseconds: elapsed
                )
                self.log("FRM RX: тайм-аут")
                self.stateText = "Ответ от FRM не получен"
                return
            }

            let identificationDuration = Int((DispatchTime.now().uptimeNanoseconds - identificationStartedAt) / 1_000_000)

            // Этап 5. Проверка полного KWP-кадра и чтение идентификаторов.
            // Все запросы ниже являются сервисами чтения (1A xx).

            self.log("FRM RAW RESPONSE: \(response)")

            let parsedResponse = self.parseBMWResponse(response)
            self.log(
                "RESPONSE STATUS: \(self.responseStatusText(parsedResponse.status))"
            )
            self.appendAnalyzedDiagnosticResponse(response)

            let compact = response
                .uppercased()
                .filter { !$0.isWhitespace && $0 != ">" }

            guard let frameBytes = self.extractKWPFrame(from: response),
                  let frame = try? BMWKWPCodec.parseFrame(frameBytes) else {
                if compact.contains("NODATA") || compact.contains("UNABLETOCONNECT") {
                    self.stateText = "FRM не ответил на запрос"
                } else {
                    self.stateText = "Ответ получен, но KWP-кадр не распознан"
                }
                self.recordECUProbe(command: "1A80", option: 0x80, status: .malformed, durationMilliseconds: identificationDuration, rawResponse: response)
                self.log("Корректный полный KWP-кадр не обнаружен.")
                self.log("Проверены HEX-последовательности внутри смешанного ответа ELM.")
                self.log("Сохрани весь журнал для анализа.")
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
            self.log("RESPONSE PAYLOAD: \(BMWKWPCodec.hex(frame.payload))")
            self.log("KWP CHECKSUM: OK")

            guard frame.target == BMWFRMProbe.testerAddress,
                  frame.source == BMWFRMProbe.targetAddress else {
                self.recordECUProbe(command: "1A80", option: 0x80, status: .addressMismatch, durationMilliseconds: identificationDuration, rawResponse: response, frame: frame)
                self.stateText = "Ответ получен от другого адреса"
                self.log("Адрес ответа не совпал с ожидаемым.")
                self.log("Ожидался источник 0x72 и получатель 0xF1.")
                return
            }

            guard BMWFRM1Diagnostic.isPositiveIdentificationResponse(frame.raw) else {
                let status: BMWECUProbeStatus = frame.payload.starts(with: [0x7F, 0x1A]) ? .negative : .unexpectedResponse
                self.recordECUProbe(command: "1A80", option: 0x80, status: status, durationMilliseconds: identificationDuration, rawResponse: response, frame: frame)
                self.stateText = "ECU 0x72 ответил, но 1A 80 не подтверждён"
                self.log("Ожидался положительный ответ 5A 80.")
                if frame.payload.starts(with: [0x7F, 0x1A]) {
                    self.log("NEGATIVE RESPONSE: 7F 1A")
                }
                return
            }

            let primaryRecord = self.recordECUProbe(
                command: "1A80",
                option: 0x80,
                status: .positive,
                durationMilliseconds: identificationDuration,
                rawResponse: response,
                frame: frame,
                identifier: Array(frame.payload.dropFirst(2))
            )
            if let candidate = primaryRecord.leadingBMWPartNumberCandidate {
                self.log("1A 80 BMW PART NUMBER CANDIDATE: \(candidate)")
            }
            self.log("POSITIVE IDENTIFICATION RESPONSE")
            self.log("Ответ соответствует запросу 1A 80.")
            self.stateText = "ECU 0x72 ответил. Чтение идентификаторов..."

            // Дополнительные идентификаторы ECU.
            // Не меняем заголовок и не выполняем никаких записывающих сервисов.
            let identificationProbes: [(command: String, expected: UInt8)] = [
                ("1A87", 0x87),
                ("1A89", 0x89),
                ("1A91", 0x91)
            ]

            for probe in identificationProbes {
                if Task.isCancelled { return }

                self.log("IDENT TX: \(probe.command)")
                let probeStartedAt = DispatchTime.now().uptimeNanoseconds

                guard let raw = await self.sendELMCommand(
                    probe.command,
                    timeoutNanoseconds: 5_000_000_000
                ) else {
                    let elapsed = Int((DispatchTime.now().uptimeNanoseconds - probeStartedAt) / 1_000_000)
                    self.recordECUProbe(
                        command: probe.command,
                        option: probe.expected,
                        status: .timeout,
                        durationMilliseconds: elapsed
                    )
                    self.log("IDENT \(String(format: "%02X", probe.expected)) TIMEOUT")
                    continue
                }

                let probeDuration = Int((DispatchTime.now().uptimeNanoseconds - probeStartedAt) / 1_000_000)
                self.appendAnalyzedDiagnosticResponse(raw)
                let normalized = raw
                    .uppercased()
                    .filter { !$0.isWhitespace && $0 != ">" }

                guard let probeBytes = self.extractKWPFrame(from: raw),
                      let probeFrame = try? BMWKWPCodec.parseFrame(probeBytes) else {
                    self.recordECUProbe(command: probe.command, option: probe.expected, status: .malformed, durationMilliseconds: probeDuration, rawResponse: raw)
                    self.log("IDENT \(String(format: "%02X", probe.expected)): KWP FRAME INVALID")
                    self.log("IDENT RAW \(probe.command): \(raw)")
                    continue
                }

                guard probeFrame.target == BMWFRMProbe.testerAddress,
                      probeFrame.source == BMWFRMProbe.targetAddress else {
                    self.recordECUProbe(command: probe.command, option: probe.expected, status: .addressMismatch, durationMilliseconds: probeDuration, rawResponse: raw, frame: probeFrame)
                    self.log("IDENT \(String(format: "%02X", probe.expected)): ADDRESS MISMATCH")
                    self.log("IDENT FRAME: \(BMWKWPCodec.hex(probeFrame.raw))")
                    continue
                }

                guard BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                    probeFrame.raw,
                    option: probe.expected
                ) else {
                    let status: BMWECUProbeStatus = probeFrame.payload.starts(with: [0x7F, 0x1A]) ? .negative : .unexpectedResponse
                    self.recordECUProbe(command: probe.command, option: probe.expected, status: status, durationMilliseconds: probeDuration, rawResponse: raw, frame: probeFrame)
                    self.log("IDENT \(String(format: "%02X", probe.expected)): NO POSITIVE RESPONSE")
                    self.log("IDENT PAYLOAD: \(BMWKWPCodec.hex(probeFrame.payload))")
                    continue
                }

                let identifier = Array(probeFrame.payload.dropFirst(2))
                let identificationRecord = self.recordECUProbe(
                    command: probe.command,
                    option: probe.expected,
                    status: .positive,
                    durationMilliseconds: probeDuration,
                    rawResponse: raw,
                    frame: probeFrame,
                    identifier: identifier
                )
                if let partNumber = identificationRecord.decodedBMWManufacturerPartNumber {
                    self.log("BMW MANUFACTURER HARDWARE NUMBER 1A \(String(format: "%02X", probe.expected)): \(partNumber)")
                }
                if identificationRecord.confirmsKnownBMWFRMPartNumber {
                    self.log("FRM IDENTITY CONFIRMED: BMW OEM 61359128184 via repeated 1A 91 identifier")
                }
                let hex = BMWKWPCodec.hex(identifier)
                let ascii = String(
                    identifier.map { byte in
                        (32...126).contains(byte) ? Character(UnicodeScalar(byte)) : "."
                    }
                )

                self.log("KWP RX FRAME: \(BMWKWPCodec.hex(probeFrame.raw))")
                self.log("KWP CHECKSUM: OK")
                self.log("IDENT \(String(format: "%02X", probe.expected)): \(hex)")
                self.log("IDENT ASCII \(String(format: "%02X", probe.expected)): \(ascii)")
            }

            if self.ecuIdentificationRecords.contains(where: { $0.confirmsKnownBMWFRMPartNumber }) {
                await self.runFRM87StatusProbes()
                let positiveStatusIdentifiers = Set(
                    self.frm87ServiceRecords
                        .filter { $0.status == .positive }
                        .map { $0.localIdentifier }
                )
                if positiveStatusIdentifiers.isEmpty {
                    self.stateText = "FRM_87 идентифицирован; ответы статусов не получены"
                } else {
                    self.stateText = "FRM_87 идентифицирован; получено ответов статусов: \(positiveStatusIdentifiers.count), формат каналов не декодирован"
                }
            } else {
                self.stateText = "Идентификация ECU 0x72 завершена; тип блока не подтверждён"
            }
            self.log("========== TEST FINISHED ==========")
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
            resetTransportState(message: "Bluetooth выключен")
            log("Bluetooth выключен")

        case .unauthorized:
            resetTransportState(message: "Нет разрешения Bluetooth")
            log("Нет разрешения на использование Bluetooth")

        case .unsupported:
            resetTransportState(message: "Bluetooth недоступен")
            log("Устройство не поддерживает Bluetooth")

        case .resetting:
            resetTransportState(message: "Перезапуск Bluetooth…")
            log("Bluetooth перезапускается")

        case .unknown:
            resetTransportState(message: "Состояние Bluetooth неизвестно")
            log("Неизвестное состояние Bluetooth")

        @unknown default:
            resetTransportState(message: "Неизвестное состояние Bluetooth")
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
        guard connectingPeripheralID == peripheral.identifier else {
            log("Игнорирован устаревший BLE callback подключения")
            central.cancelPeripheralConnection(peripheral)
            return
        }

        connectingPeripheralID = nil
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
        guard connectingPeripheralID == peripheral.identifier else {
            log("Игнорирован устаревший BLE callback ошибки подключения")
            return
        }

        connectingPeripheralID = nil
        let reason = error?.localizedDescription ?? "неизвестно"
        resetTransportState(message: "Ошибка подключения: \(reason)")
        log("ОШИБКА ПОДКЛЮЧЕНИЯ: \(reason)")
    }

    func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        guard connectedPeripheral?.identifier == peripheral.identifier
                || connectingPeripheralID == peripheral.identifier else {
            log("Игнорирован устаревший BLE callback отключения")
            return
        }

        connectingPeripheralID = nil
        let reason = error.map { "Соединение разорвано: \($0.localizedDescription)" }
            ?? "Соединение разорвано"
        resetTransportState(message: reason)

        if let error {
            log("BLE ОТКЛЮЧЁН С ОШИБКОЙ: \(error.localizedDescription)")
        } else {
            log("BLE СОЕДИНЕНИЕ ЗАКРЫТО")
        }
    }

    private func resetTransportState(message: String) {
        if frm87ManualControlActive {
            setFRM87OutputSafetyLockout(true)
            lastLampTestMessage = "Соединение потеряно при активном управлении FRM. Блокировка сохранена до выключения зажигания и отключения адаптера."
            frm87ManualControlActive = false
        }
        testTask?.cancel()
        testTask = nil

        isConnected = false
        obdReady = false
        obdTestRunning = false
        bmwGT1ProfileReady = false
        bmwProtocolInitialized = false
        selectedProfile = nil
        lastBMWResponse = nil

        connectedPeripheral = nil
        connectingPeripheralID = nil
        obdWriteCharacteristic = nil
        obdNotifyCharacteristic = nil
        bmwNativeCharacteristic = nil

        responseBuffer = ""
        gattDetails = [message]
        stateText = message
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverServices error: Error?
    ) {
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            log("Игнорировано GATT-событие от неактивного адаптера")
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
            log("Игнорировано GATT-событие от неактивного адаптера")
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
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            log("Игнорировано GATT-событие от неактивного адаптера")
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
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            log("Игнорировано GATT-событие от неактивного адаптера")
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
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            log("Игнорировано GATT-событие от неактивного адаптера")
            return
        }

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
        guard connectedPeripheral?.identifier == peripheral.identifier else {
            log("Игнорировано GATT-событие от неактивного адаптера")
            return
        }

        if let error {
            log("RSSI ERROR: \(error.localizedDescription)")
        } else {
            log("BLE RSSI: \(RSSI) dBm")
        }
    }
}
