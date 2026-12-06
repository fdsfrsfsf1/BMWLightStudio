import Foundation

enum BMWDiagnosticResponseType: String {
    case empty = "Пустой ответ"
    case adapter = "Ответ адаптера"
    case obd = "Ответ OBD-II"
    case kwpFrame = "Кадр KWP"
    case checksumError = "Ошибка контрольной суммы"
    case negative = "Отрицательный диагностический ответ"
    case possibleFrame = "Возможный диагностический кадр"
    case unknown = "Неизвестный формат"
}

struct BMWDiagnosticAnalysis {
    let type: BMWDiagnosticResponseType
    let normalizedValue: String
    let explanation: String
    let formattedText: String
}

enum BMWDiagnosticResponseAnalyzer {

    static func analyze(_ raw: String) -> BMWDiagnosticAnalysis {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let upper = trimmed.uppercased()

        guard !trimmed.isEmpty else {
            return result(.empty, "", "Строка не содержит данных.")
        }

        if upper.contains("ELM327") || upper.contains("VLINKER") {
            return result(
                .adapter,
                trimmed,
                "Адаптер вернул служебную информацию. Это не ответ блока автомобиля."
            )
        }

        if upper == "OK" {
            return result(.adapter, "OK", "Адаптер подтвердил выполнение AT-команды.")
        }

        let compact = upper
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\\t", with: "")
            .replacingOccurrences(of: "\\r", with: "")
            .replacingOccurrences(of: "\\n", with: "")
            .replacingOccurrences(of: ">", with: "")

        guard !compact.isEmpty,
              compact.count % 2 == 0,
              compact.allSatisfy({ $0.isHexDigit }),
              let bytes = makeBytes(compact) else {
            return result(.unknown, trimmed, "Не удалось распознать строку как HEX-ответ.")
        }

        // Raw OBD-II responses may arrive without a KWP transport header.
        if bytes.count >= 2, bytes[0] == 0x41 {
            return analyzeRawOBD(bytes, compact: compact)
        }

        // A raw negative response is retained for adapters that strip the KWP header.
        if bytes.count >= 3, bytes[0] == 0x7F {
            return result(
                .negative,
                compact,
                "Отрицательный диагностический ответ. Отклонённый сервис: \\(hex(bytes[1])); код причины (NRC): \\(hex(bytes[2]))."
            )
        }

        do {
            let frame = try BMWKWPCodec.parseFrame(bytes)
            return analyzeKWPFrame(frame, compact: compact)
        } catch BMWKWPCodecError.invalidChecksum {
            return result(
                .checksumError,
                compact,
                "Кадр имеет структуру KWP, но контрольная сумма не совпадает. Запрос не считается подтверждённым."
            )
        } catch BMWKWPCodecError.invalidLength {
            return result(
                .possibleFrame,
                compact,
                "Последовательность похожа на KWP, но длина кадра некорректна или неполна."
            )
        } catch BMWKWPCodecError.frameTooShort {
            return result(
                .unknown,
                compact,
                "Недостаточно байтов для полного KWP-кадра."
            )
        } catch {
            return result(
                .possibleFrame,
                compact,
                "HEX-ответ получен, но общий KWP-парсер не подтвердил его структуру."
            )
        }
    }

