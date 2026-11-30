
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
            return result(
                .empty,
                "",
                "Строка не содержит данных."
            )
        }

        if upper.contains("ELM327") {
            return result(
                .adapter,
                trimmed,
                "Адаптер вернул информацию о своей версии. Это не ответ блока автомобиля."
            )
        }

        if upper == "OK" {
            return result(
                .adapter,
                "OK",
                "Адаптер подтвердил выполнение AT-команды."
            )
        }

        let compact = upper
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\t", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: ">", with: "")

        guard compact.count % 2 == 0,
              !compact.isEmpty,
              compact.allSatisfy({ $0.isHexDigit }),
              let bytes = makeBytes(compact) else {
            return result(
                .unknown,
                trimmed,
                "Не удалось распознать строку как HEX-ответ."
            )
        }

        if bytes.count >= 3,
           bytes[0] == 0x7F {
            let service = hex(bytes[1])
            let error = hex(bytes[2])

            return result(
                .negative,
                compact,
                "Отрицательный диагностический ответ. Сервис: \(service), код ответа: \(error). Это ещё не идентификация блока."
            )
        }

        guard bytes.count >= 5 else {
            return result(
                .unknown,
                compact,
                "Недостаточно байтов для анализа диагностического кадра."
            )
        }

        let formatByte = bytes[0]

        guard formatByte & 0xC0 == 0x80 else {
            if bytes.count >= 2,
               bytes[0] == 0x41 {
                return result(
                    .obd,
                    compact,
                    "Обнаружен ответ стандартного OBD-II. Для полного декодирования нужен заголовок и остальные байты ответа."
                )
            }

            return result(
                .possibleFrame,
                compact,
                "Получена HEX-последовательность. Формат KWP с указанной структурой не подтверждён."
            )
        }

        let declaredLength = Int(formatByte & 0x3F)
        let expectedLength = declaredLength + 4

        guard bytes.count == expectedLength else {
            return result(
                .possibleFrame,
                compact,
                "Похоже на кадр KWP с заголовком, но фактическая длина \(bytes.count) байт не совпадает с ожидаемой \(expectedLength) байт."
            )
        }

        let targetAddress = bytes[1]
        let sourceAddress = bytes[2]

        let payloadStart = 3
        let payloadEnd = payloadStart + declaredLength

        let payload = Array(bytes[payloadStart..<payloadEnd])
        let receivedChecksum = bytes.last ?? 0

        let calculatedChecksum = bytes.dropLast().reduce(0) {
            ($0 + Int($1)) & 0xFF
        }

        let checksumValid = calculatedChecksum == Int(receivedChecksum)

        let headerDescription =
            "Адрес назначения: \(hex(targetAddress)); " +
            "адрес источника: \(hex(sourceAddress)); " +
            "длина данных: \(declaredLength) байт."

        let checksumDescription =
    "Контрольная сумма: получена \(hex(receivedChecksum)), " +
    "рассчитана \(String(format: "%02X", calculatedChecksum))."

        guard checksumValid else {
            return result(
                .checksumError,
                compact,
                "Структура похожа на KWP, но контрольная сумма не совпадает. \(headerDescription) \(checksumDescription)"
            )
        }

        let payloadHex = payload.map { hex($0) }.joined(separator: " ")

        // A KWP negative response is wrapped in a valid transport frame.
        // Inspect the payload, not only the first byte of the complete frame.
        if payload.count >= 3, payload[0] == 0x7F {
            let service = hex(payload[1])
            let nrc = hex(payload[2])
            return result(
                .negative,
                compact,
                """
                \(headerDescription)
                \(checksumDescription)
                Отрицательный ответ ECU по KWP.
                Отклонённый сервис: \(service).
                Код причины (NRC): \(nrc).
                Адрес источника ответил, но запрошенная операция не подтверждена.
                """
            )
        }

        if payload.count >= 2,
           payload[0] == 0x5A,
           let identification = BMWECUIdentificationRecord.parse(
                payload: payload,
                option: payload[1]
           ) {
            let optionText = String(format: "%02X", identification.option)
            let manufacturerPartNumber = identification.decodedBMWManufacturerPartNumber
                .map { "Номер аппаратной части производителя: \($0) (BMW OEM 61359128184)." }
                ?? identification.leadingBMWPartNumberCandidate.map {
                    "Начальное поле 1A 80 содержит возможный номер BMW: \($0); это дополнительное совпадение, не самостоятельное подтверждение."
                }
                ?? "Номер детали производителя не распознан."
            let identificationNote = identification.confirmsKnownBMWFRMPartNumber
                ? "Номер 9128184 подтверждён повторяющимися группами 1A 91; точная модификация по одному номеру не определяется."
                : identification.corroboratesKnownBMWFRMPartNumber
                    ? "Начальное поле 1A 80 также содержит 9128184. Ожидается независимая проверка по 1A 91."
                    : "Номер производителя не подтверждён как FRM; тип ECU не определяется только по адресу."
            return result(
                .kwpFrame,
                compact,
                """
                \(headerDescription)
                \(checksumDescription)
                Положительный ответ KWP на чтение идентификатора 1A \(optionText).
                Поле: \(identification.title).
                Длина идентификационных данных: \(identification.byteCount) байт.
                Данные HEX: \(identification.hex).
                ASCII-представление: \(identification.printableASCII).
                \(manufacturerPartNumber)
                \(identificationNote)
                """
            )
        }

        if payload.count >= 6,
           payload[0] == 0x41,
           payload[1] == 0x00 {

            let bitmap = Array(payload[2..<6])
            let supportedPIDs = decodeSupportedPIDs(bitmap)

            let pidDescription: String

            if supportedPIDs.isEmpty {
                pidDescription = "В маске не указаны поддерживаемые PID."
            } else {
                pidDescription = "Поддерживаемые PID: " +
                    supportedPIDs.joined(separator: ", ")
            }

            return result(
                .obd,
                compact,
                """
                \(headerDescription)
                \(checksumDescription)
                Тип ответа: OBD-II Mode 01, PID 00.
                Данные: \(payloadHex).
                \(pidDescription)
                Важно: адрес источника не позволяет определить название ECU без дополнительной проверки.
                """
            )
        }

        return result(
            .kwpFrame,
            compact,
            """
            \(headerDescription)
            \(checksumDescription)
            Данные кадра: \(payloadHex).
            Контрольная сумма проверена успешно. Идентификация конкретного блока не выполнена.
            """
        )
    }

    private static func makeBytes(_ hexString: String) -> [UInt8]? {
        var bytes: [UInt8] = []
        var index = hexString.startIndex

        while index < hexString.endIndex {
            let nextIndex = hexString.index(index, offsetBy: 2)

            let pair = String(hexString[index..<nextIndex])

            guard let byte = UInt8(pair, radix: 16) else {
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
            for bitIndex in 0..<8 {
                let mask = UInt8(1 << (7 - bitIndex))

                if byte & mask != 0 {
                    let pid = byteIndex * 8 + bitIndex + 1
                    result.append(String(format: "%02X", pid))
                }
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
            formattedText: "\(type.rawValue)\n\(explanation)"
        )
    }
}
