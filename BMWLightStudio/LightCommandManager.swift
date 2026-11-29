import Foundation
import Combine

@MainActor
final class LightCommandManager: ObservableObject {

    @Published private(set) var enabledIDs: Set<String> = []
    @Published private(set) var lastMessage =
        "Ожидается подтверждение типа ECU-кандидата"

    private(set) var frmVerified = false

    func isEnabled(_ id: String) -> Bool {
        enabledIDs.contains(id)
    }

    /// FRM identity and tested output-control commands are separate capabilities.
    /// This app currently has no verified output command implementation.
    func updateFRMVerification(_ verified: Bool) {
        frmVerified = verified
        enabledIDs.removeAll()

        lastMessage = verified
            ? "FRM идентифицирован. Команды управления ещё не реализованы"
            : "Ожидается подтверждение типа ECU-кандидата"
    }

    func canControl(_ function: LightFunction) -> Bool {
        false
    }

    func setEnabled(_ enabled: Bool, for function: LightFunction) {
        lastMessage = frmVerified
            ? "FRM найден, но команда для \(function.title) ещё не реализована"
            : "Управление заблокировано: тип блока не подтверждён"
    }

    func reset() {
        enabledIDs.removeAll()
        frmVerified = false
        lastMessage = "Ожидается подтверждение типа ECU-кандидата"
    }
}
