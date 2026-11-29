
import Foundation

// MARK: - BMW Light Elements

enum BMWLightElement: String, CaseIterable, Identifiable, Codable {

    case angelEyes
    case lowBeam
    case highBeam
    case fogLights
    case leftTurnSignal
    case rightTurnSignal

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .angelEyes:
            return "Ангельские глазки"

        case .lowBeam:
            return "Ближний свет"

        case .highBeam:
            return "Дальний свет"

        case .fogLights:
            return "Противотуманные фары"

        case .leftTurnSignal:
            return "Левый поворотник"

        case .rightTurnSignal:
            return "Правый поворотник"
        }
    }
}

// MARK: - BMW Light Show Step

struct BMWLightShowStep: Identifiable, Codable {

    var id: UUID
    var enabledLights: Set<BMWLightElement>
    var durationMilliseconds: UInt64

    init(
        id: UUID = UUID(),
        enabledLights: Set<BMWLightElement>,
        durationMilliseconds: UInt64 = 500
    ) {
        self.id = id
        self.enabledLights = enabledLights
        self.durationMilliseconds = durationMilliseconds
    }
}

// MARK: - BMW Light Show Preset

struct BMWLightShowPreset: Identifiable {

    let id: UUID
    var name: String
    var steps: [BMWLightShowStep]

    init(
        id: UUID = UUID(),
        name: String,
        steps: [BMWLightShowStep]
    ) {
        self.id = id
        self.name = name
        self.steps = steps
    }
}
