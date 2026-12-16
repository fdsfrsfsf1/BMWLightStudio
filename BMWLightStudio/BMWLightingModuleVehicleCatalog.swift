import Foundation

struct BMWLightingModuleVehicleProfile: Identifiable {
    let prgReference: String?
    let module: String
    let chassis: String
    let diagnosticBus: String
    let note: String
    var id: String { prgReference ?? module }
}

enum BMWLightingModuleVehicleCatalog {
    // These are filename-level reference associations only. The imported PRG
    // metadata remains authoritative; no ECU identifier or bus is inferred.
    static let profiles: [BMWLightingModuleVehicleProfile] = [
        BMWLightingModuleVehicleProfile(
            prgReference: "LM60.PRG",
            module: "LM60",
            chassis: "E60 / E61 (reference association)",
            diagnosticBus: "Не определена по имени файла",
            note: "Сопоставление выполнено только по точному имени файла LM60.PRG. Проверь ECU metadata, интерфейс и диагностические параметры внутри PRG перед любым обменом."
        ),
        BMWLightingModuleVehicleProfile(
            prgReference: "LM_E65.PRG",
            module: "LM_E65",
            chassis: "E65 / E66 (reference association)",
            diagnosticBus: "Не определена по имени файла",
            note: "Сопоставление выполнено только по точному имени файла LM_E65.PRG. Это справочная привязка, не подтверждение совместимости команд."
        )
    ]
}
