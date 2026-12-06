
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
