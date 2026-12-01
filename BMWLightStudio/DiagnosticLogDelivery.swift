import Foundation
import Combine

/// Sends a completed diagnostic report to a user-configured HTTPS webhook.
/// Reports remain in a persistent outbox until the server confirms a 2xx response.
@MainActor
final class DiagnosticLogDelivery: ObservableObject {
    @Published private(set) var endpoint: String
    @Published private(set) var status = "Отправка не настроена"
    @Published private(set) var isSending = false
    @Published private(set) var pendingReport: String?

    private let defaults = UserDefaults.standard
    private let endpointKey = "BMWLightStudio.delivery.endpoint"
    private let pendingKey = "BMWLightStudio.delivery.pendingReport"
    private let reportIDKey = "BMWLightStudio.delivery.reportID"
    private var retryTask: Task<Void, Never>?
    private var retryCount = 0

    private struct Payload: Encodable {
        let reportID: String
        let generatedAt: String
        let application: String
        let report: String
    }

    init() {
        endpoint = defaults.string(forKey: endpointKey) ?? ""
        pendingReport = defaults.string(forKey: pendingKey)
        if pendingReport != nil {
            status = endpoint.isEmpty
                ? "Отчёт ожидает адрес сервера"
                : "Отчёт ожидает отправки"
            if !endpoint.isEmpty {
                Task { [weak self] in
                    await Task.yield()
                    self?.sendPendingReport()
                }
            }
        }
    }

    func configure(endpoint rawValue: String) {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            status = "Нужен корректный HTTPS URL сервера"
            return
        }
        endpoint = value
        defaults.set(value, forKey: endpointKey)
        status = pendingReport == nil
            ? "Адрес сервера сохранён"
            : "Отчёт ожидает отправки"
        if pendingReport != nil { sendPendingReport() }
    }

    func enqueue(_ report: String) {
        let value = report.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 100,
              value.contains("BMW LIGHT STUDIO"),
              value.contains("КОНЕЦ ОТЧЁТА") else {
            status = "Отчёт неполный: отправка заблокирована"
            return
        }

        // Do not replace an unconfirmed report with a later checkpoint.
        guard pendingReport == nil else {
            status = "В очереди уже есть неподтверждённый отчёт"
            sendPendingReport()
            return
        }

        pendingReport = value
        defaults.set(value, forKey: pendingKey)
        defaults.set(UUID().uuidString, forKey: reportIDKey)
        retryCount = 0
        status = endpoint.isEmpty
            ? "Отчёт сохранён. Укажи HTTPS-сервер для отправки"
            : "Отчёт поставлен в очередь"
        sendPendingReport()
    }

    func retryPendingReport() {
        retryCount = 0
        retryTask?.cancel()
        sendPendingReport()
    }

    private func sendPendingReport() {
        guard !isSending, let report = pendingReport else { return }
        guard let url = URL(string: endpoint),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            status = "Отчёт сохранён локально. Настрой HTTPS-сервер"
            return
        }

        isSending = true
        status = "Отправка диагностического отчёта…"
        let reportID = defaults.string(forKey: reportIDKey) ?? UUID().uuidString
        defaults.set(reportID, forKey: reportIDKey)
        let payload = Payload(
            reportID: reportID,
            generatedAt: ISO8601DateFormatter().string(from: Date()),
            application: "BMW Light Studio",
            report: report
        )

        Task {
            defer { isSending = false }
            do {
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.timeoutInterval = 30
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                request.setValue(reportID, forHTTPHeaderField: "Idempotency-Key")
                request.httpBody = try JSONEncoder().encode(payload)

                let (_, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw DeliveryError.invalidResponse
                }
                guard (200...299).contains(http.statusCode) else {
                    throw DeliveryError.httpStatus(http.statusCode)
                }

                pendingReport = nil
                defaults.removeObject(forKey: pendingKey)
                defaults.removeObject(forKey: reportIDKey)
                retryCount = 0
                status = "Отчёт доставлен · HTTP \(http.statusCode)"
            } catch {
                status = "Ошибка отправки: \(error.localizedDescription). Отчёт сохранён"
                scheduleRetry()
            }
        }
    }

    private func scheduleRetry() {
        guard retryCount < 5, !endpoint.isEmpty else { return }
        retryCount += 1
        let delay = UInt64(min(300, 5 * (1 << (retryCount - 1))))
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            self.sendPendingReport()
        }
    }

    private enum DeliveryError: LocalizedError {
        case invalidResponse
        case httpStatus(Int)

        var errorDescription: String? {
            switch self {
            case .invalidResponse:
                return "Сервер вернул некорректный ответ"
            case .httpStatus(let code):
                return "Сервер ответил HTTP \(code)"
            }
        }
    }
}
