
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
            return "Связь с блоком FRM1 подтверждена."
        }

        if frm == .detected {
            return "Адрес 0x72 ответил по KWP. Название блока ещё не подтверждено."
        }

        if obd == .confirmed {
            return "OBD-обмен обнаружен. Связь с FRM1 пока не подтверждена."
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
        isAdapterReady: Bool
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

        let obdResponded =
            text.contains("[DIAGNOSTIC]") && text.contains("41") ||
            text.contains("OBD RESPONSE")

        let obdLevel: BMWEvidenceLevel =
            obdResponded ? .confirmed : .unavailable

        // Реальный ответ FRM1 пока не идентифицирован.
        // Поэтому подтверждать связь с блоком нельзя.
        let frmLevel: BMWEvidenceLevel = .unavailable

        let adapterDetails: String

        if adapterLevel == .confirmed {
            adapterDetails = "Получен ответ на команду адаптера."
        } else if adapterLevel == .detected {
            adapterDetails = "BLE-канал адаптера готов или есть признаки ответа; ELM-ответ не подтверждён."
        } else {
            adapterDetails = "Ответ адаптера пока не обнаружен."
        }

        let obdDetails: String

        if obdLevel == .confirmed {
            obdDetails = "Получен ответ на стандартный OBD-запрос."
        } else {
            obdDetails = "Ответ на стандартный OBD-запрос не подтверждён."
        }

        let frmDetails =
            "Ответ от BMW FRM1 не идентифицирован. " +
            "Стандартный OBD-ответ не доказывает связь с блоком света."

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
