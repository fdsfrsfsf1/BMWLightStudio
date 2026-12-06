
import Foundation

// MARK: - BMW K-Line transport

protocol BMWKLineTransport {
    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8]
}

enum BMWKLineTransportError: LocalizedError {
    case emptyRequest
    case realTransportNotConfigured
    case timeout
    case cancelled

    var errorDescription: String? {
        switch self {
        case .emptyRequest:
            return "Пустой диагностический запрос"
        case .realTransportNotConfigured:
            return "Диагностический транспорт не настроен"
        case .timeout:
            return "Истекло время ожидания ответа"
        case .cancelled:
            return "Диагностический запрос отменён"
        }
    }
}

// MARK: - FRM1 diagnostic profile

enum BMWFRM1Diagnostic {

    // Адресный байт FRM в диагностике BMW E-серии.
    // Для конкретного автомобиля подтверждается только ответом блока.
    static let targetAddress: UInt8 = 0x72

    static let testerAddress: UInt8 = 0xF1

    // KWP2000: Read ECU Identification.
    // Только чтение, без изменения кодировок.
    static let identificationPayload: [UInt8] = [
        0x1A,
        0x80
    ]

    // Заголовок для ELM327 при KWP Fast Init.
    static let elmHeaderCommand = "ATSH8272F1"

    static let elmRequestCommand = "1A80"

    // Полный ожидаемый KWP-запрос:
    // 82 72 F1 1A 80 checksum
    static func makeIdentificationFrame() -> [UInt8] {
        var frame: [UInt8] = [
            0x82,
            targetAddress,
            testerAddress
        ]

        frame.append(contentsOf: identificationPayload)

        let checksum = UInt8(
            frame.reduce(0) {
                ($0 + Int($1)) & 0xFF
            }
        )

        frame.append(checksum)

        return frame
    }

    static func isFRMAddressResponse(
        _ frame: [UInt8]
    ) -> Bool {

        guard frame.count >= 6 else {
            return false
        }

        let format = frame[0]
        let addressMode = format & 0xC0
        let payloadLength = Int(format & 0x3F)

        // KWP кадр должен использовать допустимый формат адресации.
        // Одной совпавшей пары адресов недостаточно для признания ответа FRM.
        guard (addressMode == 0x80 || addressMode == 0xC0),
              payloadLength > 0,
              frame.count == 4 + payloadLength else {
            return false
        }

        let expectedChecksum = UInt8(
            frame.dropLast().reduce(0) {
                ($0 + Int($1)) & 0xFF
            }
        )

        guard frame.last == expectedChecksum else {
            return false
        }

        return frame[1] == testerAddress
            && frame[2] == targetAddress
    }

    static func isPositiveIdentificationResponse(
        _ frame: [UInt8],
        option: UInt8 = 0x80
    ) -> Bool {

        guard isFRMAddressResponse(frame) else {
            return false
        }

        let payload = Array(frame[3..<(frame.count - 1)])

        // Positive response service must echo the exact requested option.
        return payload.starts(with: [0x5A, option])
    }
}

// MARK: - Structured BMW ECU identification payload

/// Conservatively decodes only layouts observed in the captured E90 session.
/// Unknown bytes remain available as raw HEX and never become a guessed part number.
struct BMWECUIdentificationPayload {
    let option: UInt8
    let data: [UInt8]

    var title: String {
        switch option {
        case 0x80: return "Данные идентификации ECU · 1A 80"
        case 0x87: return "Аппаратный номер ECU · 1A 87"
        case 0x89: return "Серийный номер ECU поставщика · 1A 89"
        case 0x91: return "Аппаратный номер производителя · 1A 91"
        default: return String(format: "Идентификатор 1A %02X", option)
        }
    }

    var byteCount: Int { data.count }

    var hex: String { data.map { String(format: "%02X", $0) }.joined(separator: " ") }

