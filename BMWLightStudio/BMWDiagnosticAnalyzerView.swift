
import SwiftUI

struct BMWDiagnosticAnalyzerView: View {

    @State private var response = """
    86F11841008018001179
    86F1124100BF9FA89161
    """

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

    private var selfTests: [(title: String, passed: Bool, detail: String)] {
        let first = BMWDiagnosticResponseAnalyzer.analyze(
            "86F11841008018001179"
        )

        let second = BMWDiagnosticResponseAnalyzer.analyze(
            "86F1124100BF9FA89161"
        )

        let corrupted = BMWDiagnosticResponseAnalyzer.analyze(
            "86F11841008018001178"
        )

        return [
            (
                "Первый ответ OBD-II",
                first.type == .obd,
                "86F11841008018001179"
            ),
            (
                "Второй ответ OBD-II",
                second.type == .obd,
                "86F1124100BF9FA89161"
            ),
            (
                "Обнаружение неправильной суммы",
                corrupted.type == .checksumError,
                "Последний байт изменён с 79 на 78"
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

            Text("Разбор структуры диагностических ответов")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("ВХОДНЫЕ ДАННЫЕ")

            TextEditor(text: $response)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 150)
                .padding(8)
                .scrollContentBackground(.hidden)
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
            sectionTitle("РЕЗУЛЬТАТ АНАЛИЗА")

            if analyses.isEmpty {
                Text("Нет данных для анализа")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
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
                    .foregroundStyle(passedTests == selfTests.count ? .green : .orange)

                Text("/ \(selfTests.count) теста пройдено")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ForEach(Array(selfTests.enumerated()), id: \.offset) { _, test in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: test.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(test.passed ? .green : .red)
                            .font(.title3)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(test.title)
                                .font(.subheadline.bold())

                            Text(test.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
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

            Text("Тесты выполняются локально. Автомобиль и Bluetooth-адаптер не используются.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var limitationsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("ОГРАНИЧЕНИЯ")

            Text("""
            Анализатор работает локально с введёнными данными.

            Проверка контрольной суммы не означает, что определён конкретный блок автомобиля.

            Адреса источников показываются как HEX-значения. Их принадлежность FRM, JBE или другому ECU пока не подтверждена.

            Команды автомобилю не отправляются.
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
