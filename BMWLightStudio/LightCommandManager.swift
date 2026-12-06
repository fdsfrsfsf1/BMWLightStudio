
import Foundation
import Combine

@MainActor
final class LightCommandManager: ObservableObject {

    @Published private(set) var enabledIDs: Set<String> = []

    @Published private(set) var lastMessage =
        "Ожидается подтверждение FRM и проверка команд"

    // Both gates remain false until their evidence-based verification is implemented.
    private(set) var frmVerified = false
    private(set) var commandsVerified = false

    func isEnabled(_ id: String) -> Bool {
        enabledIDs.contains(id)
    }

    /// FRM hardware identity can be updated independently from output-command verification.
    /// Identifying the module never unlocks actuator commands by itself.
    func updateFRMVerification(_ verified: Bool) {
        frmVerified = verified
        enabledIDs.removeAll()
        lastMessage = verified
            ? "Аппаратный номер 9128184 соответствует профилю FRM_87 / FRM1. Команды управления ещё не проверены."
            : "Ожидается подтверждение аппаратного номера FRM."
    }

    func canControl(_ function: LightFunction) -> Bool {
        frmVerified && commandsVerified && !function.frm87LampReferenceIDs.isEmpty
    }

    func setEnabled(_ enabled: Bool, for function: LightFunction) {
        guard frmVerified else {
            lastMessage = "Управление заблокировано: аппаратный номер FRM не подтверждён"
            return
        }
        guard !function.frm87LampReferenceIDs.isEmpty else {
            lastMessage = "Для \(function.title) нет справочных идентификаторов FRM_87"
            return
        }
        guard commandsVerified else {
            lastMessage = "Профиль FRM_87 подтверждён, но команды активации не проверены"
            return
        }

        // Permanent on/off toggles remain disabled; only the separate guarded pulse test exists.
        lastMessage = "Постоянное управление для \(function.title) ещё не реализовано"
    }

    func reset() {
        enabledIDs.removeAll()
        frmVerified = false
        commandsVerified = false
        lastMessage = "Ожидается подтверждение FRM и проверка команд"
    }
}