    var printableASCII: String {
        String(data.map { byte in
            (0x20...0x7E).contains(byte) ? Character(UnicodeScalar(byte)) : "."
        })
    }

    private func partNumber(from field: [UInt8]) -> String? {
        guard field.count == 6,
              field[0] == 0x00,
              field[1] == 0x00,
              field.dropFirst(2).allSatisfy({
                  ($0 >> 4) <= 9 && ($0 & 0x0F) <= 9
              }) else {
            return nil
        }
        let digits = field.dropFirst(2)
            .map { String(format: "%02X", $0) }
            .joined()
        let normalized = String(digits.drop(while: { $0 == "0" }))
        return normalized.isEmpty ? nil : normalized
    }

    /// The 1A 80 field is a candidate only; it is not sufficient on its own
    /// to confirm the ECU family.
    var leadingBMWPartNumberCandidate: String? {
        guard option == 0x80 else { return nil }
        return partNumber(from: Array(data.prefix(6)))
    }

    /// 1A 87 hardware number: decode only the captured three-group BCD layout.
    var decodedECUHardwareNumber: String? {
        guard option == 0x87, data.count == 18 else { return nil }
        let groups = stride(from: 0, to: data.count, by: 6).map {
            Array(data[$0..<($0 + 6)])
        }
        guard let first = groups.first,
              groups.allSatisfy({ $0 == first }) else {
            return nil
        }
        return partNumber(from: first)
    }

    /// Supplier serial is exposed only as printable ASCII; no numeric
    /// interpretation is inferred from it.
    var decodedSupplierSerial: String? {
        guard option == 0x89,
              !data.isEmpty,
              data.allSatisfy({ (0x20...0x7E).contains($0) }) else {
            return nil
        }
        return printableASCII
    }

    /// 1A 91 is accepted only when the same valid six-byte BCD field is
    /// repeated exactly three times, as in the captured response.
    var decodedBMWManufacturerPartNumber: String? {
        guard option == 0x91, data.count == 18 else { return nil }
        let groups = stride(from: 0, to: data.count, by: 6).map {
            Array(data[$0..<($0 + 6)])
        }
        guard let first = groups.first,
              groups.allSatisfy({ $0 == first }) else {
            return nil
        }
        return partNumber(from: first)
    }

    var hasRecognizedPayloadStructure: Bool {
        switch option {
        case 0x80:
            return leadingBMWPartNumberCandidate != nil
        case 0x87:
            return decodedECUHardwareNumber != nil
        case 0x89:
            return !data.isEmpty && data.allSatisfy { (0x20...0x7E).contains($0) }
        case 0x91:
            return decodedBMWManufacturerPartNumber != nil
        default:
            return false
        }
    }

    var confirmsKnownBMWFRMPartNumber: Bool {
        decodedBMWManufacturerPartNumber == "9128184"
    }

    static func parse(payload: [UInt8], option: UInt8) -> BMWECUIdentificationPayload? {
        guard payload.count >= 2,
              payload[0] == 0x5A,
              payload[1] == option else {
            return nil
        }
        return BMWECUIdentificationPayload(
            option: option,
            data: Array(payload.dropFirst(2))
        )
    }
}

// MARK: - FRM_87 lamp status snapshots

/// Read-only FRM_87 InputOutputControlByLocalIdentifier result data.
/// The SGBD table has channel IDs 0x00...0x1F; reserved channel 0x0C
/// may be omitted, so 31- or 32-value response layouts are accepted.
struct BMWFRM87LampSnapshot {
    var digitalStates: [UInt8]?
    var shortCircuitFlags: [UInt8]?
    var shortCircuitCounters: [UInt8]?

    static let empty = BMWFRM87LampSnapshot(
        digitalStates: nil,
        shortCircuitFlags: nil,
        shortCircuitCounters: nil
    )

