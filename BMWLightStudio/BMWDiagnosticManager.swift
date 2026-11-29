
import Foundation
import Combine

@MainActor
final class BMWDiagnosticManager: ObservableObject {

    enum State {
        case disconnected
        case adapterConnected
        case adapterConfigured
        case frmIdentified
    }

    @Published private(set) var state: State = .disconnected
    @Published private(set) var statusText = "FRM1 ещё не идентифицирован"

    var isFRMIdentified: Bool {
        if case .frmIdentified = state {
            return true
        }
        return false
    }

    func updateConnection(isConnected: Bool) {
        guard isConnected else {
            reset()
            return
        }

        if case .disconnected = state {
            state = .adapterConnected
            statusText = "vLinker подключён. FRM1 не проверен"
        }
    }

    func updateAdapterProfile(isReady: Bool) {
        if !isReady {
            if case .adapterConfigured = state {
                state = .adapterConnected
            }

            if case .disconnected = state {
                statusText = "Адаптер не подключён"
            } else {
                statusText = "Адаптер подключён. FRM1 не проверен"
            }
            return
        }

        guard case .disconnected = state else {
            state = .adapterConfigured
            statusText = "Профиль ELM настроен. FRM1 не идентифицирован"
            return
        }

        state = .adapterConfigured
        statusText = "Профиль ELM настроен. FRM1 не идентифицирован"
    }

    func reset() {
        state = .disconnected
        statusText = "FRM1 ещё не идентифицирован"
    }
}
