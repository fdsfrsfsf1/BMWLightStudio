import Foundation

enum BMWEvidenceLevel: Equatable {
    case unavailable
    case detected
    case confirmed
}

struct BMWProtocolAssessment {

    let bluetooth: BMWEvidenceLevel
    let adapter: BMWEvidenceLevel
    let obd: BMWEvidenceLevel
    let frm: BMWEvidenceLevel

    let adapterDetails: String
    let obdDetails: String
    let frmDetails: String

    var summary: String {
        if frm == .confirmed {
            return "Идентификатор FRM подтверждён."
        }

        if frm == .detected {
            return "Адрес 0x72 ответил по KWP. Название блока ещё не подтверждено."
        }

        if obd == .confirmed {
            return "OBD-обмен обнаружен. Связь с FRM пока не подтверждена."
        }

        if adapter == .confirmed {
            return "Адаптер отвечает. Проверка автомобильных блоков продолжается."
        }

        if bluetooth == .confirmed {
            return "Bluetooth подключён. Ожидание ответа адаптера."
        }

        return "Нет подтверждённого соединения."
    }

    static func evaluate(
        log: [String],
        isBluetoothConnected: Bool,
        isAdapterReady: Bool,
        frmAddressResponded: Bool = false,
        frmIdentityConfirmed: Bool = false
    ) -> BMWProtocolAssessment {

        let text = log.joined(separator: "\n").uppercased()

        let bluetoothLevel: BMWEvidenceLevel =
            isBluetoothConnected ? .confirmed : .unavailable

        let adapterResponded =
            text.contains("ELM RX") ||
            text.contains("GT1 RX") ||
            text.contains("[ADAPTER]")

        let adapterLevel: BMWEvidenceLevel
        if isAdapterReady && adapterResponded {
            adapterLevel = .confirmed
        } else if isAdapterReady || adapterResponded {
            adapterLevel = .detected
        } else {
            adapterLevel = .unavailable
        }

        let obdResponded = log.contains { line in
            let upper = line.uppercased()

            let payload: Substring
            if let marker = upper.range(of: "[DIAGNOSTIC]") {
                payload = upper[marker.upperBound...]
            } else if let marker = upper.range(of: "OBD RESPONSE") {
                payload = upper[marker.upperBound...]
            } else {
                return false
            }

            let cleaned = payload.trimmingCharacters(
                in: CharacterSet.whitespacesAndNewlines
                    .union(CharacterSet(charactersIn: ":=-"))
            )
            let tokens = cleaned.split(whereSeparator: { $0.isWhitespace })

            let bytes: [String]
            if tokens.count == 1 {
                let compact = String(tokens[0])
                guard compact.count.isMultiple(of: 2),
                      compact.allSatisfy({ $0.isHexDigit }) else {
                    return false
                }
                bytes = stride(from: 0, to: compact.count, by: 2).map { offset in
                    let start = compact.index(compact.startIndex, offsetBy: offset)
                    let end = compact.index(start, offsetBy: 2)
                    return String(compact[start..<end])
                }
            } else {
                guard tokens.allSatisfy({
                    $0.count == 2 && $0.allSatisfy { $0.isHexDigit }
                }) else {
                    return false
                }
                bytes = tokens.map(String.init)
            }

            guard bytes.count >= 3,
                  bytes[0] == "41" else {
                return false
            }

            // Mode 01 PID 00 is a four-byte supported-PID bitmap.
            // Other Mode 01 responses must contain at least one data byte.
            let minimumByteCount = bytes[1] == "00" ? 6 : 3
            return bytes.count >= minimumByteCount
        }

        let obdLevel: BMWEvidenceLevel =
            obdResponded ? .confirmed : .unavailable

        let frmLevel: BMWEvidenceLevel
        if frmIdentityConfirmed {
            frmLevel = .confirmed
        } else if frmAddressResponded {
            frmLevel = .detected
        } else {
            frmLevel = .unavailable
        }

        let adapterDetails: String
        if adapterLevel == .confirmed {
            adapterDetails = "Адаптер принял AT-команды и вернул ответы."
        } else if adapterLevel == .detected {
            adapterDetails = "BLE-канал готов, но ответ адаптера ещё не подтверждён полностью."
        } else {
            adapterDetails = "Ответ адаптера пока не обнаружен."
        }

        let obdDetails: String
        if obdLevel == .confirmed {
            obdDetails = "Обнаружен ответ стандартного OBD-II."
        } else {
            obdDetails = "Стандартный OBD-II запрос в этой проверке не выполнялся или не подтверждён."
        }

        let frmDetails: String
        if frmIdentityConfirmed {
            frmDetails = "Данные ECU совпали с проверенным идентификатором FRM. Команды управления всё ещё требуют отдельной проверки."
        } else if frmAddressResponded {
            frmDetails = "Адрес 0x72 вернул корректный KWP-кадр с проверенной контрольной суммой. Это подтверждает ответ адреса, но не гарантирует положительный ответ на 1A 80 и не устанавливает тип ECU."
        } else {
            frmDetails = "Ответ от адреса FRM-кандидата не получен."
        }

        return BMWProtocolAssessment(
            bluetooth: bluetoothLevel,
            adapter: adapterLevel,
            obd: obdLevel,
            frm: frmLevel,
            adapterDetails: adapterDetails,
            obdDetails: obdDetails,
            frmDetails: frmDetails
        )
    }
}
