
import Foundation

enum BMWDiagnosticResponseType: String {
    case empty = "ПУСТОЙ ОТВЕТ"
    case adapter = "ОТВЕТ АДАПТЕРА"
    case obd = "СТАНДАРТНЫЙ OBD-ОТВЕТ"
    case negative = "ОТКАЗ ДИАГНОСТИКИ"
    case possibleFrame = "ВОЗМОЖНЫЙ ДИАГНОСТИЧЕСКИЙ КАДР"
    case unknown = "НЕРАСПОЗНАННЫЕ ДАННЫЕ"
}

struct BMWDiagnosticAnalysis {
    let type: BMWDiagnosticResponseType
    let normalizedValue: String
    let explanation: String

    var formattedText: String {
        """
        \(type.rawValue)
        Данные: \(normalizedValue.isEmpty ? "нет" : normalizedValue)
        \(explanation)
        """
    }
}

enum BMWDiagnosticResponseAnalyzer {

    static func analyze(_ response: String) -> BMWDiagnosticAnalysis {
        let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            return BMWDiagnosticAnalysis(
                type: .empty,
                normalizedValue: "",
                explanation: "Адаптер не передал содержимого ответа."
            )
        }

        let upper = trimmed.uppercased()
        let compact = upper.filter { !$0.isWhitespace }

        if compact == "OK" ||
            compact.contains("ELM327") ||
            compact.contains("SEARCHING...") ||
            compact.contains("BUS INIT") ||
            compact.contains("STOPPED") ||
            compact.contains("UNABLETOCONNECT") {

            return BMWDiagnosticAnalysis(
                type: .adapter,
                normalizedValue: upper,
                explanation: "Служебный ответ ELM327 или сообщение адаптера. Сам по себе не подтверждает связь с конкретным блоком автомобиля."
            )
        }

        if compact.contains("7F"), compact.count >= 6 {
            return BMWDiagnosticAnalysis(
                type: .negative,
                normalizedValue: compact,
                explanation: "Обнаружен шаблон отрицательного диагностического ответа. Для определения причины нужны адреса, контекст запроса и полный кадр."
            )
        }

        if compact.contains("4100") {
            return BMWDiagnosticAnalysis(
                type: .obd,
                normalizedValue: compact,
                explanation: "Обнаружен положительный ответ на стандартный OBD-запрос Mode 01 PID 00. Это подтверждает OBD-ответ, но не идентифицирует FRM1."
            )
        }

        if compact.contains("41"), compact.count >= 6 {
            return BMWDiagnosticAnalysis(
                type: .obd,
                normalizedValue: compact,
                explanation: "Похоже на положительный ответ стандартного OBD Mode 01. Конкретный блок BMW по этому признаку не установлен."
            )
        }

        let hexOnly = compact.allSatisfy {
            $0.isHexDigit
        }

        if hexOnly && compact.count >= 6 {
            return BMWDiagnosticAnalysis(
                type: .possibleFrame,
                normalizedValue: compact,
                explanation: "Получена последовательность шестнадцатеричных данных. Она может быть диагностическим кадром, но без подтверждённого протокола и структуры нельзя определить отправителя или назначение."
            )
        }

        return BMWDiagnosticAnalysis(
            type: .unknown,
            normalizedValue: upper,
            explanation: "Формат ответа пока не распознан. Сохраняем исходные данные без предположений об их значении."
        )
    }
}
