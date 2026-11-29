
import SwiftUI

struct HomeView: View {
    @StateObject private var bluetooth = BluetoothManager()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    headerView

                    ConnectionCard(bluetooth: bluetooth)

                    NavigationLink {
                        BMWProtocolAssessmentView(manager: bluetooth)
                    } label: {
                        MenuTile(
                            title: "Диагностика подключения",
                            detail: "Bluetooth · OBD · FRM1",
                            symbol: "waveform.path.ecg"
                        )
                    }

                    menuView

                    footerView
                }
                .padding(20)
            }
            .background(AppColors.background)
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(.white)
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("BMW LIGHT")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .tracking(3)
                .foregroundStyle(.secondary)

            Text("Light Studio")
                .font(.system(size: 34, weight: .bold, design: .rounded))

            Text("E90 · 2006 · FRM1")
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    private var menuView: some View {
        VStack(spacing: 12) {
            NavigationLink {
                BMWLightStudioHubView()
            } label: {
                MenuTile(
                    title: "BMW Light Studio",
                    detail: "Управление · Сценарии · Мои шоу",
                    symbol: "car.side"
                )
            }

            NavigationLink {
                LightListView(
                    title: "Передняя оптика",
                    items: LightCatalog.front
                )
            } label: {
                MenuTile(
                    title: "Передняя оптика",
                    detail: "Световые функции передней части",
                    symbol: "light.beacon.max.fill"
                )
            }

            NavigationLink {
                LightListView(
                    title: "Задняя оптика",
                    items: LightCatalog.rear
                )
            } label: {
                MenuTile(
                    title: "Задняя оптика",
                    detail: "Световые функции задней части",
                    symbol: "car.rear.waves.up"
                )
            }

            NavigationLink {
                StrobeView()
            } label: {
                MenuTile(
                    title: "Strobe",
                    detail: "Режим световых вспышек",
                    symbol: "light.beacon.max"
                )
            }

            NavigationLink {
                LightShowEditorView()
            } label: {
                MenuTile(
                    title: "Редактор сценариев",
                    detail: "Создание последовательностей",
                    symbol: "slider.horizontal.3"
                )
            }
        }
    }

    private var footerView: some View {
        VStack(spacing: 6) {
            Text("BMW LIGHT STUDIO")
                .font(.caption.weight(.bold))
                .tracking(1.5)

            Text("Реальное управление FRM1 пока не подключено")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }
}

// MARK: - Colors

private enum AppColors {
    static let background = Color(
        red: 0.035,
        green: 0.04,
        blue: 0.05
    )
}

// MARK: - Connection Card

struct ConnectionCard: View {
    @ObservedObject var bluetooth: BluetoothManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ConnectionHeader(bluetooth: bluetooth)

            Text(bluetooth.adapterName)
                .font(.system(size: 17, weight: .semibold))

            Text(bluetooth.stateText)
                .font(.footnote)
                .foregroundStyle(.secondary)

            ConnectionButtons(bluetooth: bluetooth)

            if !bluetooth.discoveredNames.isEmpty {
                DiscoveredDevicesView(names: bluetooth.discoveredNames)
            }

            if !bluetooth.gattDetails.isEmpty {
                GATTDetailsView(lines: bluetooth.gattDetails)
            }

            if bluetooth.isConnected {
                OBDPanel(bluetooth: bluetooth)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.08))
        }
    }
}

private struct ConnectionHeader: View {
    @ObservedObject var bluetooth: BluetoothManager

    var body: some View {
        HStack {
            Circle()
                .fill(bluetooth.isConnected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)

            Text(bluetooth.isConnected ? "АДАПТЕР ПОДКЛЮЧЁН" : "ПОДКЛЮЧЕНИЕ")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.5)

            Spacer()

            Image(systemName: "wave.3.right")
                .foregroundStyle(.secondary)
        }
    }
}

private struct ConnectionButtons: View {
    @ObservedObject var bluetooth: BluetoothManager

    var body: some View {
        HStack(spacing: 10) {
            Button("Найти адаптер") {
                bluetooth.scan()
            }
            .buttonStyle(.borderedProminent)

            Button(bluetooth.isConnected ? "Отключить" : "Подключить vLinker") {
                if bluetooth.isConnected {
                    bluetooth.disconnect()
                } else {
                    bluetooth.connectFirstVLinker()
                }
            }
            .buttonStyle(.bordered)
            .disabled(!bluetooth.isConnected && bluetooth.discoveredNames.isEmpty)
        }
    }
}

