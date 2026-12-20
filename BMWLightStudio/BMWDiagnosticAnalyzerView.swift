
import SwiftUI

struct BMWDiagnosticAnalyzerView: View {

    @ObservedObject var manager: BluetoothManager

    @State private var response = ""

    private var analyses: [BMWDiagnosticAnalysis] {
        response
            .components(separatedBy: .newlines)
            .filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .map {
                BMWDiagnosticResponseAnalyzer.analyze($0)
            }
    }

    // Извлекаем только данные из диагностических RX-блоков.
    // Служебные BLE RX и TX-команды сюда не попадают.
    private var liveResponses: [String] {
        var results: [String] = []

        for entry in manager.obdLog {
            let message: String
            if let timestampEnd = entry.range(of: "] ") {
                message = String(entry[timestampEnd.upperBound...])
            } else {
                message = entry
            }

            // BluetoothManager writes a normalized analyzer result as:
            // [Кадр KWP] HEX. Read only those result lines, not TX commands,
            // BLE packets, timestamps, or explanatory prose.
            guard let resultEnd = message.range(of: "] "),
                  message.hasPrefix("[") else {
                continue
            }

            let candidate = String(message[resultEnd.upperBound...])
                .uppercased()
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "\t", with: "")
                .replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "")
                .replacingOccurrences(of: ">", with: "")

            guard candidate.count >= 4,
                  candidate.count % 2 == 0,
                  candidate.allSatisfy({ $0.isHexDigit }) else {
                continue
            }

