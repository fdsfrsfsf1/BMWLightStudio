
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
            VStack(alignment: .leading, spacing: 20) {
                Text("АНАЛИЗ ДАННЫХ")
                    .font(.caption.bold())
                    .tracking(2)
                    .foregroundStyle(.secondary)

                Text("Диагностический анализатор")
                    .font(.title2.bold())

                Text("Вставь ответ адаптера для анализа.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextEditor(text: $response)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                HStack {
                    Button("Очистить") {
                        response = ""
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button("Восстановить пример") {
                        response = """
                        86F11841008018001179
                        86F1124100BF9FA89161
                        """
                    }
                    .buttonStyle(.bordered)
                }

                Text("РЕЗУЛЬТАТ АНАЛИЗА")
                    .font(.caption.bold())
                    .tracking(1.5)
                    .foregroundStyle(.secondary)

                if analyses.isEmpty {
                    Text("Нет данных для анализа")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(analyses.enumerated()), id: \.offset) { index, item in
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ОТВЕТ \(index + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            Text(item.type.rawValue)
                                .font(.headline)
                                .foregroundStyle(.blue)

                            Text(item.normalizedValue)
                                .font(.system(.body, design: .monospaced))
                                .textSelection(.enabled)

                            Text(item.explanation)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            Color.white.opacity(0.06),
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                    }
                }

                Text("Анализатор не идентифицирует FRM1 по одному HEX-ответу и не отправляет команды автомобилю.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .navigationTitle("Анализатор")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }
}