private struct DiscoveredDevicesView: View {
    let names: [String]

    var body: some View {
        Text("Найдено: " + names.joined(separator: ", "))
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}

private struct GATTDetailsView: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("BLE / GATT")
                .font(.caption.weight(.bold))
                .tracking(1)
                .foregroundStyle(.secondary)

            ForEach(Array(lines.enumerated()), id: \.offset) { entry in
                Text(entry.element)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(.top, 4)
    }
}

private struct OBDPanel: View {
    @ObservedObject var bluetooth: BluetoothManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("OBD / ELM327")
                .font(.caption.weight(.bold))
                .tracking(1)
                .foregroundStyle(.secondary)

            Text(bluetooth.obdReady ? "Канал 18F0 готов" : "Ожидание OBD-канала…")
                .font(.footnote)
                .foregroundStyle(bluetooth.obdReady ? Color.green : Color.secondary)

            Button("Проверить адаптер") {
                bluetooth.identifyOBDAdapter()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!bluetooth.obdReady)

            Text("Проверяется ответ адаптера. Команды управления блоками автомобиля не отправляются.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            ForEach(Array(bluetooth.obdLog.enumerated()), id: \.offset) { entry in
                Text(entry.element)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - Menu Tile

struct MenuTile: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium))
                .frame(width: 42, height: 42)
                .background(
                    Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 12)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)

                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(
            Color.white.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }
}

// MARK: - Light List

struct LightListView: View {
    let title: String
    let items: [LightFunction]

    @State private var enabledIDs: Set<String> = []

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    LightFunctionRow(
                        item: item,
                        enabledIDs: $enabledIDs
                    )
                }
            } footer: {
                Text("Демонстрационные переключатели. Они не отправляют команды в автомобиль.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppColors.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LightFunctionRow: View {
    let item: LightFunction
    @Binding var enabledIDs: Set<String>

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body.weight(.medium))

                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle(
                "",
                isOn: Binding(
                    get: {
                        enabledIDs.contains(item.id)
                    },
                    set: { value in
                        if value {
                            enabledIDs.insert(item.id)
                        } else {
                            enabledIDs.remove(item.id)
                        }
                    }
                )
            )
            .labelsHidden()
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Placeholder

struct PlaceholderView: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.circle")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)

            Text(title)
                .font(.title2.bold())

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Text("В разработке")
                .font(.caption.weight(.semibold))
                .tracking(1.2)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.08), in: Capsule())
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColors.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Strobe View

struct StrobeView: View {
    @State private var isHolding = false

    var body: some View {
        VStack(spacing: 35) {
            Spacer()

            Image(systemName: "light.beacon.max.fill")
                .font(.system(size: 75))
                .foregroundStyle(isHolding ? .orange : .gray)

            Text("FRONT STROBE")
                .font(.title.bold())

            Text("BMW E90 · FRM1")
                .foregroundStyle(.secondary)

            Text(isHolding ? "КНОПКА УДЕРЖИВАЕТСЯ" : "ГОТОВО")
                .font(.caption)
                .tracking(2)

            Text("УПРАВЛЕНИЕ ФАРАМИ ПОКА НЕ ПОДКЛЮЧЕНО")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Spacer()

            Text("УДЕРЖИВАЙ ДЛЯ ВСПЫШЕК")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 75)
                .background(.white)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .onLongPressGesture(
                    minimumDuration: 0,
                    pressing: { holding in
                        isHolding = holding
                    },
                    perform: {}
                )
        }
        .padding(25)
        .background(.black)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Light Show Models

enum LightElement: String, CaseIterable, Identifiable, Codable {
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

enum LightShowSpeed: String, CaseIterable, Identifiable, Codable {
    case slow = "Медленная"
    case medium = "Средняя"
    case fast = "Быстрая"

    var id: String { rawValue }

