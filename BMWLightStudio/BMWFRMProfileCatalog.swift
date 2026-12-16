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
    // Family placeholders are explicit, but do not inherit FRM_87 live-read capability.
    private static let profiles: [BMWFRMProfile] = [
        BMWFRMProfile(
            identifier: "FRM_87",
            title: "FRM1 / FRM_87",
            readiness: .readOnlyVerified,
            evidence: "Подтверждён профиль чтения на BMW E-серии: адрес ECU 0x72, KWP Fast Init, идентификация 1A 91 с повторяющимся BMW OEM номером 61359128184. Это подтверждает идентификацию и чтение, но не команды управления лампами."
        ),
        BMWFRMProfile(
            identifier: "FRM_70",
            title: "FRM_70 · FRM2/FRM3 SGBD reference",
            readiness: .researchOnly,
            evidence: "EDIABASX SGBD reference FRM_70 rev. 4.000 documents STEUERN_LAMPEN_DIGITAL: local identifier 0x03, ShortTermAdjustment 0x07, ORT from LampNrTexte and ein/aus from DigitalArgument. Exact hardware/software match, D-CAN transport, status decoding and restore behavior are not validated. FRM_70 does not inherit FRM_87 capabilities."
        ),
        BMWFRMProfile(
            identifier: "FRM2",
            title: "FRM2 · профиль ожидает идентификацию",
            readiness: .researchOnly,
            evidence: "Профиль FRM2 зарезервирован отдельно. Нет полного набора подтверждённых аппаратных идентификаторов, SGBD-вариантов и read-only регрессионных трасс. Live-диагностика и управление отключены."
        ),
        BMWFRMProfile(
            identifier: "FRM3",
            title: "FRM3 · профиль ожидает идентификацию",
            readiness: .researchOnly,
            evidence: "Профиль FRM3 зарезервирован отдельно. Нет полного набора подтверждённых аппаратных идентификаторов, SGBD-вариантов и read-only регрессионных трасс. Live-диагностика и управление отключены."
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
