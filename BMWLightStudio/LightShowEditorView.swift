
import SwiftUI

// MARK: - Editor step

private struct BMWLightEditorStep: Identifiable {
    let id = UUID()
    var enabledLights: Set<BMWLightElement>
    var durationMilliseconds: UInt64

    init(
        element: BMWLightElement,
        durationMilliseconds: UInt64 = 500
    ) {
        self.enabledLights = [element]
        self.durationMilliseconds = durationMilliseconds
    }

    init(from step: BMWLightShowStep) {
        self.enabledLights = step.enabledLights
        self.durationMilliseconds = step.durationMilliseconds
    }

    var title: String {
        enabledLights
            .sorted { $0.rawValue < $1.rawValue }
            .map(\.title)
            .joined(separator: " + ")
    }

    var symbol: String {
        guard let element = enabledLights.sorted(
            by: { $0.rawValue < $1.rawValue }
        ).first else {
            return "light.beacon.max"
        }

        switch element {
        case .angelEyes:
            return "circle.circle"
        case .lowBeam:
            return "light.lowbeam"
        case .highBeam, .daytimeRunningLights, .headlightFlash:
            return "light.highbeam"
        case .frontPositionLights, .rearPositionLights, .licensePlateLight:
            return "lightbulb"
        case .leftTurnSignal, .rightTurnSignal, .rearLeftTurnSignal, .rearRightTurnSignal,
             .hazardLights, .rearHazardLights:
            return "arrow.left.arrow.right"
        case .fogLights, .rearFogLight:
            return "light.fog"
        case .corneringLights:
            return "arrow.turn.up.left"
        case .brakeLights, .thirdBrakeLight, .brakeForceDisplay:
            return "stoplight"
        case .reverseLights:
            return "arrow.down"
        }
    }

    func makeStep() -> BMWLightShowStep {
        BMWLightShowStep(
            enabledLights: enabledLights,
            durationMilliseconds: durationMilliseconds
        )
    }
}

// MARK: - Editor speed

private enum BMWLightEditorSpeed: String, CaseIterable, Identifiable {
    case slow = "Медленная"
    case medium = "Средняя"
    case fast = "Быстрая"

    var id: String { rawValue }

    var durationMilliseconds: UInt64 {
        switch self {
        case .slow: return 1000
        case .medium: return 500
        case .fast: return 200
        }
    }

    var durationNanoseconds: UInt64 {
        durationMilliseconds * 1_000_000
    }
}

// MARK: - Light show editor

@MainActor
struct LightShowEditorView: View {

    @StateObject private var library = BMWLightShowLibrary()

    @State private var steps: [BMWLightEditorStep] = [
        BMWLightEditorStep(element: .angelEyes),
        BMWLightEditorStep(element: .lowBeam),
        BMWLightEditorStep(element: .fogLights),
        BMWLightEditorStep(element: .leftTurnSignal),
        BMWLightEditorStep(element: .rightTurnSignal)
    ]

    @State private var speed: BMWLightEditorSpeed = .medium
    @State private var repeats = true

    @State private var isPlaying = false
    @State private var activeStepID: UUID?
    @State private var playbackTask: Task<Void, Never>?

    @State private var scenarioName = ""
    @State private var showSaveAlert = false
    @State private var scenarioPendingDeletion: UUID?
    @State private var showDeleteScenarioConfirmation = false
    @State private var errorMessage: String?
    @State private var showError = false

