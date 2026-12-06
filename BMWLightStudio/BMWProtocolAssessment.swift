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

        // Нельзя подтверждать FRM только по строке "5A80":
        // проверяем направление адресов, положительный ответ,
        // целостность KWP и наличие полного кадра в журнале.
        let addressesOK =
            (text.contains("SOURCE: 72") && text.contains("TARGET: F1")) ||
            text.contains("RESPONSE TARGET: F1 SOURCE: 72") ||
            text.contains("FRM RX FRAME: 9F F1 72") ||
            text.contains("KWP RX FRAME: 9F F1 72")
        let positive =
            text.contains("POSITIVE IDENTIFICATION RESPONSE") ||
            text.contains("ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ 5A 80 ПОЛУЧЕН")
        let checksumOK =
            text.contains("KWP CHECKSUM: OK") || text.contains("CHECKSUM: OK")
        let framePresent =
            text.contains("FRM RX FRAME") || text.contains("KWP RX FRAME")

        let confirmed = addressesOK && positive && checksumOK && framePresent
        let frm: BMWEvidenceLevel =
            confirmed ? .confirmed : (framePresent ? .detected : .unavailable)

        let hasConfirmedFRMPartNumber = identificationRecords.contains {
            $0.confirmsKnownBMWFRMPartNumber
        }
        let hasFRMPartNumberCandidate = identificationRecords.contains {
            $0.leadingBMWPartNumberCandidate == "9128184"
        }
        let frmIdentity: BMWEvidenceLevel =
            hasConfirmedFRMPartNumber ? .confirmed :
            hasFRMPartNumberCandidate ? .detected : .unavailable

        let frmIdentityDetails: String
        if hasConfirmedFRMPartNumber {
            frmIdentityDetails = "Ответ 1A 91 содержит три одинаковые корректные BCD-группы 9128184. Номер совпадает с BMW OEM 61359128184, который каталогизирован как Footwell Module / FRM для ряда E90/E91. Это подтверждает аппаратный номер, но не точную версию ПО, кодировку или поддержку команд управления."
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
            frmDetails = "ECU по адресу 0x72 ответил на 1A 80 положительным 5A 80. Адреса 72/F1 совпали, KWP-контрольная сумма прошла проверку.\n" +
                frmIdentityDetails + "\n" +
                (identifiers.isEmpty
                    ? "Дополнительные идентификаторы см. в структурированном отчёте."
                    : identifiers.joined(separator: "\n"))
        } else if framePresent {
            frmDetails = "KWP-кадр обнаружен, но не выполнены все условия подтверждения ответа ECU 0x72. Проверь адреса, положительный ответ и checksum."
        } else {
            frmDetails = "Проверенный ответ ECU 0x72 пока не найден в журнале."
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
