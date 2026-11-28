
import Foundation
import Combine

// MARK: - Saved scenario

struct BMWLightShowSavedScenario: Identifiable, Codable {
    let id: UUID
    var name: String
    let steps: [SavedStep]

    struct SavedStep: Codable {
        let enabledLights: [String]
        let durationMilliseconds: UInt64

        init(from step: BMWLightShowStep) {
            enabledLights = step.enabledLights.map(\.rawValue).sorted()
            durationMilliseconds = step.durationMilliseconds
        }

        func makeStep() -> BMWLightShowStep {
            let lights = Set(
                enabledLights.compactMap {
                    BMWLightElement(rawValue: $0)
                }
            )

            return BMWLightShowStep(
                enabledLights: lights,
                durationMilliseconds: durationMilliseconds
            )
        }
    }

    init(name: String, steps: [BMWLightShowStep]) {
        id = UUID()
        self.name = name
        self.steps = steps.map { SavedStep(from: $0) }
    }

    func makePreset() -> BMWLightShowPreset {
        BMWLightShowPreset(
            name: name,
            steps: steps.map { $0.makeStep() }
        )
    }
}

// MARK: - Library errors

enum BMWLightShowLibraryError: LocalizedError {
    case emptyName
    case emptySteps
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "Укажи название сценария"
        case .emptySteps:
            return "Нельзя сохранить пустой сценарий"
        case .encodingFailed:
            return "Не удалось сохранить сценарий"
        }
    }
}

// MARK: - Scenario library

@MainActor
final class BMWLightShowLibrary: ObservableObject {

    @Published private(set) var scenarios: [BMWLightShowSavedScenario] = []

    private let storageKey = "BMWLightStudio.SavedScenarios"

    init() {
        reload()
    }

    // MARK: Save

    func save(
        name: String,
        steps: [BMWLightShowStep]
    ) throws {

        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !cleanName.isEmpty else {
            throw BMWLightShowLibraryError.emptyName
        }

        guard !steps.isEmpty else {
            throw BMWLightShowLibraryError.emptySteps
        }

        let scenario = BMWLightShowSavedScenario(
            name: cleanName,
            steps: steps
        )

        scenarios.insert(scenario, at: 0)
        persist()
    }

    // MARK: Load

    func loadScenario(id: UUID) -> BMWLightShowPreset? {
        guard let scenario = scenarios.first(where: {
            $0.id == id
        }) else {
            return nil
        }

        return scenario.makePreset()
    }

    // MARK: Rename

    func rename(
        id: UUID,
        newName: String
    ) throws {

        let cleanName = newName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !cleanName.isEmpty else {
            throw BMWLightShowLibraryError.emptyName
        }

        guard let index = scenarios.firstIndex(where: {
            $0.id == id
        }) else {
            return
        }

        scenarios[index].name = cleanName
        persist()
    }

    // MARK: Delete

    func delete(id: UUID) {
        scenarios.removeAll { $0.id == id }
        persist()
    }

    // MARK: Reload

    func reload() {
        guard let data = UserDefaults.standard.data(
            forKey: storageKey
        ) else {
            scenarios = []
            return
        }

        do {
            scenarios = try JSONDecoder().decode(
                [BMWLightShowSavedScenario].self,
                from: data
            )
        } catch {
            scenarios = []
        }
    }

    // MARK: Storage

    private func persist() {
        do {
            let data = try JSONEncoder().encode(scenarios)

            UserDefaults.standard.set(
                data,
                forKey: storageKey
            )
        } catch {
            print(
                "BMWLightShowLibrary save error: \(error.localizedDescription)"
            )
        }
    }
}
