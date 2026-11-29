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

            if upper.contains("OBD RESPONSE") {
                return true
            }

            guard let marker = upper.range(of: "[DIAGNOSTIC]") else {
                return false
            }

            let payload = upper[marker.upperBound...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let tokens = payload.split(whereSeparator: { $0.isWhitespace })

            let isValidHexBytes: Bool
            if tokens.count == 1 {
                let compact = String(tokens[0])
                isValidHexBytes = compact.count >= 4 &&
                    compact.count.isMultiple(of: 2) &&
                    compact.allSatisfy { $0.isHexDigit } &&
                    compact.hasPrefix("41")
            } else {
                isValidHexBytes = tokens.count >= 2 &&
                    tokens.allSatisfy {
                        $0.count == 2 && $0.allSatisfy { $0.isHexDigit }
                    } &&
                    tokens.first.map { $0 == "41" } == true
            }

            // Do not strip arbitrary characters: words containing A-F could
            // otherwise turn a text message into a false HEX response.
            return isValidHexBytes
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
            frmDetails = "В ответе найден явный маркер FRM. Команды управления всё ещё требуют отдельной проверки."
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