    private var activeStep: BMWLightEditorStep? {
        steps.first { $0.id == activeStepID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                previewCard
                sequenceSection
                settingsSection
                savedScenariosSection
                saveButton
                playbackButton

                Text("Режим редактора: команды FRM1 пока не отправляются")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .background(Color.black)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            library.reload()
        }
        .onDisappear {
            stopPlayback()
        }
        .alert("Сохранить сценарий", isPresented: $showSaveAlert) {
            TextField("Название сценария", text: $scenarioName)

            Button("Отмена", role: .cancel) {}

            Button("Сохранить") {
                saveScenario()
            }
        }
        .alert("Ошибка", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Неизвестная ошибка")
        }
        .confirmationDialog(
            "Удалить сохранённый сценарий?",
            isPresented: $showDeleteScenarioConfirmation,
            titleVisibility: .visible
        ) {
            Button("Удалить", role: .destructive) {
                if let id = scenarioPendingDeletion {
                    library.delete(id: id)
                }
                scenarioPendingDeletion = nil
            }
            Button("Отмена", role: .cancel) {
                scenarioPendingDeletion = nil
            }
        } message: {
            Text("Сценарий будет удалён из памяти приложения.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("BMW LIGHT STUDIO")
                .font(.caption)
                .tracking(3)
                .foregroundStyle(.gray)

            Text("Редактор сценариев")
                .font(.largeTitle.bold())

            Text("Создай собственную последовательность освещения")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Preview

    private var previewCard: some View {
        VStack(spacing: 14) {
            Image(systemName: activeStep?.symbol ?? "light.beacon.max")
                .font(.system(size: 48))
                .foregroundStyle(activeStep == nil ? .gray : .orange)

            Text(activeStep?.title ?? "Сценарий готов")
                .font(.headline)

            Text(isPlaying ? "ВОСПРОИЗВЕДЕНИЕ" : "ОЖИДАНИЕ")
                .font(.caption2)
                .tracking(2)
                .foregroundStyle(isPlaying ? .orange : .secondary)

            Text("\(steps.count) ШАГОВ")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(25)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Sequence

    private var sequenceSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ПОСЛЕДОВАТЕЛЬНОСТЬ")
                    .font(.caption.bold())
                    .tracking(1.5)

                Spacer()

                Text("\(steps.count) / 20")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                stepRow(step, index: index)
            }

            Menu {
                ForEach(BMWLightElement.allCases) { element in
                    Button {
                        addStep(element)
                    } label: {
                        Label(element.title, systemImage: symbol(for: element))
                    }
                }
            } label: {
                Label("Добавить шаг", systemImage: "plus")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(15)
                    .background(Color.white.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(steps.count >= 20 || isPlaying)
        }
    }

    private func stepRow(
        _ step: BMWLightEditorStep,
        index: Int
    ) -> some View {
        HStack(spacing: 12) {
            Text(String(format: "%02d", index + 1))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.gray)
                .frame(width: 25)

            Image(systemName: step.symbol)
                .font(.system(size: 19))
                .foregroundStyle(activeStepID == step.id ? .orange : .white)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .font(.subheadline)
                    .lineLimit(2)

                Menu {
                    ForEach([100, 150, 200, 300, 500, 750, 1000, 1500, 2000], id: \.self) { duration in
                        Button("\(duration) мс") {
                            setDuration(duration, for: step)
                        }
                    }
                } label: {
                    Text("\(step.durationMilliseconds) мс · изменить")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .disabled(isPlaying)
            }

            Menu {
                ForEach(BMWLightElement.allCases) { element in
                    Button {
                        toggleElement(element, in: step)
                    } label: {
                        Label(
                            element.title,
                            systemImage: step.enabledLights.contains(element)
                                ? "checkmark.circle.fill"
                                : "circle"
                        )
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .foregroundStyle(.orange)
                    .frame(width: 28, height: 32)
            }
            .disabled(isPlaying)

            Spacer(minLength: 4)

            Button {
                moveStep(step, offset: -1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(index == 0 || isPlaying)

            Button {
                moveStep(step, offset: 1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .disabled(index == steps.count - 1 || isPlaying)

            Button {
                removeStep(step)
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .disabled(isPlaying)
        }
        .font(.subheadline)
        .padding(13)
        .background(
            activeStepID == step.id
                ? Color.orange.opacity(0.15)
                : Color.white.opacity(0.06)
        )
        .clipShape(RoundedRectangle(cornerRadius: 13))
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("НАСТРОЙКИ")
                .font(.caption.bold())
                .tracking(1.5)

            VStack(alignment: .leading, spacing: 10) {
                Text("Длительность новых шагов")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Длительность новых шагов", selection: $speed) {
                    ForEach(BMWLightEditorSpeed.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(isPlaying)

                Text("Для уже добавленных шагов длительность меняется отдельно в их строке.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Toggle("Повторять сценарий", isOn: $repeats)
                .tint(.orange)
                .disabled(isPlaying)
        }
        .padding(17)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Saved scenarios

    private var savedScenariosSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("СОХРАНЁННЫЕ СЦЕНАРИИ")
                    .font(.caption.bold())
                    .tracking(1.2)

                Spacer()

                Text("\(library.scenarios.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if library.scenarios.isEmpty {
                Text("Сохранённых сценариев пока нет")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(library.scenarios) { scenario in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(scenario.name)
                                .font(.subheadline.bold())

                            Text("\(scenario.steps.count) шагов")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            loadScenario(scenario.id)
                        } label: {
                            Label("Загрузить", systemImage: "arrow.down.to.line")
                                .font(.caption.bold())
                                .foregroundStyle(.orange)
                        }
                        .disabled(isPlaying)

                        Button(role: .destructive) {
                            scenarioPendingDeletion = scenario.id
                            showDeleteScenarioConfirmation = true
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption.bold())
                        }
                        .disabled(isPlaying)
                    }
                    .padding(13)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // MARK: - Save button

    private var saveButton: some View {
        Button {
            scenarioName = ""
            showSaveAlert = true
        } label: {
            Label("СОХРАНИТЬ СЦЕНАРИЙ", systemImage: "square.and.arrow.down")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.orange.opacity(0.2))
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .disabled(steps.isEmpty || isPlaying)
    }

    // MARK: - Playback button

    private var playbackButton: some View {
        Button {
            if isPlaying {
                stopPlayback()
            } else {
                startPlayback()
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")

                Text(isPlaying ? "ОСТАНОВИТЬ" : "ЗАПУСТИТЬ СЦЕНАРИЙ")
                    .font(.headline)
                    .tracking(1)
            }
            .foregroundStyle(isPlaying ? .white : .black)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background(isPlaying ? Color.red : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .disabled(steps.isEmpty)
    }

    // MARK: - Step management

    private func addStep(_ element: BMWLightElement) {
        guard steps.count < 20, !isPlaying else { return }

        steps.append(
            BMWLightEditorStep(
                element: element,
                durationMilliseconds: speed.durationMilliseconds
            )
        )
    }

    private func setDuration(
        _ milliseconds: Int,
        for step: BMWLightEditorStep
    ) {
        guard !isPlaying,
              let index = steps.firstIndex(where: { $0.id == step.id }) else {
            return
        }
        steps[index].durationMilliseconds = UInt64(milliseconds)
    }

    private func toggleElement(
        _ element: BMWLightElement,
        in step: BMWLightEditorStep
    ) {
        guard !isPlaying,
              let index = steps.firstIndex(where: { $0.id == step.id }) else {
            return
        }

        if steps[index].enabledLights.contains(element) {
            steps[index].enabledLights.remove(element)
        } else {
            steps[index].enabledLights.insert(element)
        }
    }

    private func removeStep(_ step: BMWLightEditorStep) {
        guard !isPlaying else { return }
        steps.removeAll { $0.id == step.id }
    }

    private func moveStep(
        _ step: BMWLightEditorStep,
        offset: Int
    ) {
        guard !isPlaying,
              let index = steps.firstIndex(where: { $0.id == step.id })
        else {
            return
        }

        let newIndex = index + offset

        guard steps.indices.contains(newIndex) else { return }

        steps.swapAt(index, newIndex)
    }

    // MARK: - Save and load

    private func saveScenario() {
        do {
            let savedSteps = steps.map { step in
                step.makeStep()
            }

            try library.save(
                name: scenarioName,
                steps: savedSteps
            )

            scenarioName = ""
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    private func loadScenario(_ id: UUID) {
        guard let preset = library.loadScenario(id: id) else {
            errorMessage = "Не удалось загрузить сценарий."
            showError = true
            return
        }

        stopPlayback()

        steps = preset.steps.map {
            BMWLightEditorStep(from: $0)
        }

        if steps.isEmpty {
            errorMessage = "В сохранённом сценарии нет шагов."
            showError = true
        }
    }

    // MARK: - Playback engine

    private func startPlayback() {
        guard !steps.isEmpty, !isPlaying else { return }

        isPlaying = true

        let sequence = steps
        let shouldRepeat = repeats

        playbackTask = Task { @MainActor in
            repeat {
                for step in sequence {
                    if Task.isCancelled { return }

                    activeStepID = step.id

                    do {
                        try await Task.sleep(
                            nanoseconds: step.durationMilliseconds * 1_000_000
                        )
                    } catch {
                        return
                    }
                }
            } while shouldRepeat && !Task.isCancelled

            if !Task.isCancelled {
                isPlaying = false
                activeStepID = nil
                playbackTask = nil
            }
        }
    }

    private func stopPlayback() {
        playbackTask?.cancel()
        playbackTask = nil
        isPlaying = false
        activeStepID = nil
    }

    // MARK: - Light symbols

    private func symbol(for element: BMWLightElement) -> String {
        switch element {
        case .angelEyes:
            return "circle.circle"
        case .lowBeam:
            return "light.lowbeam"
        case .highBeam, .daytimeRunningLights, .headlightFlash:
            return "light.highbeam"
        case .frontPositionLights, .rearPositionLights, .licensePlateLight:
            return "lightbulb"
        case .leftTurnSignal, .rightTurnSignal, .rearLeftTurnSignal, .rearRightTurnSignal,
             .hazardLights, .rearHazardLights:
            return "arrow.left.arrow.right"
        case .fogLights, .rearFogLight:
            return "light.fog"
        case .corneringLights:
            return "arrow.turn.up.left"
        case .brakeLights, .thirdBrakeLight, .brakeForceDisplay:
            return "stoplight"
        case .reverseLights:
            return "arrow.down"
        }
    }
}
