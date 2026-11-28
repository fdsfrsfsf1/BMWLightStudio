
import SwiftUI

struct BMWLightShowLibraryView: View {

    @StateObject private var library = BMWLightShowLibrary()
    @StateObject private var lightController = BMWVirtualLightController()

    @State private var engine: BMWLightShowEngine?
    @State private var repeatCount = 1

    @State private var selectedScenarioID: UUID?
    @State private var renameText = ""
    @State private var showRenameAlert = false
    @State private var errorMessage: String?
    @State private var showError = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                header
                playbackControls
                scenarioList
                logSection
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("My Shows")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            library.reload()

            if engine == nil {
                engine = BMWLightShowEngine(
                    lightController: lightController
                )
            }
        }
        .onDisappear {
            engine?.stop()
        }
        .alert("Переименовать шоу", isPresented: $showRenameAlert) {
            TextField("Название", text: $renameText)

            Button("Отмена", role: .cancel) {}

            Button("Сохранить") {
                renameSelectedScenario()
            }
        }
        .alert("Ошибка", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Неизвестная ошибка")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BMW LIGHT STUDIO")
                .font(.system(size: 10, weight: .bold))
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Мои сценарии")
                .font(.system(size: 26, weight: .bold))

            Text("Сохранённые световые последовательности")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Text("OFFLINE LIBRARY")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundStyle(.orange)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Playback

    private var playbackControls: some View {
        VStack(alignment: .leading, spacing: 13) {
            sectionTitle("ВОСПРОИЗВЕДЕНИЕ")

            HStack {
                Text("Повторы")
                    .font(.system(size: 13))

                Spacer()

                Button {
                    repeatCount = max(1, repeatCount - 1)
                } label: {
                    Image(systemName: "minus.circle")
                }

                Text("\(repeatCount)")
                    .font(.system(size: 14, weight: .bold))
                    .frame(minWidth: 24)

                Button {
                    repeatCount = min(20, repeatCount + 1)
                } label: {
                    Image(systemName: "plus.circle")
                }
            }
            .foregroundStyle(.primary)

            if let engine {
                VStack(alignment: .leading, spacing: 5) {
                    Text(engine.status)
                        .font(.system(size: 13, weight: .semibold))

                    if engine.isPlaying {
                        Text("Шаг \(engine.currentStep) · Цикл \(engine.completedCycles + 1)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Button {
                engine?.stop()
            } label: {
                Label("ОСТАНОВИТЬ", systemImage: "stop.fill")
                    .font(.system(size: 11, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Color.red.opacity(0.12))
                    .foregroundStyle(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(engine?.isPlaying != true)
        }
        .padding(15)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Scenarios

    private var scenarioList: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                sectionTitle("СОХРАНЁННЫЕ ШОУ")

                Spacer()

                Text("\(library.scenarios.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if library.scenarios.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 25))
                        .foregroundStyle(.secondary)

                    Text("Библиотека пуста")
                        .font(.system(size: 14, weight: .semibold))

                    Text("Создай сценарий в редакторе и сохрани его.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(25)
                .background(Color.secondary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(library.scenarios) { scenario in
                    scenarioCard(scenario)
                }
            }
        }
    }

    private func scenarioCard(
        _ scenario: BMWLightShowSavedScenario
    ) -> some View {

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(scenario.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)

                    Text("\(scenario.steps.count) шагов")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button {
                        selectedScenarioID = scenario.id
                        renameText = scenario.name
                        showRenameAlert = true
                    } label: {
                        Label("Переименовать", systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        deleteScenario(scenario.id)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(8)
                }
            }

            HStack(spacing: 9) {
                Image(systemName: "list.number")
                    .foregroundStyle(.secondary)

                Text("\(scenario.steps.count) последовательных действий")
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    playScenario(scenario.id)
                } label: {
                    Label("ЗАПУСК", systemImage: "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.green.opacity(0.13))
                        .foregroundStyle(.green)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(engine?.isPlaying == true)
            }
            .font(.system(size: 11))
        }
        .padding(14)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Actions

    private func playScenario(_ id: UUID) {
        guard let preset = library.loadScenario(id: id),
              let engine else {
            errorMessage = "Не удалось загрузить сценарий."
            showError = true
            return
        }

        engine.play(
            preset,
            repeatCount: repeatCount
        )
    }

    private func deleteScenario(_ id: UUID) {
        if selectedScenarioID == id {
            engine?.stop()
        }

        library.delete(id: id)
    }

    private func renameSelectedScenario() {
        guard let id = selectedScenarioID else { return }

        do {
            try library.rename(
                id: id,
                newName: renameText
            )
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    // MARK: - Log

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("ЖУРНАЛ")

            ForEach(
                Array(lightController.log.prefix(8).enumerated()),
                id: \.offset
            ) { _, entry in
                Text(entry)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold))
            .tracking(1.3)
            .foregroundStyle(.secondary)
    }
}
