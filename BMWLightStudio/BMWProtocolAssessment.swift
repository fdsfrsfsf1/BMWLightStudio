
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
    let frm: BMWEvidenceLevel

    let adapterDetails: String
    let obdDetails: String
    let frmDetails: String

    var summary: String {
        if frm == .confirmed {
            return "Связь с блоком FRM1 подтверждена."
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
            text.contains("ELM327") ||
            text.contains("VLINKER") ||
            text.contains("SEARCHING") ||
            text.contains("OK") ||
            text.contains("[ADAPTER]")

        let adapterLevel: BMWEvidenceLevel

        if isAdapterReady && adapterResponded {
            adapterLevel = .confirmed
        } else if adapterResponded {
            adapterLevel = .detected
        } else {
            adapterLevel = .unavailable
        }

        let obdResponded =
            text.contains("4100") ||
            text.contains("410080") ||
            text.contains("4100BF")

        let obdLevel: BMWEvidenceLevel =
            obdResponded ? .confirmed : .unavailable

        // Реальный ответ FRM1 пока не идентифицирован.
        // Поэтому подтверждать связь с блоком нельзя.
        let frmLevel: BMWEvidenceLevel = .unavailable

        let adapterDetails: String

        if adapterLevel == .confirmed {
            adapterDetails = "Адаптер отвечает на диагностические запросы."
        } else if adapterLevel == .detected {
            adapterDetails = "Обнаружены признаки ответа адаптера."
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
