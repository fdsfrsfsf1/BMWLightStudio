
import Foundation

// MARK: - K-Line transport interface

/// Интерфейс для будущего подтверждённого BMW K-Line транспорта.
/// Сам по себе этот протокол не подключается к BLE и не управляет автомобилем.
protocol BMWKLineTransport {
    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8]
}

// MARK: - Transport errors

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
            return "Реальный BMW K-Line транспорт пока не настроен"
        case .timeout:
            return "Превышено время ожидания ответа"
        case .cancelled:
            return "Обмен отменён"
        }
    }
}

// MARK: - Safe unavailable transport

/// Не имитирует FRM1 и не возвращает выдуманные ответы.
/// Используется до реализации подтверждённого физического транспорта.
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

// MARK: - Offline codec test

enum BMWKLineOfflineTest {

    /// Проверяет только формирование и разбор локального кадра.
    /// Никакие данные не отправляются в автомобиль.
    static func run() -> String {

        do {
            let samplePayload: [UInt8] = [0x1A, 0x80]

            let frame = try BMWKWPCodec.makeRequest(
                payload: samplePayload,
                target: 0x72,
                tester: BMWKWPCodec.testerAddress
            )

            let parsed = try BMWKWPCodec.parseFrame(frame)

            guard parsed.payload == samplePayload else {
                return "FAILED: локальная проверка кадра"
            }

            return """
            PASSED: локальная проверка формата
            Frame: \(BMWKWPCodec.hex(frame))
            Payload: \(BMWKWPCodec.hex(parsed.payload))
            Vehicle communication: NOT TESTED
            FRM1 response: NOT CONFIRMED
            """

        } catch {
            return "FAILED: \(error.localizedDescription)"
        }
    }
}
