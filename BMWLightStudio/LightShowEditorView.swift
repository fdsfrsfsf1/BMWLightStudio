import SwiftUI

// MARK: - Элементы освещения

enum LightElement: String, CaseIterable, Identifiable {
    case leftAngel = "Левое ангельское кольцо"
    case rightAngel = "Правое ангельское кольцо"
    case leftFog = "Левая туманка"
    case rightFog = "Правая туманка"
    case leftTurn = "Левый поворотник"
    case rightTurn = "Правый поворотник"
    case lowBeam = "Ближний свет"
    case highBeam = "Дальний свет"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .leftAngel, .rightAngel:
            return "circle.circle"
        case .leftFog, .rightFog:
            return "light.fog"
        case .leftTurn, .rightTurn:
            return "arrow.left.arrow.right"
        case .lowBeam:
            return "light.lowbeam"
        case .highBeam:
            return "light.highbeam"
        }
    }
}

// MARK: - Скорость

enum LightShowSpeed: String, CaseIterable, Identifiable {
    case slow = "Медленная"
    case medium = "Средняя"
    case fast = "Быстрая"

    var id: String { rawValue }

    var duration: UInt64 {
        switch self {
        case .slow: return 1_000_000_000
        case .medium: return 500_000_000
        case .fast: return 200_000_000
        }
    }
}

// MARK: - Шаг сценария

struct LightShowStep: Identifiable {
    let id = UUID()
    var element: LightElement
}

// MARK: - Редактор сценариев

struct LightShowEditorView: View {

    @State private var steps: [LightShowStep] = [
        LightShowStep(element: .leftAngel),
        LightShowStep(element: .rightAngel),
        LightShowStep(element: .leftFog),
        LightShowStep(element: .rightFog),
        LightShowStep(element: .leftTurn),
        LightShowStep(element: .rightTurn)
    ]

    @State private var speed: LightShowSpeed = .medium
    @State private var repeats = true
    @State private var isPlaying = false
    @State private var activeStepID: UUID?
    @State private var playbackTask: Task<Void, Never>?

    private var activeStep: LightShowStep? {
        steps.first { $0.id == activeStepID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                header

                previewCard

                sequenceSection

                settingsSection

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
        .onDisappear {
            stopPlayback()
        }
    }

    // MARK: - Заголовок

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

    // MARK: - Предпросмотр

    private var previewCard: some View {
        VStack(spacing: 14) {
            Image(systemName: activeStep?.element.symbol ?? "light.beacon.max")
                .font(.system(size: 48))
                .foregroundStyle(activeStep == nil ? .gray : .orange)

            Text(activeStep?.element.rawValue ?? "Сценарий готов")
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

    // MARK: - Последовательность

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
                ForEach(LightElement.allCases) { element in
                    Button {
                        addStep(element)
                    } label: {
                        Label(element.rawValue, systemImage: element.symbol)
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
            .disabled(steps.count >= 20)
        }
    }

    private func stepRow(_ step: LightShowStep, index: Int) -> some View {
        HStack(spacing: 12) {
            Text(String(format: "%02d", index + 1))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.gray)
                .frame(width: 25)

            Image(systemName: step.element.symbol)
                .font(.system(size: 19))
                .foregroundStyle(activeStepID == step.id ? .orange : .white)
                .frame(width: 28)

            Text(step.element.rawValue)
                .font(.subheadline)
                .lineLimit(1)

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

    // MARK: - Настройки

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("НАСТРОЙКИ")
                .font(.caption.bold())
                .tracking(1.5)

            VStack(alignment: .leading, spacing: 10) {
                Text("Скорость")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Picker("Скорость", selection: $speed) {
                    ForEach(LightShowSpeed.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(isPlaying)
            }

            Toggle("Повторять сценарий", isOn: $repeats)
                .tint(.orange)
                .disabled(isPlaying)
        }
        .padding(17)
            .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Запуск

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

    // MARK: - Управление шагами

    private func addStep(_ element: LightElement) {
        guard steps.count < 20, !isPlaying else { return }
        steps.append(LightShowStep(element: element))
    }

    private func removeStep(_ step: LightShowStep) {
        guard !isPlaying else { return }
        steps.removeAll { $0.id == step.id }
    }

    private func moveStep(_ step: LightShowStep, offset: Int) {
        guard !isPlaying,
              let index = steps.firstIndex(where: { $0.id == step.id })
        else { return }

        let newIndex = index + offset

        guard steps.indices.contains(newIndex) else { return }

        steps.swapAt(index, newIndex)
    }

    // MARK: - Движок сценария

    private func startPlayback() {
        guard !steps.isEmpty, !isPlaying else { return }

        isPlaying = true

        let sequence = steps
        let delay = speed.duration
        let shouldRepeat = repeats

        playbackTask = Task {
            repeat {
                for step in sequence {
                    if Task.isCancelled { return }

                    await MainActor.run {
                        activeStepID = step.id
                    }

                    try? await Task.sleep(nanoseconds: delay)

                    if Task.isCancelled { return }
                }
            } while shouldRepeat && !Task.isCancelled

            await MainActor.run {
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
}
// MARK: - Сохранение сценария

private func saveScenario() {
    let scenario = SavedLightShow(
        steps: steps,
        speed: speed,
        repeats: repeats
    )

    do {
        let data = try JSONEncoder().encode(scenario)
        UserDefaults.standard.set(data, forKey: saveKey)
        saveStatus = "Сценарий сохранён"
    } catch {
        saveStatus = "Ошибка сохранения"
    }
}

private func loadScenario() {
    guard let data = UserDefaults.standard.data(forKey: saveKey) else {
        saveScenario()
        return
    }

    do {
        let scenario = try JSONDecoder().decode(
            SavedLightShow.self,
            from: data
        )

        steps = scenario.steps
        speed = scenario.speed
        repeats = scenario.repeats

        saveStatus = "Сценарий загружен"
    } catch {
        saveStatus = "Не удалось загрузить сценарий"
    }
}
