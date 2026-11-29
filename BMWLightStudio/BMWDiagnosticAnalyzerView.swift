
import SwiftUI

struct BMWDiagnosticAnalyzerView: View {

    @State private var response = """
86F11841008018001179
86F1124100BF9FA89161
"""

    private var analyses: [BMWDiagnosticAnalysis] {
        response
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { BMWDiagnosticResponseAnalyzer.analyze($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {

                    VStack(alignment: .leading, spacing: 8) {
                        Text("АНАЛИЗ ДАННЫХ")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("Диагностический анализатор")
                            .font(.title2.bold())

                        Text("Вставь ответ адаптера, чтобы определить тип полученных данных.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("ВХОДНЫЕ ДАННЫЕ")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        TextEditor(text: $response)
                            .font(.system(.body, design: .monospaced))
                            .frame(minHeight: 150)
                            .padding(8)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    HStack {
                        Button {
                            response = ""
                        } label: {
                            Label("Очистить", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            response = """
                            86F11841008018001179
                            86F1124100BF9FA89161
                            """
                        } label: {
                            Label("Пример", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(.bordered)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("РЕЗУЛЬТАТ АНАЛИЗА")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)

                        if analyses.isEmpty {
                            ContentUnavailableView(
                                "Нет данных",
                                systemImage: "doc.text.magnifyingglass",
                                description: Text("Вставь диагностический ответ в поле выше.")
                            )
                        } else {
                            ForEach(Array(analyses.enumerated()), id: \.offset) { index, analysis in
                                analysisCard(analysis, index: index + 1)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label("Важное ограничение", systemImage: "info.circle")
                            .font(.headline)

                        Text("Анализатор распознаёт общие признаки данных. Он не определяет конкретный блок BMW без подтверждённого протокола и корректной структуры диагностического ответа.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Анализатор")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func analysisCard(
        _ analysis: BMWDiagnosticAnalysis,
        index: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ОТВЕТ \(index)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                Spacer()

                Text(analysis.type.rawValue)
                    .font(.caption2.bold())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.blue.opacity(0.12))
                    .foregroundStyle(.blue)
                    .clipShape(Capsule())
            }

            Text(analysis.normalizedValue)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)

            Text(analysis.explanation)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
