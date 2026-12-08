
import Foundation
import Combine

// MARK: - Light elements

enum BMWLightElement: String, CaseIterable, Identifiable {
    case angelEyes
    case lowBeam
    case highBeam
    case daytimeRunningLights
    case frontPositionLights
    case leftTurnSignal
    case rightTurnSignal
    case hazardLights
    case fogLights
    case corneringLights
    case headlightFlash
    case rearPositionLights
    case brakeLights
    case thirdBrakeLight
    case brakeForceDisplay
    case rearLeftTurnSignal
    case rearRightTurnSignal
    case rearHazardLights
    case reverseLights
    case rearFogLight
    case licensePlateLight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .angelEyes: return "Ангельские глазки"
        case .lowBeam: return "Ближний свет"
        case .highBeam: return "Дальний свет"
        case .daytimeRunningLights: return "Дневные ходовые огни"
        case .frontPositionLights: return "Передние габариты"
        case .leftTurnSignal: return "Левый передний поворотник"
        case .rightTurnSignal: return "Правый передний поворотник"
        case .hazardLights: return "Аварийная сигнализация"
        case .fogLights: return "Передние противотуманные фары"
        case .corneringLights: return "Подсветка поворотов"
        case .headlightFlash: return "Моргание дальним"
        case .rearPositionLights: return "Задние габариты"
        case .brakeLights: return "Стоп-сигналы"
        case .thirdBrakeLight: return "Третий стоп-сигнал"
        case .brakeForceDisplay: return "Дополнительные стоп-сигналы BFD"
        case .rearLeftTurnSignal: return "Левый задний поворотник"
        case .rearRightTurnSignal: return "Правый задний поворотник"
        case .rearHazardLights: return "Задняя аварийная сигнализация"
        case .reverseLights: return "Фонари заднего хода"
        case .rearFogLight: return "Задний противотуманный фонарь"
        case .licensePlateLight: return "Подсветка номера"
        }
    }
}

// MARK: - Light command

struct BMWLightCommand: Identifiable {
    let id = UUID()
    let element: BMWLightElement
    let isEnabled: Bool
}

// MARK: - Virtual light state

@MainActor
final class BMWVirtualLightController: ObservableObject {

    @Published private(set) var states: [BMWLightElement: Bool] = [:]
    @Published private(set) var log: [String] = []

    init() {
        for element in BMWLightElement.allCases {
            states[element] = false
        }

        log.append("Виртуальный FRM1 готов")
    }

    func setLight(
        _ element: BMWLightElement,
        enabled: Bool
    ) {
        states[element] = enabled

        let action = enabled ? "ВКЛ" : "ВЫКЛ"
        log.insert("\(element.title): \(action)", at: 0)

        if log.count > 100 {
            log.removeLast()
        }
    }

    func toggle(_ element: BMWLightElement) {
        let currentState = states[element] ?? false
        setLight(element, enabled: !currentState)
    }

    func turnEverythingOff() {
        for element in BMWLightElement.allCases {
            states[element] = false
        }

        log.insert("Все виртуальные световые элементы выключены", at: 0)
    }

    func isEnabled(_ element: BMWLightElement) -> Bool {
        states[element] ?? false
    }
}
