import Foundation

// MARK: - BMW K-Line transport

/// Обмен диагностическими кадрами через адаптер, который реализует KWP2000.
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
    case invalidFrame
    case adapterRejectedHeader
    case noResponse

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
        case .invalidFrame:
            return "Некорректный KWP-кадр запроса"
        case .adapterRejectedHeader:
            return "Адаптер не подтвердил диагностический заголовок"
        case .noResponse:
            return "В ответе не найден KWP-кадр с ожидаемыми адресами"
        }
    }
}

// MARK: - FRM diagnostic profile

enum BMWFRM1Diagnostic {

    /// Адрес 0x72 используется как проверяемый профиль E-серии.
    /// Его соответствие FRM конкретного автомобиля подтверждается только ответом и данными ECU.
    static let targetAddress: UInt8 = 0x72
    static let testerAddress: UInt8 = 0xF1

    static let identificationPayload: [UInt8] = [0x1A, 0x80]

    /// Read-only identification options observed in the vehicle session.
    /// Keep the order explicit so the offline replay tests can verify the exact sequence.
    static let additionalIdentificationOptions: [UInt8] = [0x87, 0x89, 0x91]
    static let primaryIdentificationTimeoutNanoseconds: UInt64 = 5_000_000_000
    static let additionalIdentificationTimeoutNanoseconds: UInt64 = 4_000_000_000

    static func makeIdentificationFrame() throws -> [UInt8] {
        try makeIdentificationFrame(option: 0x80)
    }

    static func makeIdentificationFrame(option: UInt8) throws -> [UInt8] {
        try BMWKWPCodec.makeRequest(
            payload: [0x1A, option],
            target: targetAddress,
            tester: testerAddress
        )
    }

    static func isFRMAddressResponse(_ bytes: [UInt8]) -> Bool {
        guard let frame = try? BMWKWPCodec.parseFrame(bytes) else {
            return false
        }

        return frame.target == testerAddress &&
            frame.source == targetAddress
    }

    static func isPositiveIdentificationResponse(
        _ bytes: [UInt8],
        option: UInt8 = 0x80
    ) -> Bool {
        guard isFRMAddressResponse(bytes),
              let frame = try? BMWKWPCodec.parseFrame(bytes) else {
            return false
        }

        return frame.payload.starts(with: [0x5A, option])
    }
}


 // MARK: - ECU identification payload

/// Stores bytes returned by KWP ReadECUIdentification options without
/// guessing BMW-specific field meanings that have not yet been verified.
struct BMWECUIdentificationRecord: Identifiable {
    let option: UInt8
    let data: [UInt8]

    var id: String { String(format: "%02X", option) }

    var title: String {
        switch option {
        case 0x80: return "Таблица идентификации ECU"
        case 0x87: return "Аппаратный номер ECU · 1A 87"
        case 0x89: return "Серийный номер ECU поставщика · 1A 89"
        case 0x91: return "Аппаратный номер производителя · 1A 91"
        default: return "Идентификатор 1A \(id)"
        }
    }

    var byteCount: Int { data.count }

    /// The parser preserves raw 1A records, but only known payload layouts
    /// count as recognized evidence for a complete diagnostic snapshot.
    var hasRecognizedPayloadStructure: Bool {
        switch option {
        case 0x80:
            return leadingBMWPartNumberCandidate != nil
        case 0x87:
            guard data.count >= 6, data.count.isMultiple(of: 6) else { return false }
            return stride(from: 0, to: data.count, by: 6).allSatisfy { offset in
                let group = Array(data[offset..<(offset + 6)])
                return group[0] == 0x00 &&
                    group[1] == 0x00 &&
                    group.dropFirst(2).allSatisfy { byte in
                        (byte >> 4) <= 9 && (byte & 0x0F) <= 9
                    }
            }
        case 0x89:
            return !data.isEmpty && data.allSatisfy { (0x20...0x7E).contains($0) }
        case 0x91:
            return decodedBMWManufacturerPartNumber != nil
        default:
            return false
        }
    }

    var hex: String {
        BMWKWPCodec.hex(data)
    }

    /// Non-printable bytes are shown as dots; original bytes remain in data.
    var printableASCII: String {
        String(data.map { byte in
            (0x20...0x7E).contains(byte) ? Character(UnicodeScalar(byte)) : "."
        })
    }

