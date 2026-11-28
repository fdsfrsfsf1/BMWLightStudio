
import Foundation

// MARK: - Response classification

enum BMWDiagnosticResponseType {
    case empty
    case adapterMessage
    case obdResponse
    case possibleBMWFrame
    case unknown
}

// MARK: - Analysis result

struct BMWDiagnosticAnalysis {
    let type: BMWDiagnosticResponseType
    let originalResponse: String
    let normalizedResponse: String
    let explanation: String

    var isConfirmedFRMResponse: Bool {
        false
    }
}

// MARK: - Analyzer

enum BMWDiagnosticResponseAnalyzer {

    static func analyze(_ input: String) -> BMWDiagnosticAnalysis {

        let normalized = input
            .uppercased()
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else {
            return result(
                .empty,
                input,
                normalized,
                "Ответ отсутствует."
            )
        }

        // MARK: Adapter messages

        let adapterMessages = [
            "ELM327",
            "VLINKER",
            "OK",
            "SEARCHING...",
            "BUS INIT",
            "STOPPED",
            "UNABLE TO CONNECT",
            "NO DATA",
            "CAN ERROR",
            "BUS ERROR",
            "?"
        ]

        if adapterMessages.contains(where: {
            normalized.contains($0)
        }) {
            return result(
                .adapterMessage,
                input,
                normalized,
                "Это сообщение адаптера или диагностической программы, а не подтверждённый ответ FRM."
            )
        }

        // MARK: Standard OBD response

        let compact = normalized
            .replacingOccurrences(of: " ", with: "")

        if compact.hasPrefix("41"),
           compact.count >= 4,
           isHexString(compact) {

            return result(
                .obdResponse,
                input,
                normalized,
                "Обнаружен положительный ответ стандартного OBD Mode 01. Он подтверждает ответ диагностического канала, но не связь с FRM1."
            )
        }

        if compact.hasPrefix("7F"),
           compact.count >= 6,
           isHexString(compact) {

            return result(
                .obdResponse,
                input,
                normalized,
                "Обнаружен отрицательный диагностический ответ. Он сам по себе не подтверждает связь с FRM1."
            )
        }

        // MARK: Possible BMW diagnostic frame

        let bytes = parseHexBytes(normalized)

        if !bytes.isEmpty {
            do {
                let frame = try BMWKWPCodec.parseFrame(bytes)

                return result(
                    .possibleBMWFrame,
                    input,
                    normalized,
                    """
                    Кадр прошёл проверку существующим KWP-кодеком.
                    Адрес источника: \(String(format: "%02X", frame.source))
                    Адрес назначения: \(String(format: "%02X", frame.target))
                    Это только возможный диагностический кадр. Подлинность ответа FRM1 не подтверждена.
                    """
                )
            } catch {
                // Invalid KWP frame. Continue with unknown classification.
            }
        }

        return result(
            .unknown,
            input,
            normalized,
            "Формат ответа не распознан. Не использовать его как подтверждение связи с FRM1."
        )
    }

    // MARK: Helpers

    private static func result(
        _ type: BMWDiagnosticResponseType,
        _ original: String,
        _ normalized: String,
        _ explanation: String
    ) -> BMWDiagnosticAnalysis {

        BMWDiagnosticAnalysis(
            type: type,
            originalResponse: original,
            normalizedResponse: normalized,
            explanation: explanation
        )
    }

    private static func parseHexBytes(_ input: String) -> [UInt8] {

        let cleaned = input
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")

        guard cleaned.count >= 2,
              cleaned.count.isMultiple(of: 2),
              isHexString(cleaned) else {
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

    private static func isHexString(_ value: String) -> Bool {
        !value.isEmpty && value.allSatisfy {
            $0.isHexDigit
        }
    }
}