    private static func analyzeKWPFrame(
        _ frame: BMWKWPFrame,
        compact: String
    ) -> BMWDiagnosticAnalysis {
        let header = "Адрес назначения: \\(hex(frame.target)); адрес источника: \\(hex(frame.source)); длина данных: \\(frame.payload.count) байт."
        let addressEvidence = frame.target == 0xF1 && frame.source == 0x72
            ? "Адреса соответствуют проверенному диагностическому обмену с ECU 0x72."
            : "Кадр корректен, но адреса не соответствуют эталонной паре ECU 0x72 / tester 0xF1."
        let payloadHex = frame.payload.map { hex($0) }.joined(separator: " ")

        if frame.payload.count >= 3, frame.payload[0] == 0x7F {
            return result(
                .negative,
                compact,
                """
                \\(header)
                Контрольная сумма и длина KWP-кадра проверены.
                Отрицательный ответ ECU.
                Отклонённый сервис: \\(hex(frame.payload[1])).
                Код причины (NRC): \\(hex(frame.payload[2])).
                \\(addressEvidence)
                """
            )
        }

        if frame.payload.count >= 2,
           frame.payload[0] == 0x5A,
           let identification = BMWECUIdentificationPayload.parse(
                payload: frame.payload,
                option: frame.payload[1]
           ) {
            let optionText = hex(identification.option)
            let partNumberText =
                identification.decodedBMWManufacturerPartNumber.map {
                    "Номер аппаратной части производителя: \\($0) (совпадает с BMW OEM 61359128184)."
                }
                ?? identification.leadingBMWPartNumberCandidate.map {
                    "Кандидат номера BMW из 1A 80: \\($0). Это не самостоятельное подтверждение FRM."
                }
                ?? "Номер детали производителя по этому формату не распознан."

            let identityText = identification.confirmsKnownBMWFRMPartNumber
                ? "Три повторяющиеся BCD-группы 1A 91 подтверждают номер 9128184. Точная версия ПО и кодировка блока этим не устанавливаются."
                : "Семейство ECU нельзя подтвердить только по адресу и положительному ответу; неизвестные байты не интерпретируются."

            return result(
                .kwpFrame,
                compact,
                """
                \\(header)
                Контрольная сумма KWP проверена успешно.
                Положительный ответ на чтение идентификатора 1A \\(optionText).
                Поле: \\(identification.title).
                Длина идентификационных данных: \\(identification.byteCount) байт.
                Данные HEX: \\(identification.hex).
                ASCII-представление: \\(identification.printableASCII).
                \\(partNumberText)
                \\(identityText)
                \\(addressEvidence)
                """
            )
        }

        if frame.payload.count >= 6,
           frame.payload[0] == 0x41,
           frame.payload[1] == 0x00 {
            let supportedPIDs = decodeSupportedPIDs(Array(frame.payload[2..<6]))
            let pidDescription = supportedPIDs.isEmpty
                ? "В маске не указаны поддерживаемые PID."
                : "Поддерживаемые PID: " + supportedPIDs.joined(separator: ", ")
            return result(
                .obd,
                compact,
                """
                \\(header)
                Контрольная сумма KWP проверена успешно.
                Тип ответа: OBD-II Mode 01, PID 00.
                Данные: \\(payloadHex).
                \\(pidDescription)
                """
            )
        }

        return result(
            .kwpFrame,
            compact,
            """
            \\(header)
            Контрольная сумма KWP проверена успешно.
            Данные кадра: \\(payloadHex).
            Идентификация конкретного блока не выполнена.
            \\(addressEvidence)
            """
        )
    }

    private static func analyzeRawOBD(
        _ bytes: [UInt8],
        compact: String
    ) -> BMWDiagnosticAnalysis {
        guard bytes.count >= 6, bytes[1] == 0x00 else {
            return result(
                .obd,
                compact,
                "Обнаружен ответ стандартного OBD-II. Для полного декодирования нужны остальные байты ответа."
            )
        }
        let supportedPIDs = decodeSupportedPIDs(Array(bytes[2..<6]))
        let details = supportedPIDs.isEmpty
            ? "В маске не указаны поддерживаемые PID."
            : "Поддерживаемые PID: " + supportedPIDs.joined(separator: ", ")
        return result(
            .obd,
            compact,
            "Ответ OBD-II Mode 01, PID 00. \\(details)"
        )
    }

    private static func makeBytes(_ hexString: String) -> [UInt8]? {
        var bytes: [UInt8] = []
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let nextIndex = hexString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexString[index..<nextIndex], radix: 16) else {
                return nil
            }
            bytes.append(byte)
            index = nextIndex
        }
        return bytes
    }

    private static func decodeSupportedPIDs(_ bitmap: [UInt8]) -> [String] {
        var result: [String] = []
        for (byteIndex, byte) in bitmap.enumerated() {
            for bitIndex in 0..<8 where byte & UInt8(1 << (7 - bitIndex)) != 0 {
                let pid = byteIndex * 8 + bitIndex + 1
                result.append(String(format: "%02X", pid))
            }
        }
        return result
    }

    private static func hex(_ value: UInt8) -> String {
        String(format: "%02X", value)
    }

    private static func result(
        _ type: BMWDiagnosticResponseType,
        _ value: String,
        _ explanation: String
    ) -> BMWDiagnosticAnalysis {
        BMWDiagnosticAnalysis(
            type: type,
            normalizedValue: value,
            explanation: explanation,
            formattedText: "\\(type.rawValue)\\n\\(explanation)"
        )
    }
}