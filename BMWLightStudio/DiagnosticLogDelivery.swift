import Foundation
import Combine
import CryptoKit
import Security

/// Persistent FIFO outbox for diagnostic reports.
/// A report is removed only after the configured HTTPS endpoint returns HTTP 2xx.
@MainActor
final class DiagnosticLogDelivery: ObservableObject {
    @Published private(set) var endpoint: String
    @Published private(set) var accessToken: String
    @Published private(set) var status = "Отправка не настроена"
    @Published private(set) var isSending = false
    @Published private(set) var pendingCount = 0

    var pendingReport: String? { queue.first?.report }

    private let defaults = UserDefaults.standard
    private let endpointKey = "BMWLightStudio.delivery.endpoint"
    private let keychainService = "BMWLightStudio.DiagnosticLogDelivery"
    private let keychainAccount = "receiver-token"
    private let queueKey = "BMWLightStudio.delivery.queue"
    private let legacyPendingKey = "BMWLightStudio.delivery.pendingReport"
    private let legacyReportIDKey = "BMWLightStudio.delivery.reportID"
    private let lastEnqueuedFingerprintKey = "BMWLightStudio.delivery.lastEnqueuedFingerprint"

    private var queue: [QueuedReport] = []
    private var retryTask: Task<Void, Never>?
    private var retryCount = 0

    private struct QueuedReport: Codable, Identifiable {
        let id: String
        let report: String
        let createdAt: Date
    }

    private struct Payload: Encodable {
        let reportID: String
        let generatedAt: String
        let application: String
        let report: String
    }

    init() {
        endpoint = defaults.string(forKey: endpointKey) ?? ""
        accessToken = Self.readToken(service: keychainService, account: keychainAccount) ?? ""

        if let data = defaults.data(forKey: queueKey),
           let restored = try? JSONDecoder().decode([QueuedReport].self, from: data) {
            queue = restored
        } else if let legacyReport = defaults.string(forKey: legacyPendingKey) {
            let legacyID = defaults.string(forKey: legacyReportIDKey) ?? UUID().uuidString
            queue = [
                QueuedReport(id: legacyID, report: legacyReport, createdAt: Date())
            ]
        }

        pendingCount = queue.count
        persistQueue()

        if !queue.isEmpty {
            status = endpoint.isEmpty
                ? "В очереди \(queue.count) отчёт(а). Нужен HTTPS-сервер"
                : "В очереди \(queue.count) отчёт(а). Возобновляю отправку"
            if !endpoint.isEmpty {
                Task { [weak self] in
                    await Task.yield()
                    self?.sendNextReport()
                }
            }
        }
    }

    func configure(endpoint rawValue: String, token rawToken: String) {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            status = "Нужен корректный HTTPS URL сервера"
            return
        }

        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.count >= 32 else {
            status = "Токен доступа должен содержать минимум 32 символа"
            return
        }
        guard Self.saveToken(token, service: keychainService, account: keychainAccount) else {
            status = "Не удалось сохранить токен в iOS Keychain"
            return
        }

        endpoint = value
        accessToken = token
        defaults.set(value, forKey: endpointKey)
        status = queue.isEmpty
            ? "HTTPS-сервер и токен сохранены"
            : "Сервер сохранён. Отправляю очередь: \(queue.count)"
        sendNextReport()
    }

    func enqueue(_ report: String) {
        let value = report.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 100,
              value.contains("BMW LIGHT STUDIO"),
              value.contains("КОНЕЦ ОТЧЁТА") else {
            status = "Отчёт не прошёл проверку целостности и не поставлен в очередь"
            return
        }

        let fingerprint = Self.fingerprint(value)
        guard defaults.string(forKey: lastEnqueuedFingerprintKey) != fingerprint else {
            if !queue.isEmpty { sendNextReport() }
            return
        }

        let item = QueuedReport(
            id: UUID().uuidString,
            report: value,
            createdAt: Date()
        )
        queue.append(item)
        defaults.set(fingerprint, forKey: lastEnqueuedFingerprintKey)
        persistQueue()
        status = endpoint.isEmpty
            ? "Отчёт сохранён в очереди (\(queue.count)). Укажи HTTPS-сервер"
            : "Отчёт добавлен в очередь (\(queue.count))"
        sendNextReport()
    }

    func retryPendingReport() {
        retryCount = 0
        retryTask?.cancel()
        sendNextReport()
    }

    private func persistQueue() {
        pendingCount = queue.count
        if let data = try? JSONEncoder().encode(queue) {
            defaults.set(data, forKey: queueKey)
        }
        if let first = queue.first {
            defaults.set(first.report, forKey: legacyPendingKey)
            defaults.set(first.id, forKey: legacyReportIDKey)
        } else {
            defaults.removeObject(forKey: legacyPendingKey)
            defaults.removeObject(forKey: legacyReportIDKey)
        }
    }

    private func sendNextReport() {
        guard !isSending, let item = queue.first else {
            if queue.isEmpty && !isSending {
                status = "Все диагностические отчёты доставлены"
            }
            return
        }

        guard let url = URL(string: endpoint),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            status = "В очереди \(queue.count) отчёт(а). Настрой HTTPS-сервер"
            return
        }

        isSending = true
        status = "Отправка отчёта 1 из \(queue.count)…"

        let payload = Payload(
            reportID: item.id,
            generatedAt: ISO8601DateFormatter().string(from: item.createdAt),
            application: "BMW Light Studio",
            report: item.report
        )

        Task {
            do {
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.timeoutInterval = 30
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("application/json", forHTTPHeaderField: "Accept")
                request.setValue(item.id, forHTTPHeaderField: "Idempotency-Key")
                request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                request.httpBody = try JSONEncoder().encode(payload)

                let (_, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw DeliveryError.invalidResponse
                }
                guard (200...299).contains(http.statusCode) else {
                    throw DeliveryError.httpStatus(http.statusCode)
                }

                // Remove only the exact report acknowledged by the server.
                queue.removeAll { $0.id == item.id }
                persistQueue()
                retryCount = 0
                status = "Отчёт подтверждён сервером · HTTP \(http.statusCode). Осталось: \(queue.count)"
                isSending = false
                if !queue.isEmpty {
                    sendNextReport()
                } else {
                    status = "Все диагностические отчёты доставлены · HTTP \(http.statusCode)"
                }
            } catch {
                isSending = false
                status = "Ошибка отправки: \(error.localizedDescription). В очереди: \(queue.count)"
                scheduleRetry()
            }
        }
    }

    /// Retry indefinitely with capped exponential backoff; the queue survives app restarts.
    private func scheduleRetry() {
        guard !endpoint.isEmpty, !queue.isEmpty else { return }
        retryCount = min(retryCount + 1, 7)
        let delaySeconds = min(300, 5 * (1 << (retryCount - 1)))
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(delaySeconds) * 1_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled, let self else { return }
            self.sendNextReport()
        }
    }

    private static func readToken(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveToken(_ token: String, service: String, account: String) -> Bool {
        let data = Data(token.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var add = query
        for (key, value) in update { add[key] = value }
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
    private static func fingerprint(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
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
