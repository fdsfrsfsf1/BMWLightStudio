import Foundation

enum BMWEvidenceLevel {
    case unavailable
    case detected
    case confirmed
}

struct BMWProtocolAssessment {
    let bluetooth: BMWEvidenceLevel
    let adapter: BMWEvidenceLevel
    let obd: BMWEvidenceLevel
    // .confirmed here means a valid ECU 0x72 identification response,
    // not proof of the ECU family or hardware variant.
    let frm: BMWEvidenceLevel
    let frmIdentity: BMWEvidenceLevel
    let frmIdentityDetails: String
    let adapterDetails: String
    let obdDetails: String
    let frmDetails: String

    var summary: String {
        if frm == .confirmed {
            if frmIdentity == .confirmed {
                return "Ответ ECU 0x72 и аппаратный номер BMW FRM 9128184 подтверждены."
            }
            if frmIdentity == .detected {
                return "ECU 0x72 ответил; найден кандидат номера BMW 9128184, требуется подтверждение по 1A 91."
            }
            return "Получен проверенный ответ ECU 0x72 на запрос 1A 80. Аппаратная идентификация FRM ещё не подтверждена."
        }
        if frm == .detected {
            return "KWP-ответ обнаружен, но тип блока ещё не установлен."
        }
        if obd == .confirmed {
            return "OBD-обмен обнаружен. Ответ ECU 0x72 пока не подтверждён."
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
        identificationRecords: [BMWECUIdentificationRecord] = []
    ) -> BMWProtocolAssessment {
        let text = log.joined(separator: "\n").uppercased()

        let bluetooth: BMWEvidenceLevel =
            isBluetoothConnected ? .confirmed : .unavailable

        let adapterResponded =
            text.contains("VLINKER") ||
            text.contains("ELM RX") ||
            text.contains("ATDPN:") ||
            text.contains("ADAPTER")

        let adapter: BMWEvidenceLevel =
            isAdapterReady && adapterResponded ? .confirmed :
            adapterResponded ? .detected : .unavailable

        let obdResponded =
            text.contains("4100") || text.contains("410080") ||
            text.contains("4100BF")

        let obd: BMWEvidenceLevel =
            obdResponded ? .confirmed : .unavailable

        // ECU 0x72 evidence is derived from the validated probe record,
        // not from log text. The record already carries the KWP checksum and addresses.
        let hasAddressedECUFrame = identificationRecords.contains {
            $0.command == "1A80" && $0.hasValidAddressedKWPFrame
        }
        let confirmed = identificationRecords.contains {
            $0.confirmsECUAddressResponse
        }
        let frm: BMWEvidenceLevel =
            confirmed ? .confirmed : (hasAddressedECUFrame ? .detected : .unavailable)

        let hasConfirmedFRMPartNumber = confirmed && identificationRecords.contains {
            $0.confirmsKnownBMWFRMPartNumber
        }
        let hasFRMPartNumberCandidate = confirmed && identificationRecords.contains {
            $0.leadingBMWPartNumberCandidate == "9128184"
        }
        let frmIdentity: BMWEvidenceLevel =
            hasConfirmedFRMPartNumber ? .confirmed :
            hasFRMPartNumberCandidate ? .detected : .unavailable

        let frmIdentityDetails: String
        if hasConfirmedFRMPartNumber {
            frmIdentityDetails = "Ответ 1A 91 содержит три одинаковые корректные BCD-группы 9128184. Номер совпадает с BMW OEM 61359128184; в эталонной INPA-распечатке E90 этот номер указан для блока FRM_87 от 19.10.2006. Это соответствует профилю FRM1, но не подтверждает точную версию ПО, кодировку или поддержку команд управления."
        } else if hasFRMPartNumberCandidate {
            frmIdentityDetails = "Начальное поле ответа 1A 80 содержит возможный номер 9128184. Это только кандидат; требуется независимое совпадение повторяющихся групп в ответе 1A 91."
        } else {
            frmIdentityDetails = "Аппаратный номер FRM не подтверждён. Неизвестные байты идентификации сохранены без предположений о модели блока."
        }

        let adapterDetails = adapter == .confirmed
            ? "Адаптер отвечает на команды ELM327; BLE-канал работает."
            : adapter == .detected
                ? "В журнале обнаружены признаки ответа адаптера."
                : "Ответ адаптера пока не обнаружен."

        let obdDetails = obd == .confirmed
            ? "Получен ответ стандартного OBD Mode 01."
            : "Стандартный OBD Mode 01 не подтверждён. Это не отменяет отдельный BMW KWP-ответ."

        let identifiers = log.filter {
            let line = $0.uppercased()
            return line.contains("IDENT 87") ||
                line.contains("IDENT 89") ||
                line.contains("IDENT 91")
        }

        let frmDetails: String
        if confirmed {
            frmDetails = [
                "Получен положительный ответ 1A 80 от ECU 0x72. KWP checksum и адреса target 0xF1 / source 0x72 подтверждены структурированной записью.",
                frmIdentityDetails,
                identifiers.isEmpty
                    ? "Дополнительные идентификаторы см. в структурированном отчёте."
                    : identifiers.joined(separator: "\n")
            ].joined(separator: "\n")
        } else if hasAddressedECUFrame {
            frmDetails = "Получен корректный KWP-кадр с адресами target 0xF1 / source 0x72, но положительный ответ 1A 80 не подтверждён."
        } else {
            frmDetails = "Проверенный ответ ECU 0x72 пока не получен."
        }

        return BMWProtocolAssessment(
            bluetooth: bluetooth,
            adapter: adapter,
            obd: obd,
            frm: frm,
            frmIdentity: frmIdentity,
            frmIdentityDetails: frmIdentityDetails,
            adapterDetails: adapterDetails,
            obdDetails: obdDetails,
            frmDetails: frmDetails
        )
    }
}