    var duration: UInt64 {
        switch self {
        case .slow:
            return 1_000_000_000
        case .medium:
            return 500_000_000
        case .fast:
            return 200_000_000
        }
    }
}

struct LightShowStep: Identifiable, Codable, Equatable {
    var id = UUID()
    var element: LightElement
}

struct SavedLightShow: Codable {
    var steps: [LightShowStep]
    var speed: LightShowSpeed
    var repeats: Bool
}

// MARK: - Light Show Editor

struct LightShowEditorView: View {
    @State private var steps: [LightShowStep] = [
        LightShowStep(element: .leftAngel),
        LightShowStep(element: .rightAngel),
        LightShowStep(element: .leftFog),
        LightShowStep(element: .rightFog),
        LightShowStep(element: .leftTurn),
        LightShowStep(element: .rightTurn)
    ]

    @State private var saveStatus = "Сценарий загружен"
    private let saveKey = "BMWLightStudio.SavedLightShow"

    @State private var speed: LightShowSpeed = .medium
    @State private var repeats = true
    @State private var isPlaying = false
    @State private var activeStepID: UUID?
    @State private var playbackTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("РЕДАКТОР СЦЕНАРИЕВ")
                    .font(.title.bold())

                Text("BMW E90 · FRM1")
                    .foregroundStyle(.secondary)

                VStack(spacing: 12) {
                    Image(systemName: "light.beacon.max.fill")
                        .font(.system(size: 45))
                        .foregroundStyle(.orange)

                    Text(activeElement?.rawValue ?? "Сценарий готов")
                        .font(.headline)

                    Text(isPlaying ? "ВОСПРОИЗВЕДЕНИЕ" : "ОЖИДАНИЕ")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(22)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 18))

