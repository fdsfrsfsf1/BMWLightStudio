import Foundation

enum BMWFRMReadiness: String {
    case readOnlyVerified = "Чтение подтверждено"
    case researchOnly = "Требуется проверка PRG и транспорта"
}

struct BMWFRMProfile: Identifiable {
    let identifier: String
    let title: String
    let readiness: BMWFRMReadiness
    let evidence: String
    var id: String { identifier }
    var canReadLiveStatus: Bool { readiness == .readOnlyVerified }
}

enum BMWFRMHardwareProfileCatalog {
    // Deliberately small, evidence-backed registry. Unknown identifiers remain raw-only.
    private static let profiles: [BMWFRMProfile] = [
        BMWFRMProfile(
            identifier: "FRM_87",
            title: "FRM1 / FRM_87",
            readiness: .readOnlyVerified,
            evidence: "Подтверждён профиль чтения на BMW E-серии: адрес ECU 0x72, KWP Fast Init, идентификация 1A 91 с повторяющимся BMW OEM номером 61359128184. Это подтверждает идентификацию и чтение, но не команды управления лампами."
        ),
        BMWFRMProfile(
            identifier: "FRM_70",
            title: "FRM_70",
            readiness: .researchOnly,
            evidence: "Известно имя задания Tool32 steuern_lampen_digital как направление исследования. Это не подтверждает совместимость с ELM327, аргументы задания или безопасное управление выходами."
        )
    ]

    static func profile(manufacturerPartNumber: Int?, sgbdIdentifier: String?) -> BMWFRMProfile? {
        if let manufacturerPartNumber,
           manufacturerPartNumber == 9_128_184 {
            return profiles.first { $0.identifier == "FRM_87" }
        }

        guard let sgbdIdentifier else { return nil }
        let normalized = sgbdIdentifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: ".PRG", with: "")
            .replacingOccurrences(of: ".GRP", with: "")
        return profiles.first { $0.identifier == normalized }
    }
}
