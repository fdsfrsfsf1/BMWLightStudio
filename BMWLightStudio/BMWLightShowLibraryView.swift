
import SwiftUI

struct BMWLightShowLibraryView: View {
    @StateObject private var library = BMWLightShowLibrary()
    @StateObject private var lightController = BMWVirtualLightController()

    @State private var selectedRepeatCount = 1
    @State private var statusText = "Выбери сохранённый сценарий"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header

                repeatSelector

                if library.scenarios.isEmpty {
                    emptyState
                } else {
                    ForEach(library.scenarios) { scenario in
                        scenarioCard(scenario)
                    }
                }

                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.gray)
                    .padding(.top, 8)
            }
            .padding()
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("Мои сценарии")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
        .onAppear {
            library.reload()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("МОЯ КОЛЛЕКЦИЯ")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.orange)

            Text("Световые сценарии")
                .font(.title2.bold())
                .foregroundStyle(.white)

            Text("Здесь хранятся созданные тобой последовательности.")
                .font(.subheadline)
                .foregroundStyle(.gray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var repeatSelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Количество повторов")
                .foregroundStyle(.white)
                .font(.subheadline.weight(.medium))

            Picker("Повторы", selection: $selectedRepeatCount) {
                Text("1 раз").tag(1)
                Text("2 раза").tag(2)
                Text("3 раза").tag(3)
                Text("5 раз").tag(5)
            }
            .pickerStyle(.segmented)
        }
        .padding()
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 38))
                .foregroundStyle(.orange)

            Text("Пока нет сценариев")
                .font(.headline)
                .foregroundStyle(.white)

            Text("Создай первый сценарий в конструкторе.")
                .font(.caption)
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 45)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func scenarioCard(
        _ scenario: BMWLightShowSavedScenario
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(scenario.name)
                        .font(.headline)
                        .foregroundStyle(.white)

                    Text("\(scenario.steps.count) шагов")
                        .font(.caption)
                        .foregroundStyle(.gray)
                }

                Spacer()

                Image(systemName: "sparkles")
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 10) {
                Button {
                    play(scenario)
                } label: {
                    Label("Запустить", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                Button(role: .destructive) {
                    delete(scenario)
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 42, height: 36)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func play(_ scenario: BMWLightShowSavedScenario) {
        do {
            try library.loadScenario(id: scenario.id)
            statusText = "Сценарий «\(scenario.name)» загружен. Воспроизведение доступно в конструкторе."
        } catch {
            statusText = "Не удалось загрузить сценарий: \(error.localizedDescription)"
        }
    }

    private func delete(_ scenario: BMWLightShowSavedScenario) {
        do {
            try library.delete(id: scenario.id)
            statusText = "Сценарий удалён"
            library.reload()
        } catch {
            statusText = "Ошибка удаления: \(error.localizedDescription)"
        }
    }
}
