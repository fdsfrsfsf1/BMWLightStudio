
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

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

                VStack(alignment: .leading, spacing: 12) {
                    Text("ВХОДНЫЕ ДАННЫЕ")
                        .font(.caption.bold())
                        .tracking(1.5)
                        .foregroundStyle(.secondary)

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

                VStack(alignment: .leading, spacing: 14) {
                    Text("РЕЗУЛЬТАТ АНАЛИЗА")
                        .font(.caption.bold())
                        .tracking(1.5)
                        .foregroundStyle(.secondary)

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

                VStack(alignment: .leading, spacing: 8) {
                    Text("ОГРАНИЧЕНИЯ")
                        .font(.caption.bold())
                        .tracking(1.5)
                        .foregroundStyle(.secondary)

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
            .padding(20)
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .navigationTitle("Анализатор")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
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
}
