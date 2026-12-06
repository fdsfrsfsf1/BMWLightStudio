import Foundation
import Combine

@MainActor
final class BMWDiagnosticManager: ObservableObject {

    enum State {
        case disconnected
        case adapterConnected
        case adapterConfigured
        case frmAddressResponded
        case frmIdentified
    }

    @Published private(set) var state: State = .disconnected
    @Published private(set) var statusText = "Тип ECU ещё не подтверждён"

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
            statusText = "vLinker подключён. Тип ECU ещё не проверен"
        }
    }

    func updateAdapterProfile(isReady: Bool) {
        guard isReady else {
            if case .disconnected = state {
                statusText = "Адаптер не подключён"
            } else {
                state = .adapterConnected
                statusText = "Адаптер подключён. Тип ECU ещё не проверен"
            }
            return
        }

        if case .disconnected = state {
            return
        }
        if case .frmAddressResponded = state {
            return
        }
        if case .frmIdentified = state {
            return
        }

        state = .adapterConfigured
        statusText = "Профиль ELM настроен. Тип ECU ещё не подтверждён"
    }

    func updateFRMIdentification(
        addressResponded: Bool,
        identityConfirmed: Bool
    ) {
        if case .disconnected = state {
            return
        }

        if identityConfirmed {
            state = .frmIdentified
            statusText = "Аппаратный номер BMW FRM 9128184 подтверждён. Управление выходами заблокировано"
        } else if addressResponded {
            state = .frmAddressResponded
            statusText = "ECU 0x72 ответил по KWP. Тип блока ещё не подтверждён"
        } else {
            state = .adapterConfigured
            statusText = "Профиль ELM настроен. Проверенный ответ ECU ещё не получен"
        }
    }

    func reset() {
        state = .disconnected
        statusText = "Тип ECU ещё не подтверждён"
    }
}