    static func parse(payload: [UInt8], localIdentifier: UInt8) -> [UInt8]? {
        guard (payload.count == 33 || payload.count == 34),
              payload[0] == 0x70,
              payload[1] == localIdentifier else {
            return nil
        }
        let values = Array(payload.dropFirst(2))
        guard values.count == 31 || values.count == 32 else { return nil }
        return values
    }

    mutating func update(localIdentifier: UInt8, values: [UInt8]) {
        guard values.count == 31 || values.count == 32 else { return }
        switch localIdentifier {
        case 0x02: digitalStates = values
        case 0x14: shortCircuitFlags = values
        case 0x16: shortCircuitCounters = values
        default: break
        }
    }

    mutating func clear(localIdentifier: UInt8) {
        switch localIdentifier {
        case 0x02: digitalStates = nil
        case 0x14: shortCircuitFlags = nil
        case 0x16: shortCircuitCounters = nil
        default: break
        }
    }

    private func statusIndex(for channel: UInt8, valueCount: Int) -> Int? {
        guard channel < 32 else { return nil }
        if valueCount == 32 {
            return Int(channel)
        }
        if valueCount == 31 {
            guard channel != 0x0C else { return nil }
            return Int(channel) - (channel > 0x0C ? 1 : 0)
        }
        return nil
    }

    func digitalState(for channel: UInt8) -> UInt8? {
        guard let digitalStates,
              let index = statusIndex(for: channel, valueCount: digitalStates.count) else {
            return nil
        }
        return digitalStates[index]
    }

    func shortCircuitFlag(for channel: UInt8) -> UInt8? {
        guard let shortCircuitFlags,
              let index = statusIndex(for: channel, valueCount: shortCircuitFlags.count) else {
            return nil
        }
        return shortCircuitFlags[index]
    }

    func shortCircuitCounter(for channel: UInt8) -> UInt8? {
        guard let shortCircuitCounters,
              let index = statusIndex(for: channel, valueCount: shortCircuitCounters.count) else {
            return nil
        }
        return shortCircuitCounters[index]
    }
}

// MARK: - FRM_87 short-term lamp output control

/// Based on the FRM_87 SGBD job STEUERN_LAMPEN_DIGITAL:
/// local identifier 0x01, ShortTermAdjustment 0x07,
/// LampNrTexte channel followed by DigitalArgument (on=1, off=0).
/// The caller must always send ReturnControlToECU after the short pulse.
enum BMWFRM87OutputControl {
    static func makeLampDigitalRequest(channelID: UInt8, enabled: Bool) -> [UInt8] {
        [0x30, 0x01, 0x07, channelID, enabled ? 0x01 : 0x00]
    }

    static let returnControlRequest: [UInt8] = [0x30, 0x01, 0x00]
    static let stopDiagnosticSessionRequest: [UInt8] = [0x20]

    static func negativeResponseCode(_ payload: [UInt8], service: UInt8) -> UInt8? {
        guard payload.count >= 3, payload[0] == 0x7F, payload[1] == service else {
            return nil
        }
        return payload[2]
    }

    static func hexCommand(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined()
    }
}

// MARK: - Unavailable transport

struct BMWKLineUnavailableTransport: BMWKLineTransport {

    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8] {

        guard !frame.isEmpty else {
            throw BMWKLineTransportError.emptyRequest
        }

        try Task.checkCancellation()

        throw BMWKLineTransportError.realTransportNotConfigured
    }
}

// MARK: - Offline test

enum BMWKLineOfflineTest {

    static func run() -> String {
        let frame = BMWFRM1Diagnostic.makeIdentificationFrame()

        let hex = frame.map {
            String(format: "%02X", $0)
        }.joined(separator: " ")

        return """
        BMW KWP2000 OFFLINE TEST
        Expected FRM request: \(hex)
        Target address: 0x72
        Tester address: 0xF1
        Service: 1A 80
        Vehicle communication: NOT TESTED
        FRM1 response: NOT CONFIRMED
        """
    }
}
