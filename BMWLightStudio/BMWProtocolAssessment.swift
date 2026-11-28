
import Foundation

// MARK: - Diagnostic evidence

enum BMWEvidenceLevel: String {
    case unavailable = "Не обнаружено"
    case detected = "Обнаружено"
    case confirmed = "Подтверждено"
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
            return "Связь с FRM1 подтверждена"
        }

        if obd == .confirmed {
            return "OBD работает, связь с FRM1 не подтверждена"
        }

        if adapter == .confirmed {
            return "Адаптер отвечает, связь с автомобилем не подтверждена"
        }

        if bluetooth == .confirmed {
            return "BLE подключение установлено"
        }

        return "Диагностическая связь не установлена"
    }

    // MARK: - Assessment

    static func evaluate(
        log: [String],
        isBluetoothConnected: Bool,
        isAdapterReady: Bool
    ) -> BMWProtocolAssessment {

        let content = log
            .joined(separator: "\n")
            .uppercased()

        let bluetoothLevel: BMWEvidenceLevel =
            isBluetoothConnected ? .confirmed : .unavailable

        let adapterResponded =
            content.contains("ELM327")
            || content.contains("VLINKER")
            || content.contains("[ADAPTER]")
            || content.contains("ATDP")
            || content.contains("ATDPN")

        let adapterLevel: BMWEvidenceLevel =
            isAdapterReady && adapterResponded
            ? .confirmed
            : (adapterResponded ? .detected : .unavailable)

        let obdResponded =
            content.contains("4100")
            || content.contains("[OBD]")

        let obdLevel: BMWEvidenceLevel =
            obdResponded ? .confirmed : .unavailable

        // Наличие валидного формата KWP-кадра само по себе
        // не доказывает, что ответил именно блок FRM1.
        // Поэтому автоматическое подтверждение FRM запрещено.
        let frmLevel: BMWEvidenceLevel = .unavailable

        let adapterDetails: String

        if adapterLevel == .confirmed {
            adapterDetails = "Адаптер отвечает через BLE и диагностический канал"
        } else if adapterLevel == .detected {
            adapterDetails = "Обнаружены признаки ответа адаптера"
        } else {
            adapterDetails = "Ответ адаптера пока не обнаружен"
        }

        let obdDetails: String

        if obdLevel == .confirmed {
            obdDetails = "Получен ответ стандартного OBD. Это не подтверждает доступ к FRM1"
        } else {
            obdDetails = "Ответ стандартного OBD пока не подтверждён"
        }

        let frmDetails =
            "FRM1 не идентифицирован. Адрес и протокол блока требуют проверки"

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
