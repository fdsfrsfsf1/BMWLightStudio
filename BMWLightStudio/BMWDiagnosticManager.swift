import Foundation
import Combine

@MainActor
final class BMWDiagnosticManager: ObservableObject {

    enum State: Equatable {
        case disconnected
        case adapterConnected
        case adapterConfigured
        case frmAddressResponded
        case frmIdentified
    }

    @Published private(set) var state: State = .disconnected
    @Published private(set) var statusText = "Тип ECU ещё не подтверждён"

    var isFRMIdentified: Bool {
        if case .frmIdentified = state { return true }
        return false
    }

    func updateConnection(isConnected: Bool) {
        guard isConnected else {
            reset()
            return
        }

        if case .disconnected = state {
            state = .adapterConnected
            statusText = "vLinker подключён. тип ECU-кандидата не проверен"
        }
    }

    func updateAdapterProfile(isReady: Bool) {
        guard isReady else {
            if state != .disconnected {
                state = .adapterConnected
                statusText = "Адаптер подключён. тип ECU-кандидата не проверен"
            }
            return
        }

        guard state != .disconnected else { return }
        state = .adapterConfigured
        statusText = "Профиль ELM настроен. тип ECU не подтверждён"
    }

    func updateFRMIdentification(
        addressResponded: Bool,
        identityConfirmed: Bool
    ) {
        guard state != .disconnected else { return }

        if identityConfirmed {
            state = .frmIdentified
            statusText = "Идентификатор FRM получен. Команды управления не проверены"
        } else if addressResponded {
            state = .frmAddressResponded
            statusText = "Диагностический адрес ответил. Тип ECU не подтверждён"
        } else {
            state = .adapterConfigured
            statusText = "Профиль ELM настроен. тип ECU не подтверждён"
        }
    }

    func reset() {
        state = .disconnected
        statusText = "Тип ECU ещё не подтверждён"
    }
}
