import Foundation

// MARK: - K-Line protocol profiles

enum BMWKLineProfile: String, CaseIterable, Identifiable {

    case iso9141 = "ISO 9141-2"
    case kwpSlow = "KWP2000 Slow Init"
    case kwpFast = "KWP2000 Fast Init"

    var id: String { rawValue }

    var elmCommand: String {
        switch self {
        case .iso9141:
            return "ATSP3"
        case .kwpSlow:
            return "ATSP4"
        case .kwpFast:
            return "ATSP5"
        }
    }

    var description: String {
        switch self {
        case .iso9141:
            return "ISO 9141-2, стандартная K-Line"
        case .kwpSlow:
            return "KWP2000 с медленной инициализацией"
        case .kwpFast:
            return "KWP2000 с быстрой инициализацией"
        }
    }
}

// MARK: - Response types

enum BMWKLineResponseStatus {
    case success
    case noData
    case unableToConnect
    case adapterError
    case timeout
    case unknown
}

struct BMWKLineResponse {

    let raw: String
    let lines: [String]
    let status: BMWKLineResponseStatus

    var isSuccessful: Bool {
        status == .success
    }
}

// MARK: - BMW K-Line transport foundation

final class BMWKLineTransport {

    static let profiles = BMWKLineProfile.allCases

    private(set) var selectedProfile: BMWKLineProfile?

    private(set) var isInitialized = false

    private(set) var lastResponse: BMWKLineResponse?

    init() {}

    // MARK: - Profile selection

    func selectProfile(_ profile: BMWKLineProfile) {
        selectedProfile = profile
        isInitialized = false
        lastResponse = nil
    }

    func getInitializationCommand() -> String? {
        guard let selectedProfile else {
            return nil
        }

        return selectedProfile.elmCommand
    }

    func markInitialized(_ initialized: Bool) {
        isInitialized = initialized
    }

    // MARK: - ELM327 command preparation

    func prepareAdapterCommands() -> [String] {
        return [
            "ATE0",
            "ATL0",
            "ATS0",
            "ATH1"
        ]
    }

    // MARK: - Response parsing

    func parseResponse(_ raw: String) -> BMWKLineResponse {

        let normalized = raw
            .uppercased()
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: ">", with: "")

        let lines = normalized
            .components(separatedBy: .newlines)
            .map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter {
                !$0.isEmpty
            }

        let content = lines.joined(separator: " ")

        let status: BMWKLineResponseStatus

        if content.contains("UNABLE TO CONNECT")
            || content.contains("UNABLETOCONNECT") {
            status = .unableToConnect

        } else if content.contains("NO DATA")
            || content.contains("NODATA") {
            status = .noData

        } else if content.contains("BUS ERROR")
            || content.contains("CAN ERROR")
            || content.contains("BUFFER FULL")
            || content.contains("?") {
            status = .adapterError

        } else if content.contains("SEARCHING")
            || content.contains("STOPPED") {
            status = .unknown

        } else if lines.contains(where: {
            $0.range(
                of: "^[0-9A-F]{2}([0-9A-F]{2})+$",
                options: .regularExpression
            ) != nil
        }) {
            status = .success

        } else {
            status = .unknown
        }

        let result = BMWKLineResponse(
            raw: raw,
            lines: lines,
            status: status
        )

        lastResponse = result

        return result
    }

    // MARK: - Diagnostics

    func reset() {
        selectedProfile = nil
        isInitialized = false
        lastResponse = nil
    }

    func statusDescription(
        for status: BMWKLineResponseStatus
    ) -> String {
      switch status {
        case .success:
            return "Получен ответ"

        case .noData:
            return "Адаптер не получил данные"

        case .unableToConnect:
            return "Не удалось установить соединение"

        case .adapterError:
            return "Ошибка адаптера или протокола"

        case .timeout:
            return "Истекло время ожидания"

        case .unknown:
            return "Ответ не распознан"
        }
    }
}
