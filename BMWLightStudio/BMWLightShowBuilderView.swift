
import SwiftUI

struct BMWLightShowBuilderView: View {

    @StateObject private var lightController = BMWVirtualLightController()
    @StateObject private var library = BMWLightShowLibrary()

    @State private var steps: [BMWLightShowStep] = []
    @State private var selectedLights: Set<BMWLightElement> = []
    @State private var duration: Double = 200
    @State private var repeatCount = 1

    @State private var engine: BMWLightShowEngine?

    @State private var showSaveAlert = false
    @State private var scenarioName = ""
    @State private var errorMessage: String?
    @State private var showError = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                header
                lightSelection
                durationSection
                addStepButton
                stepsSection
                saveSection
                librarySection
                playbackSection
                logSection
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("Редактор шоу")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if engine == nil {
                engine = BMWLightShowEngine(
                    lightController: lightController
                )
            }
        }
        .onDisappear {
            engine?.stop()
        }
        .alert("Сохранить сценарий", isPresented: $showSaveAlert) {
            TextField("Название шоу", text: $scenarioName)

            Button("Отмена", role: .cancel) {
                scenarioName = ""
            }

            Button("Сохранить") {
                saveScenario()
            }
        } message: {
            Text("Введи название своего светового шоу.")
        }
        .alert("Ошибка", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Неизвестная ошибка")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("BMW LIGHT STUDIO")
                .font(.system(size: 10, weight: .bold))
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Создай своё шоу")
                .font(.system(size: 25, weight: .bold))

            Text("Собери последовательность световых эффектов.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Text("РЕЖИМ ЭМУЛЯЦИИ")
                .font(.system(size: 10, weight: .bold))
                .tracking(1)
                .foregroundStyle(.orange)
                .padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Light selection

    private var lightSelection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("СВЕТОВЫЕ ЭЛЕМЕНТЫ")

            ForEach(BMWLightElement.allCases) { element in
                Button {
                    if selectedLights.contains(element) {
                        selectedLights.remove(element)
                    } else {
                        selectedLights.insert(element)
                    }
                } label: {
                    HStack {
                        Text(element.title)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName:
                            selectedLights.contains(element)
                            ? "checkmark.circle.fill"
                            : "circle"
                        )
                        .foregroundStyle(
                            selectedLights.contains(element)
                            ? .green
                            : .secondary
                        )
                    }
                    .padding(13)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Duration

    private var durationSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("ДЛИТЕЛЬНОСТЬ ШАГА")

                Spacer()

                Text("\(Int(duration)) мс")
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
            }

            Slider(
                value: $duration,
                in: 50...2000,
                step: 50
            )

            HStack {
                Text("50 мс")
                Spacer()
                Text("2000 мс")
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Add step

    private var addStepButton: some View {
        Button {
            let step = BMWLightShowStep(
                enabledLights: selectedLights,
                durationMilliseconds: UInt64(duration)
            )

            steps.append(step)
            selectedLights = []
        } label: {
            HStack {
                Image(systemName: "plus")
                Text("ДОБАВИТЬ ШАГ")
            }
            .font(.system(size: 12, weight: .bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color.primary)
            .foregroundStyle(Color(uiColor: .systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Steps

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("ПОСЛЕДОВАТЕЛЬНОСТЬ")

                Spacer()

                Text("\(steps.count) шагов")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if steps.isEmpty {
                Text("Добавь первый шаг сценария")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(25)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    HStack(spacing: 12) {
                        Text(String(format: "%02d", index + 1))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 25)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(
                                step.enabledLights.isEmpty
                                ? "Все элементы выключены"
                                : step.enabledLights
                                    .map(\.title)
                                    .sorted()
                                    .joined(separator: ", ")
                            )
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)

                            Text("\(step.durationMilliseconds) мс")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            steps.remove(at: index)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(13)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            Button("Очистить сценарий") {
                engine?.stop()
                steps.removeAll()
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.red)
            .disabled(steps.isEmpty)
        }
    }

    // MARK: - Save

    private var saveSection: some View {
        Button {
            guard !steps.isEmpty else {
                errorMessage = "Сначала добавь хотя бы один шаг."
                showError = true
                return
            }

            scenarioName = ""
            showSaveAlert = true
        } label: {
            HStack {
                Image(systemName: "square.and.arrow.down")
                Text("СОХРАНИТЬ ШОУ")
            }
            .font(.system(size: 12, weight: .bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Color.blue.opacity(0.12))
            .foregroundStyle(.blue)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func saveScenario() {
        do {
            try library.save(
                name: scenarioName,
                steps: steps
            )
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    // MARK: - Saved library

    private var librarySection: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                sectionTitle("МОЯ БИБЛИОТЕКА")

                Spacer()

                Text("\(library.scenarios.count) шоу")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            if library.scenarios.isEmpty {
                Text("Сохранённых сценариев пока нет")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(20)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(library.scenarios) { scenario in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(scenario.name)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)

                            Text("\(scenario.steps.count) шагов")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            loadScenario(scenario.id)
                        } label: {
                            Image(systemName: "arrow.down.to.line")
                                .foregroundStyle(.blue)
                        }
                        .buttonStyle(.plain)

                        Button {
                            library.delete(id: scenario.id)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(13)
                    .background(Color.secondary.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func loadScenario(_ id: UUID) {
        guard let preset = library.loadScenario(id: id) else {
            errorMessage = "Не удалось загрузить сценарий."
            showError = true
            return
        }

        engine?.stop()
        steps = preset.steps
        selectedLights = []
        duration = 200
    }

    // MARK: - Playback

    private var playbackSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("ВОСПРОИЗВЕДЕНИЕ")

            HStack {
                Text("Количество повторов")
                    .font(.system(size: 13))

                Spacer()

                Button {
                    repeatCount = max(1, repeatCount - 1)
                } label: {
                    Image(systemName: "minus.circle")
                }

                Text("\(repeatCount)")
                    .font(.system(size: 14, weight: .bold))
                    .frame(minWidth: 25)

                Button {
                    repeatCount = min(20, repeatCount + 1)
                } label: {
                    Image(systemName: "plus.circle")
                }
            }
            .foregroundStyle(.primary)

            if let engine {
                VStack(alignment: .leading, spacing: 6) {
                    Text(engine.status)
                        .font(.system(size: 12, weight: .semibold))

                    if engine.isPlaying {
                        Text("Шаг \(engine.currentStep) из \(steps.count) · Цикл \(engine.completedCycles + 1)")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    guard let engine, !steps.isEmpty else { return }

                    let customPreset = BMWLightShowPreset(
                        name: "Custom Show",
                        steps: steps
                    )

                    engine.play(
                        customPreset,
                        repeatCount: repeatCount
                    )
                } label: {
                    Label("ЗАПУСТИТЬ", systemImage: "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.green.opacity(0.15))
                        .foregroundStyle(.green)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(steps.isEmpty || engine?.isPlaying == true)

                Button {
                    engine?.stop()
                } label: {
                    Label("СТОП", systemImage: "stop.fill")
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.red.opacity(0.12))
                        .foregroundStyle(.red)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .disabled(engine?.isPlaying != true)
            }
        }
    }

    // MARK: - Log

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("ЖУРНАЛ СВЕТА")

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
