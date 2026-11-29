
import Foundation
import Combine

@MainActor
final class LightCommandManager: ObservableObject {

    @Published private(set) var enabledIDs: Set<String> = []
    @Published private(set) var lastMessage =
        "Ожидается подтверждение связи с FRM1"

    // Пока не подтверждены протокол и команды FRM1.
    // Не включать вручную без реализации безопасного обмена.
    private(set) var frmVerified = false

    func isEnabled(_ id: String) -> Bool {
        enabledIDs.contains(id)
    }

    func canControl(_ function: LightFunction) -> Bool {
        frmVerified
    }

    func setEnabled(_ enabled: Bool, for function: LightFunction) {
        guard frmVerified else {
            lastMessage = "Управление заблокировано: FRM1 не идентифицирован"
            return
        }

        // Здесь позднее будет вызов проверенной команды FRM.
        // Пока не отправляем неподтверждённые данные в автомобиль.
        lastMessage = "Команда для \(function.title) ещё не реализована"
    }

    func reset() {
        enabledIDs.removeAll()
        frmVerified = false
        lastMessage = "Ожидается подтверждение связи с FRM1"
    }
}
