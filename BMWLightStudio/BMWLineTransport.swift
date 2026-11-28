
import Foundation

// MARK: - Transport protocol

/// Общий интерфейс обмена кадрами.
/// Реальный K-Line адаптер можно будет подключить позже.
protocol BMWKLineTransport {
    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8]
}

// MARK: - Transport errors

enum BMWKLineTransportError: LocalizedError {
    case emptyRequest
    case invalidRequest(String)
    case timeout
    case unsupportedCommand
    case emulatorError(String)

    var errorDescription: String? {
        switch self {
        case .emptyRequest:
            return "Пустой запрос"
        case .invalidRequest(let message):
            return "Некорректный запрос: \(message)"
        case .timeout:
            return "Превышено время ожидания ответа"
        case .unsupportedCommand:
            return "Команда не поддерживается эмулятором"
        case .emulatorError(let message):
            return "Ошибка эмулятора: \(message)"
        }
    }
}

// MARK: - Virtual FRM1

/// Синтетическая модель FRM1.
/// Не подключается к автомобилю и не управляет светом.
struct BMWFRM1Emulator {

    let ecuAddress: UInt8
    let testerAddress: UInt8

    init(
        ecuAddress: UInt8 = 0x72,
        testerAddress: UInt8 = 0xF1
    ) {
        self.ecuAddress = ecuAddress
        self.testerAddress = testerAddress
    }

    func process(_ request: [UInt8]) throws -> [UInt8] {

        guard !request.isEmpty else {
            throw BMWKLineTransportError.emptyRequest
        }

        let parsed: BMWKWPFrame

        do {
            parsed = try BMWKWPCodec.parseFrame(request)
        } catch {
            throw BMWKLineTransportError.invalidRequest(
                error.localizedDescription
            )
        }

        guard parsed.target == ecuAddress else {
            throw BMWKLineTransportError.invalidRequest(
                "Запрос адресован другому блоку"
            )
        }

        guard parsed.source == testerAddress else {
            throw BMWKLineTransportError.invalidRequest(
                "Неизвестный адрес диагностического тестера"
            )
        }

        guard let service = parsed.payload.first else {
            throw BMWKLineTransportError.emptyRequest
        }

        let responsePayload: [UInt8]

        switch service {

        // Синтетический ответ на Read ECU Identification.
        case 0x1A:
            responsePayload = [
                0x5A,
                0x80,
                0x46, 0x52, 0x4D, 0x31
            ]

        // Синтетический ответ на Tester Present.
        case 0x3E:
            responsePayload = [
                0x7E,
                0x00
            ]

        default:
            throw BMWKLineTransportError.unsupportedCommand
        }

        return try BMWKWPCodec.makeRequest(
            payload: responsePayload,
            target: testerAddress,
            tester: ecuAddress
        )
    }
}

// MARK: - Mock transport

/// Локальный транспорт для проверки обмена.
/// Вместо Bluetooth и физической K-Line использует эмулятор.
final class BMWKLineMockTransport: BMWKLineTransport {

    private let emulator: BMWFRM1Emulator
    private let responseDelayNanoseconds: UInt64

    init(
        emulator: BMWFRM1Emulator = BMWFRM1Emulator(),
        responseDelayNanoseconds: UInt64 = 50_000_000
    ) {
        self.emulator = emulator
        self.responseDelayNanoseconds = responseDelayNanoseconds
    }

    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64 = 1_000_000_000
    ) async throws -> [UInt8] {

        guard !frame.isEmpty else {
            throw BMWKLineTransportError.emptyRequest
        }

        guard responseDelayNanoseconds <= timeoutNanoseconds else {
            try await Task.sleep(nanoseconds: timeoutNanoseconds)
            throw BMWKLineTransportError.timeout
        }

        try await Task.sleep(
            nanoseconds: responseDelayNanoseconds
        )

        try Task.checkCancellation()

        return try emulator.process(frame)
    }
}

// MARK: - Offline self-test

enum BMWKLineOfflineTest {

    static func run() async -> String {

        let transport = BMWKLineMockTransport()

        do {
            let request = try BMWKWPCodec.makeRequest(
                payload: [0x1A, 0x80],
                target: 0x72,
                tester: 0xF1
            )

            let response = try await transport.exchange(
                frame: request,
                timeoutNanoseconds: 1_000_000_000
            )

            let parsed = try BMWKWPCodec.parseFrame(response)

            guard parsed.target == 0xF1,
                  parsed.source == 0x72,
                  parsed.payload.first == 0x5A else {
                return "FAILED: неожиданный ответ эмулятора"
            }

            return """
            PASSED: offline transport
            Request: \(BMWKWPCodec.hex(request))
            Response: \(BMWKWPCodec.hex(response))
            ECU: virtual FRM1
            Real vehicle: not connected
            """

        } catch {
            return "FAILED: \(error.localizedDescription)"
        }
    }
}