            results.append(candidate)
        }

        return Array(results.suffix(30))
    }

    private var liveAnalyses: [BMWDiagnosticAnalysis] {
        liveResponses.map {
            BMWDiagnosticResponseAnalyzer.analyze($0)
        }
    }

    private var selfTests: [(title: String, passed: Bool, detail: String)] {
        let first = BMWDiagnosticResponseAnalyzer.analyze(
            "86F11841008018001179"
        )

        let second = BMWDiagnosticResponseAnalyzer.analyze(
            "86F1124100BF9FA89161"
        )
        let tabSeparated = BMWDiagnosticResponseAnalyzer.analyze(
            "86\tF1\t18\t41\t00\t80\t18\t00\t11\t79"
        )
        let colonSeparated = BMWDiagnosticResponseAnalyzer.analyze(
            "86:F1:18:41:00:80:18:00:11:79"
        )

        let corrupted = BMWDiagnosticResponseAnalyzer.analyze(
            "86F11841008018001178"
        )
        let extended = BMWDiagnosticResponseAnalyzer.analyze(
            "C0F172035A800000"
        )
        let wrappedNegative = BMWDiagnosticResponseAnalyzer.analyze(
            "83F1727F1A1190"
        )
        let corruptedExtended = BMWDiagnosticResponseAnalyzer.analyze(
            "C0F172035A800001"
        )
        let frmStatusStructuresValid =
            BMWFRM87RawStatusDecoder.capturedFixtureSelfTest()

        return [
            (
                "Первый ответ адаптера",
                first.type == .obd,
                "86F11841008018001179"
            ),
            (
                "Второй ответ адаптера",
                second.type == .obd,
                "86F1124100BF9FA89161"
            ),
            (
                "HEX с табуляцией",
                tabSeparated.type == .obd,
                "Табуляция удаляется как пробельный разделитель"
            ),
            (
                "HEX с двоеточиями",
                colonSeparated.type == .obd,
                "Двоеточия удаляются как разделители байтов"
            ),
            (
                "Проверка контрольной суммы",
                corrupted.type == .checksumError,
                "Последний байт изменён с 79 на 78"
            ),
            (
                "Расширенный KWP-кадр",
                extended.type == .kwpFrame,
                "C0F172035A800000 · длина и checksum корректны"
            ),
            (
                "Отрицательный ответ внутри KWP",
                wrappedNegative.type == .negative,
                "83F1727F1A1190 · сервис 1A, NRC 11"
            ),
            (
                "Повреждённая контрольная сумма extended KWP",
                corruptedExtended.type == .checksumError,
                "C0F172035A800001 · checksum намеренно изменена"
            ),
            (
                "Структуры статусов FRM_87",
                frmStatusStructuresValid,
                "0x02: 32 × 2 байта · 0x14: RAW · 0x16: 35 × 1 байт"
            )
        ]
    }

    private var passedTests: Int {
        selfTests.filter { $0.passed }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                liveSection

                inputSection

                analysisSection

                selfTestSection

                limitationsSection
            }
            .padding(20)
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .navigationTitle("Анализатор")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("BMW LIGHT STUDIO")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Анализатор диагностики")
                .font(.title2.bold())

            Text("Обработка ответов диагностического адаптера")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var liveSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("ЖИВОЙ ЖУРНАЛ АДАПТЕРА")

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Полученные ответы")
                        .font(.subheadline.bold())

                    Text("Из Bluetooth-журнала приложения")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(liveResponses.count)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.blue)
            }

            if liveAnalyses.isEmpty {
                Text("Пока нет распознанных HEX-ответов. Подключи адаптер и выполни проверку ELM327.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
            } else {
                ForEach(Array(liveAnalyses.enumerated()), id: \.offset) { index, item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("RX \(index + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            Spacer()

                            Text(item.type.rawValue)
                                .font(.caption.bold())
                                .foregroundStyle(.blue)
                        }

                        Text(item.normalizedValue)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)

                        Text(item.explanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                }
            }

            Text("Экран читает журнал. Новые команды адаптеру не отправляются.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("РУЧНОЙ АНАЛИЗ")

            ZStack(alignment: .topLeading) {
                if response.isEmpty {
                    Text("Вставь HEX-ответ диагностического адаптера")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 16)
                }

                TextEditor(text: $response)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 130)
                    .padding(8)
                    .scrollContentBackground(.hidden)
            }
            .background(
                Color.white.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 14)
            )

            HStack {
                Button("Очистить") {
                    response = ""
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Пример") {
                    response = """
                    86F11841008018001179
                    86F1124100BF9FA89161
                    """
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var analysisSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("РЕЗУЛЬТАТ РУЧНОГО АНАЛИЗА")

            if analyses.isEmpty {
                Text("Нет данных для анализа")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(analyses.enumerated()), id: \.offset) { index, item in
                    resultCard(index: index, item: item)
                }
            }
        }
    }

    private var selfTestSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("САМОПРОВЕРКА ДЕКОДЕРА")

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(passedTests)")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        passedTests == selfTests.count ? .green : .orange
                    )

                Text("/ \(selfTests.count) теста пройдено")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ForEach(Array(selfTests.enumerated()), id: \.offset) { _, test in
                    HStack(alignment: .top, spacing: 12) {
                        Image(
                            systemName: test.passed
                                ? "checkmark.circle.fill"
                                : "xmark.circle.fill"
                        )
                        .foregroundStyle(test.passed ? .green : .red)
                        .font(.title3)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(test.title)
                                .font(.subheadline.bold())

                            Text(test.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                }
            }
            .padding()
            .background(
                Color.white.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 14)
            )
        }
    }

    private var limitationsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("ОГРАНИЧЕНИЯ")

            Text("""
            Анализатор обрабатывает журнал Bluetooth и введённые данные.

            Он не определяет FRM1 только по адресу источника.

            Стандартный OBD-II не означает наличие доступа к блокам кузовной электроники.

            Управляющие команды автомобилю не отправляются.
            """)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineSpacing(4)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.05),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func resultCard(
        index: Int,
        item: BMWDiagnosticAnalysis
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ОТВЕТ \(index + 1)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                Spacer()

                Text(item.type.rawValue)
                    .font(.caption.bold())
                    .foregroundStyle(.blue)
            }

            Text(item.normalizedValue)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)

            Divider()
                .overlay(Color.white.opacity(0.12))

            Text(item.explanation)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineSpacing(4)
                .textSelection(.enabled)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .tracking(1.5)
            .foregroundStyle(.secondary)
    }
}
