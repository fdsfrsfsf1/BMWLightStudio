import Foundation

// MARK: - Response classification

enum BMWDiagnosticResponseType: String {
    case empty = "ПУСТО"
    case adapterMessage = "СООБЩЕНИЕ АДАПТЕРА"
    case obd = "OBD-II"
    case kwpFrame = "KWP-КАДР"
    case identification = "ИДЕНТИФИКАЦИЯ ECU"
    case negative = "ОТРИЦАТЕЛЬНЫЙ ОТВЕТ"
    case checksumError = "ОШИБКА CHECKSUM"
    case unknown = "НЕ РАСПОЗНАНО"
}

// MARK: - Analysis result

struct BMWDiagnosticAnalysis {
    let type: BMWDiagnosticResponseType
    let originalValue: String
    let normalizedValue: String
    let explanation: String

    // A valid KWP frame alone does not establish that the sender is the FRM.
    // FRM confirmation is performed by the address- and identity-aware probe.
    var isConfirmedFRMResponse: Bool { false }
}

// MARK: - Analyzer

enum BMWDiagnosticResponseAnalyzer {

    static func analyze(_ input: String) -> BMWDiagnosticAnalysis {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let uppercased = trimmed.uppercased()

        guard !trimmed.isEmpty else {
            return result(.empty, input, "", "Ответ отсутствует.")
        }

        let adapterMarkers = [
            "ELM327", "VLINKER", "SEARCHING", "BUS INIT",
            "STOPPED", "UNABLE TO CONNECT", "NO DATA",
            "CAN ERROR", "BUS ERROR", "?"
        ]

        if adapterMarkers.contains(where: { uppercased.contains($0) }) ||
            uppercased == "OK" {
            return result(
                .adapterMessage,
                input,
                uppercased,
                "Служебное сообщение адаптера. Оно не является подтверждённым ответом ECU."
            )
        }

        guard let bytes = parseHexBytes(uppercased) else {
            return result(
                .unknown,
                input,
                uppercased,
                "Не удалось выделить корректную последовательность HEX-байтов."
            )
        }

        do {
            let frame = try BMWKWPCodec.parseFrame(bytes)
            let payload = frame.payload

            if payload.count >= 2, payload[0] == 0x7F {
                return result(
                    .negative,
                    input,
                    BMWKWPCodec.hex(frame.raw),
                    "Получен отрицательный KWP-ответ. Сервис: \(String(format: "%02X", payload[1])). NRC: \(payload.count > 2 ? String(format: "%02X", payload[2]) : "не указан")."
                )
            }

            if payload.first == 0x41 {
                return result(
                    .obd,
                    input,
                    BMWKWPCodec.hex(frame.raw),
                    "Получен положительный ответ стандартного OBD Mode 01. Это подтверждает диагностический обмен, но не идентифицирует FRM."
                )
            }

            let identificationOptions: [UInt8] = [0x80, 0x87, 0x89, 0x91]
            if let identification = identificationOptions.compactMap({
                BMWECUIdentificationPayload.parse(payload: payload, option: $0)
            }).first {
                let decodedValue: String
                switch identification.option {
                case 0x80:
                    decodedValue = identification.leadingBMWPartNumberCandidate ?? identification.hex
                case 0x87:
                    decodedValue = identification.decodedECUHardwareNumber ?? identification.hex
                case 0x89:
                    decodedValue = identification.decodedSupplierSerial ?? identification.hex
                case 0x91:
                    decodedValue = identification.decodedBMWManufacturerPartNumber ?? identification.hex
                default:
                    decodedValue = identification.hex
                }
                return result(
                    .identification,
                    input,
                    BMWKWPCodec.hex(frame.raw),
                    "\(identification.title): \(decodedValue). Ответ прошёл проверку KWP, но принадлежность FRM определяется отдельно по адресу ECU."
                )
            }

            return result(
                .kwpFrame,
                input,
                BMWKWPCodec.hex(frame.raw),
                "KWP-кадр прошёл проверку длины и контрольной суммы. Источник: \(String(format: "%02X", frame.source)), назначение: \(String(format: "%02X", frame.target)). Сам по себе кадр не подтверждает, что ответил FRM."
            )
        } catch BMWKWPCodecError.invalidChecksum {
            return result(
                .checksumError,
                input,
                BMWKWPCodec.hex(bytes),
                "Длина кадра распознана, но контрольная сумма не совпадает."
            )
        } catch {
            return result(
                .unknown,
                input,
                BMWKWPCodec.hex(bytes),
                "Данные не прошли проверку структуры KWP2000: \(error)."
            )
        }
    }

    private static func result(
        _ type: BMWDiagnosticResponseType,
        _ original: String,
        _ normalized: String,
        _ explanation: String
    ) -> BMWDiagnosticAnalysis {
        BMWDiagnosticAnalysis(
            type: type,
            originalValue: original,
            normalizedValue: normalized,
            explanation: explanation
        )
    }

    private static func parseHexBytes(_ input: String) -> [UInt8]? {
        let compact = input
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\\t", with: "")
            .replacingOccurrences(of: "\\r", with: "")
            .replacingOccurrences(of: "\\n", with: "")
            .replacingOccurrences(of: ">", with: "")

        guard compact.count >= 2,
              compact.count.isMultiple(of: 2),
              compact.allSatisfy(\.isHexDigit) else {
            return nil
        }

        var bytes: [UInt8] = []
        var index = compact.startIndex

        while index < compact.endIndex {
            let next = compact.index(index, offsetBy: 2)
            guard let byte = UInt8(compact[index..<next], radix: 16) else {
                return nil
            }
            bytes.append(byte)
            index = next
        }

        return bytes
    }
}