                Text("ПОСЛЕДОВАТЕЛЬНОСТЬ")
                    .font(.caption.bold())
                    .tracking(1.5)

                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    HStack(spacing: 10) {
                        Text(String(format: "%02d", index + 1))
                            .foregroundStyle(.secondary)

                        Image(systemName: step.element.symbol)
                            .foregroundStyle(activeStepID == step.id ? .orange : .white)

                        Text(step.element.rawValue)
                            .font(.subheadline)

                        Spacer()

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
                            steps.removeAll { $0.id == step.id }
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .disabled(isPlaying)
                    }
                    .padding(13)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Menu {
                    ForEach(LightElement.allCases) { element in
                        Button(element.rawValue, systemImage: element.symbol) {
                            if steps.count < 20 {
                                steps.append(LightShowStep(element: element))
                            }
                        }
                    }
                } label: {
                    Label("Добавить шаг", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                        .padding(14)
                        .background(Color.white.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(isPlaying || steps.count >= 20)

                Divider()

                Text("СКОРОСТЬ")
                    .font(.caption.bold())

                Picker("Скорость", selection: $speed) {
                    ForEach(LightShowSpeed.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(isPlaying)

                Toggle("Повторять сценарий", isOn: $repeats)
                    .tint(.orange)
                    .disabled(isPlaying)

                Text(saveStatus)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Button {
                    if isPlaying {
                        stopPlayback()
                    } else {
                        startPlayback()
                    }
                } label: {
                    Label(
                        isPlaying ? "ОСТАНОВИТЬ" : "ЗАПУСТИТЬ СЦЕНАРИЙ",
                        systemImage: isPlaying ? "stop.fill" : "play.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .foregroundStyle(isPlaying ? .white : .black)
                    .background(isPlaying ? Color.red : Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                }
                .disabled(steps.isEmpty)

                Text("Пока работает только экранный предпросмотр. Управление FRM1 ещё не подключено.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
        }
        .background(Color.black)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadScenario()
        }
        .onChange(of: steps) { _ in
            saveScenario()
        }
        .onChange(of: speed) { _ in
            saveScenario()
        }
        .onChange(of: repeats) { _ in
            saveScenario()
        }
        .onDisappear {
            stopPlayback()
            saveScenario()
        }
    }

    private var activeElement: LightElement? {
        steps.first { $0.id == activeStepID }?.element
    }

    private func moveStep(_ step: LightShowStep, offset: Int) {
        guard let index = steps.firstIndex(where: { $0.id == step.id }) else {
            return
        }

        let newIndex = index + offset

        guard steps.indices.contains(newIndex) else {
            return
        }

        steps.swapAt(index, newIndex)
    }

    private func startPlayback() {
        guard !steps.isEmpty, !isPlaying else {
            return
        }

        isPlaying = true
        let sequence = steps
        let delay = speed.duration
        let shouldRepeat = repeats

        playbackTask = Task {
            repeat {
                for step in sequence {
                    if Task.isCancelled {
                        return
                    }

                    await MainActor.run {
                        activeStepID = step.id
                    }

                    try? await Task.sleep(nanoseconds: delay)

                    if Task.isCancelled {
                        return
                    }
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

    private func saveScenario() {
        let scenario = SavedLightShow(
            steps: steps,
            speed: speed,
            repeats: repeats
        )

        guard let data = try? JSONEncoder().encode(scenario) else {
            saveStatus = "Ошибка сохранения"
            return
        }

        UserDefaults.standard.set(data, forKey: saveKey)
        saveStatus = "Сценарий сохранён"
    }

    private func loadScenario() {
        guard let data = UserDefaults.standard.data(forKey: saveKey) else {
            saveScenario()
            return
        }

        guard let scenario = try? JSONDecoder().decode(
            SavedLightShow.self,
            from: data
        ) else {
            saveStatus = "Ошибка загрузки"
            return
        }

        steps = scenario.steps
        speed = scenario.speed
        repeats = scenario.repeats
        saveStatus = "Сценарий загружен"
    }
}

// MARK: - Protocol Assessment Screen

struct BMWProtocolAssessmentView: View {
    @ObservedObject var manager: BluetoothManager

    private var assessment: BMWProtocolAssessment {
        BMWProtocolAssessment.evaluate(
            log: manager.obdLog,
            isBluetoothConnected: manager.isConnected,
            isAdapterReady: manager.obdReady
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("ДИАГНОСТИКА")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(.secondary)

                Text("Состояние подключения")
                    .font(.title2.bold())

                Text(assessment.summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                statusRow(
                    title: "Bluetooth",
                    level: assessment.bluetooth,
                    details: manager.isConnected
                        ? "Соединение с адаптером установлено"
                        : "Соединение отсутствует"
                )

                statusRow(
                    title: "OBD-адаптер",
                    level: assessment.adapter,
                    details: assessment.adapterDetails
                )

                statusRow(
                    title: "OBD-диагностика",
                    level: assessment.obd,
                    details: assessment.obdDetails
                )

                statusRow(
                    title: "BMW FRM1",
                    level: assessment.frm,
                    details: assessment.frmDetails
                )

                Divider()

                Text("ЖУРНАЛ ОБМЕНА")
                    .font(.caption.bold())
                    .tracking(1.5)

                if manager.obdLog.isEmpty {
                    Text("Данных пока нет")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(manager.obdLog.enumerated()), id: \.offset) { entry in
                        Text(entry.element)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }

                Text("Наличие OBD-соединения не подтверждает связь с FRM1. Команды управления светом пока не отправляются.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(AppColors.background)
        .foregroundStyle(.white)
        .navigationTitle("Диагностика")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func statusRow(
        title: String,
        level: BMWEvidenceLevel,
        details: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconName(level))
                .font(.title3)
                .foregroundStyle(color(level))

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title)
                        .font(.headline)

                    Spacer()

                    Text(levelTitle(level))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color(level))
                }

                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(15)
        .background(
            Color.white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 15)
        )
    }

    private func iconName(_ level: BMWEvidenceLevel) -> String {
        switch level {
        case .unavailable:
            return "xmark.circle"
        case .detected:
            return "exclamationmark.circle"
        case .confirmed:
            return "checkmark.circle.fill"
        }
    }

    private func color(_ level: BMWEvidenceLevel) -> Color {
        switch level {
        case .unavailable:
            return .secondary
        case .detected:
            return .orange
        case .confirmed:
            return .green
        }
    }

    private func levelTitle(_ level: BMWEvidenceLevel) -> String {
        switch level {
        case .unavailable:
            return "Не подтверждено"
        case .detected:
            return "Обнаружено"
        case .confirmed:
            return "Подтверждено"
        }
    }
}

// MARK: - BMW Protocol Assessment Models

enum BMWEvidenceLevel: Equatable {
    case unavailable
    case detected
    case confirmed
}

struct BMWProtocolAssessment {

    let bluetooth: BMWEvidenceLevel
    let adapter: BMWEvidenceLevel
    let obd: BMWEvidenceLevel
    let frm: BMWEvidenceLevel

    let adapterDetails: String
    let obdDetails: String
    let frmDetails: String

    var summary: String {
        if frm == .confirmed {
            return "Связь с блоком FRM1 подтверждена."
        }

        if obd == .confirmed {
            return "OBD-обмен обнаружен. Связь с FRM1 пока не подтверждена."
        }

        if adapter == .confirmed {
            return "Адаптер отвечает. Проверка автомобильных блоков продолжается."
        }

        if bluetooth == .confirmed {
            return "Bluetooth подключён. Ожидание ответа адаптера."
        }

        return "Нет подтверждённого соединения."
    }

    static func evaluate(
        log: [String],
        isBluetoothConnected: Bool,
        isAdapterReady: Bool
    ) -> BMWProtocolAssessment {

        let text = log.joined(separator: "\n").uppercased()

        let bluetoothLevel: BMWEvidenceLevel =
            isBluetoothConnected ? .confirmed : .unavailable

        let adapterResponded =
            text.contains("ELM327") ||
            text.contains("VLINKER") ||
            text.contains("SEARCHING") ||
            text.contains("OK") ||
            text.contains("[ADAPTER]")

        let adapterLevel: BMWEvidenceLevel

        if isAdapterReady && adapterResponded {
            adapterLevel = .confirmed
        } else if adapterResponded {
            adapterLevel = .detected
        } else {
            adapterLevel = .unavailable
        }

        let obdResponded =
            text.contains("4100") ||
            text.contains("410080") ||
            text.contains("4100BF")

        let obdLevel: BMWEvidenceLevel =
            obdResponded ? .confirmed : .unavailable

        let frmLevel: BMWEvidenceLevel = .unavailable

        let adapterDetails: String

        if adapterLevel == .confirmed {
            adapterDetails = "Адаптер отвечает на диагностические запросы."
        } else if adapterLevel == .detected {
            adapterDetails = "Обнаружены признаки ответа адаптера."
        } else {
            adapterDetails = "Ответ адаптера пока не обнаружен."
        }

        let obdDetails: String

        if obdLevel == .confirmed {
            obdDetails = "Получен ответ на стандартный OBD-запрос."
        } else {
            obdDetails = "Ответ на стандартный OBD-запрос не подтверждён."
        }

        let frmDetails =
            "Ответ от BMW FRM1 не идентифицирован. " +
            "Стандартный OBD-ответ не доказывает связь с блоком света."

        return BMWProtocolAssessment(
            bluetooth: bluetoothLevel,
            adapter: adapterLevel,
            obd: obdLevel,
            frm: frmLevel,
            adapterDetails: adapterDetails,
            obdDetails: obdDetails,
            frmDetails: frmDetails
        )
    }
}

struct BMWLightStudioHubView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    NavigationLink {
                        BMWLightPanelView()
                    } label: {
                        hubCard(
                            "Управление светом",
                            "Отдельные световые элементы",
                            "lightbulb"
                        )
                    }

                    NavigationLink {
                        BMWLightShowBuilderView()
                    } label: {
                        hubCard(
                            "Конструктор сценариев",
                            "Создание световых эффектов",
                            "slider.horizontal.3"
                        )
                    }

                    NavigationLink {
                        BMWLightShowLibraryView()
                    } label: {
                        hubCard(
                            "Мои сценарии",
                            "Сохранённые последовательности",
                            "square.stack"
                        )
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("СОСТОЯНИЕ ПРОЕКТА")
                            .font(.caption.bold())
                            .foregroundStyle(.gray)

                        status("Интерфейс", "Готов", .green)
                        status("Сценарии", "Эмуляция", .orange)
                        status("BMW FRM1", "Не подключён", .red)

                        Text("Переключатели пока работают в режиме симуляции. Реальное управление FRM1 ещё не реализовано.")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(white: 0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .padding()
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("BMW Light Studio")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private func hubCard(
        _ title: String,
        _ subtitle: String,
        _ symbol: String
    ) -> some View {
        HStack(spacing: 15) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.orange)
                .frame(width: 45, height: 45)
                .background(Color.orange.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .foregroundStyle(.gray)
        }
        .padding()
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func status(
        _ title: String,
        _ value: String,
        _ color: Color
    ) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.white)
            Spacer()
            Text(value)
                .foregroundStyle(color)
        }
    }
}
