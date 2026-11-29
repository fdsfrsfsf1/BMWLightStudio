
import Foundation
import Combine

// MARK: - ECU Discovery Status

enum BMWECUDiscoveryStatus: String {
    case notChecked = "Не проверялся"
    case searching = "Поиск"
    case detected = "Обнаружен"
    case identified = "Идентифицирован"
    case unavailable = "Недоступен"
    case error = "Ошибка"

    var description: String {
        rawValue
    }
}

// MARK: - ECU Model

struct BMWECUEntry: Identifiable {
    let id: String
    let name: String
    let description: String

    var status: BMWECUDiscoveryStatus
    var diagnosticAddress: String?
    var identification: String?
    var lastResponse: String?
    var lastCheck: Date?

    var isIdentified: Bool {
        status == .identified
    }
}

// MARK: - ECU Discovery Event

struct BMWECUDiscoveryEvent: Identifiable {
    let id = UUID()
    let date: Date
    let message: String
}

// MARK: - BMW ECU Discovery

final class BMWECUDiscovery: ObservableObject {

    // MARK: Published State

    @Published private(set) var controlUnits: [BMWECUEntry] = []

    @Published private(set) var events: [BMWECUDiscoveryEvent] = []

    @Published private(set) var isSearching = false

    @Published private(set) var discoveryStatus =
        "Ожидание диагностики"

    // MARK: Initialization

    init() {
        resetControlUnits()
    }

    // MARK: Initial ECU List

    private func resetControlUnits() {
        controlUnits = [
            BMWECUEntry(
                id: "FRM",
                name: "FRM",
                description: "Блок управления светом",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            ),

            BMWECUEntry(
                id: "JBE",
                name: "JBE",
                description: "Junction Box Electronics",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            ),

            BMWECUEntry(
                id: "CAS",
                name: "CAS",
                description: "Car Access System",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            ),

            BMWECUEntry(
                id: "DME",
                name: "DME",
                description: "Блок управления двигателем",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            ),

            BMWECUEntry(
                id: "EGS",
                name: "EGS",
                description: "Блок управления коробкой передач",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            ),

            BMWECUEntry(
                id: "DSC",
                name: "DSC",
                description: "Система стабилизации",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            ),

            BMWECUEntry(
                id: "KOMBI",
                name: "KOMBI",
                description: "Комбинация приборов",
                status: .notChecked,
                diagnosticAddress: nil,
                identification: nil,
                lastResponse: nil,
                lastCheck: nil
            )
        ]
    }

    // MARK: Search Control

    func beginDiscovery() {
        guard !isSearching else {
            return
        }

        isSearching = true
        discoveryStatus = "Подготовка поиска блоков"

        addEvent("Начата подготовка обнаружения ECU")

        for index in controlUnits.indices {
            if controlUnits[index].status == .notChecked {
                controlUnits[index].status = .searching
            }
        }

        addEvent("Список блоков подготовлен")
        addEvent("Автоматические диагностические запросы пока отключены")
    }

    func finishDiscovery() {
        guard isSearching else {
            return
        }

        isSearching = false
        discoveryStatus = "Проверка завершена"

        for index in controlUnits.indices {
            if controlUnits[index].status == .searching {
                controlUnits[index].status = .notChecked
            }
        }

        addEvent("Поиск завершён")
    }

    func cancelDiscovery() {
        isSearching = false
        discoveryStatus = "Поиск отменён"

        for index in controlUnits.indices {
            if controlUnits[index].status == .searching {
                controlUnits[index].status = .notChecked
            }
        }

        addEvent("Поиск отменён пользователем")
    }

    // MARK: Record Observation

    func recordObservation(
        ecuID: String,
        response: String,
        address: String? = nil
    ) {
        guard let index = controlUnits.firstIndex(
            where: { $0.id == ecuID }
        ) else {
            addEvent("Неизвестный ECU: \(ecuID)")
            return
        }

        controlUnits[index].status = .detected
        controlUnits[index].lastResponse = response
        controlUnits[index].diagnosticAddress = address
        controlUnits[index].lastCheck = Date()

        addEvent(
            "\(controlUnits[index].name): получено диагностическое наблюдение"
        )
    }

    // MARK: Confirm ECU Identity

    func confirmIdentification(
        ecuID: String,
        identification: String,
        address: String,
        evidence: String
    ) {
        guard let index = controlUnits.firstIndex(
            where: { $0.id == ecuID }
        ) else {
            addEvent("Невозможно идентифицировать неизвестный ECU: \(ecuID)")
            return
        }

        guard !identification.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty,
        !address.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty,
        !evidence.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).isEmpty else {
            addEvent("Недостаточно данных для идентификации \(ecuID)")
            return
        }

        controlUnits[index].status = .identified
        controlUnits[index].identification = identification
        controlUnits[index].diagnosticAddress = address
        controlUnits[index].lastResponse = evidence
        controlUnits[index].lastCheck = Date()

        addEvent(
            "\(controlUnits[index].name): идентификация подтверждена"
        )
    }

    // MARK: Mark Unavailable

    func markUnavailable(
        ecuID: String,
        reason: String
    ) {
        guard let index = controlUnits.firstIndex(
            where: { $0.id == ecuID }
        ) else {
            addEvent("Неизвестный ECU: \(ecuID)")
            return
        }

        controlUnits[index].status = .unavailable
        controlUnits[index].lastResponse = reason
        controlUnits[index].lastCheck = Date()

        addEvent(
            "\(controlUnits[index].name): \(reason)"
        )
    }

    // MARK: Mark Error

    func markError(
        ecuID: String,
        reason: String
    ) {
        guard let index = controlUnits.firstIndex(
            where: { $0.id == ecuID }
        ) else {
            addEvent("Неизвестный ECU: \(ecuID)")
            return
        }

        controlUnits[index].status = .error
        controlUnits[index].lastResponse = reason
        controlUnits[index].lastCheck = Date()

        addEvent(
            "\(controlUnits[index].name): ошибка диагностики"
        )
    }

    // MARK: Reset

    func resetDiscovery() {
        isSearching = false
        discoveryStatus = "Ожидание диагностики"

        resetControlUnits()
        events.removeAll()

        addEvent("Данные обнаружения сброшены")
    }

    // MARK: Helpers

    var identifiedCount: Int {
        controlUnits.filter {
            $0.status == .identified
        }.count
    }

    var detectedCount: Int {
        controlUnits.filter {
            $0.status == .detected
        }.count
    }

    var frmEntry: BMWECUEntry? {
        controlUnits.first {
            $0.id == "FRM"
        }
    }

    var isFRMIdentified: Bool {
        frmEntry?.isIdentified ?? false
    }

    private func addEvent(_ message: String) {
        events.append(
            BMWECUDiscoveryEvent(
                date: Date(),
                message: message
            )
        )
    }
}
