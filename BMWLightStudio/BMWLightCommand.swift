
import Foundation
import Combine

// MARK: - Light elements

enum BMWLightElement: String, CaseIterable, Identifiable {
    case angelEyes
    case lowBeam
    case highBeam
    case fogLights
    case leftTurnSignal
    case rightTurnSignal

    var id: String { rawValue }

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