    var identificationText: String {
        printableASCII.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Decodes the BMW manufacturer hardware number returned by option 1A 91.
    /// The observed BMW response contains the same six-byte BCD group three times.
    /// Requiring all groups to match prevents arbitrary binary data from becoming a part number.
    var decodedBMWManufacturerPartNumber: String? {
        guard option == 0x91,
              data.count == 18 else {
            return nil
        }

        let group = Array(data.prefix(6))
        guard group[0] == 0x00,
              group[1] == 0x00,
              group.dropFirst(2).allSatisfy({ byte in
                  (byte >> 4) <= 9 && (byte & 0x0F) <= 9
              }) else {
            return nil
        }

        let groups = stride(from: 0, to: data.count, by: 6).map {
            Array(data[$0..<($0 + 6)])
        }
        guard groups.allSatisfy({ $0 == group }) else {
            return nil
        }

        let digits = group.dropFirst(2)
            .map { String(format: "%02X", $0) }
            .joined()
        let normalized = String(digits.drop(while: { $0 == "0" }))
        return normalized.isEmpty ? nil : normalized
    }

    /// Option 1A 80 in the captured vehicle response starts with a six-byte
    /// BMW part-number field. This is a corroborating candidate only: unlike
    /// option 1A 91, it is not repeated three times and cannot confirm identity alone.
    var leadingBMWPartNumberCandidate: String? {
        guard option == 0x80,
              data.count >= 6 else {
            return nil
        }

        let field = Array(data.prefix(6))
        guard field[0] == 0x00,
              field[1] == 0x00,
              field.dropFirst(2).allSatisfy({ byte in
                  (byte >> 4) <= 9 && (byte & 0x0F) <= 9
              }) else {
            return nil
        }

        let digits = field.dropFirst(2)
            .map { String(format: "%02X", $0) }
            .joined()
        let normalized = String(digits.drop(while: { $0 == "0" }))
        return normalized.isEmpty ? nil : normalized
    }

    var corroboratesKnownBMWFRMPartNumber: Bool {
        leadingBMWPartNumberCandidate == "9128184"
    }

    /// BMW part number 9128184 is catalogued as an E-series footwell / FRM module.
    var confirmsKnownBMWFRMPartNumber: Bool {
        decodedBMWManufacturerPartNumber == "9128184"
    }

    /// Require a leading FRM family token and a numeric BMW part-number field.
    /// A stray "FRM" byte sequence elsewhere in binary data is not enough.
    var containsExplicitFRMMarker: Bool {
        guard option == 0x80 else { return false }

        let fields = identificationText.uppercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)

        guard fields.count >= 2 else { return false }

        let family = fields[0]
        let looksLikeFRM =
            family == "FRM" ||
            family.hasPrefix("FRM1") ||
            family.hasPrefix("FRM2") ||
            family.hasPrefix("FRM3") ||
            family.hasPrefix("FRMPL")

        let partNumber = fields[1]
        let hasNumericPartNumber =
            partNumber.count >= 6 &&
            partNumber.allSatisfy { $0.isNumber }

        return looksLikeFRM && hasNumericPartNumber
    }

    static func parse(
        payload: [UInt8],
        option: UInt8
    ) -> BMWECUIdentificationRecord? {
        guard payload.count >= 2,
              payload[0] == 0x5A,
              payload[1] == option else {
            return nil
        }

        return BMWECUIdentificationRecord(
            option: option,
            data: Array(payload.dropFirst(2))
        )
    }
}

// MARK: - Explicit unavailable transport for offline UI/tests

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
        let frame = (try? BMWFRM1Diagnostic.makeIdentificationFrame()) ?? []
        let hex = BMWKWPCodec.hex(frame)

        return """
        BMW KWP2000 OFFLINE TEST
        Expected FRM-profile request: \(hex)
        Target address: 0x72 (requires vehicle confirmation)
        Tester address: 0xF1
        Service: 1A 80
        Vehicle communication: NOT TESTED
        FRM identity: NOT CONFIRMED
        """
    }
}


// MARK: - Replayable FRM identification session

struct BMWFRMIdentificationExchange {
    let option: UInt8
    let frame: BMWKWPFrame
    let record: BMWECUIdentificationRecord?
    let isNegativeResponse: Bool
}

struct BMWFRMIdentificationSessionResult {
    let primaryFrame: BMWKWPFrame
    let primaryRecord: BMWECUIdentificationRecord?
    let primaryIsNegativeResponse: Bool
    let additionalExchanges: [BMWFRMIdentificationExchange]
    let additionalFailures: [(option: UInt8, message: String)]

    var responseFrames: [BMWKWPFrame] {
        [primaryFrame] + additionalExchanges.map(\.frame)
    }

    var identificationRecords: [BMWECUIdentificationRecord] {
        [primaryRecord].compactMap { $0 } +
            additionalExchanges.compactMap(\.record)
    }
}

/// The exact production request sequence is shared by the BLE manager and offline
/// replay tests. Only read-only 1A identification options are sent.
struct BMWFRMIdentificationSession {

    func run(using transport: BMWKLineTransport) async throws -> BMWFRMIdentificationSessionResult {
        try Task.checkCancellation()

        let primaryOption: UInt8 = 0x80
        let primaryRequest = try BMWFRM1Diagnostic.makeIdentificationFrame(option: primaryOption)
        let primaryBytes = try await transport.exchange(
            frame: primaryRequest,
            timeoutNanoseconds: BMWFRM1Diagnostic.primaryIdentificationTimeoutNanoseconds
        )
        let primaryFrame = try validatedResponse(primaryBytes, option: primaryOption)

        let primaryRecord = BMWECUIdentificationRecord.parse(
            payload: primaryFrame.payload,
            option: primaryOption
        )
        let primaryNegative = isNegativeIdentificationResponse(primaryFrame.payload)

        // A negative or structurally unknown primary response must not trigger follow-up reads.
        guard primaryRecord?.hasRecognizedPayloadStructure == true else {
            return BMWFRMIdentificationSessionResult(
                primaryFrame: primaryFrame,
                primaryRecord: primaryRecord,
                primaryIsNegativeResponse: primaryNegative,
                additionalExchanges: [],
                additionalFailures: []
            )
        }

        var exchanges: [BMWFRMIdentificationExchange] = []
        var failures: [(option: UInt8, message: String)] = []

        for option in BMWFRM1Diagnostic.additionalIdentificationOptions {
            try Task.checkCancellation()

            do {
                let request = try BMWFRM1Diagnostic.makeIdentificationFrame(option: option)
                let bytes = try await transport.exchange(
                    frame: request,
                    timeoutNanoseconds: BMWFRM1Diagnostic.additionalIdentificationTimeoutNanoseconds
                )
                let frame = try validatedResponse(bytes, option: option)
                let record = BMWECUIdentificationRecord.parse(
                    payload: frame.payload,
                    option: option
                )

                exchanges.append(
                    BMWFRMIdentificationExchange(
                        option: option,
                        frame: frame,
                        record: record,
                        isNegativeResponse: isNegativeIdentificationResponse(frame.payload)
                    )
                )
            } catch {
                if Task.isCancelled || isCancellation(error) {
                    throw BMWKLineTransportError.cancelled
                }
                failures.append((option: option, message: error.localizedDescription))
            }
        }

        try Task.checkCancellation()

        return BMWFRMIdentificationSessionResult(
            primaryFrame: primaryFrame,
            primaryRecord: primaryRecord,
            primaryIsNegativeResponse: primaryNegative,
            additionalExchanges: exchanges,
            additionalFailures: failures
        )
    }

    private func validatedResponse(_ bytes: [UInt8], option: UInt8) throws -> BMWKWPFrame {
        let frame = try BMWKWPCodec.parseFrame(bytes)
        guard frame.target == BMWFRM1Diagnostic.testerAddress,
              frame.source == BMWFRM1Diagnostic.targetAddress else {
            throw BMWKLineTransportError.noResponse
        }

        let isExpectedPositive = frame.payload.starts(with: [0x5A, option])
        let isExpectedNegative = isNegativeIdentificationResponse(frame.payload)
        guard isExpectedPositive || isExpectedNegative else {
            throw BMWKLineTransportError.noResponse
        }
        return frame
    }

    private func isNegativeIdentificationResponse(_ payload: [UInt8]) -> Bool {
        payload.starts(with: [0x7F, 0x1A]) && payload.count >= 3
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let transportError = error as? BMWKLineTransportError,
           case .cancelled = transportError {
            return true
        }
        return false
    }
}
