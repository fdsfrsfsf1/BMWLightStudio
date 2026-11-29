
import SwiftUI
import UIKit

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
                    .buttonStyle(.plain)

                    NavigationLink {
                        BMWECUDiscoveryView()
                    } label: {
                        MenuTile(
                            title: "Блоки автомобиля",
                            detail: "FRM · JBE · CAS · DME · EGS · DSC",
                            symbol: "cpu"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        BMWDiagnosticTransportView()
                    } label: {
                        MenuTile(
                            title: "Диагностические интерфейсы",
                            detail: "OBD · BLE · BMW D-Bus · FRM",
                            symbol: "cable.connector"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        BMWDiagnosticAnalyzerView(manager: bluetooth)
                    } label: {
                        MenuTile(
                            title: "Анализатор диагностики",
                            detail: "Разбор ответов OBD и ELM327",
                            symbol: "waveform.path"
                        )
                    }
                    .buttonStyle(.plain)

                    menuView
                    footerView
                }
                .padding(20)
            }
            .background(AppColors.background)
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .tint(AppColors.accent)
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
            .buttonStyle(.plain)

            NavigationLink {
                LightListView(title: "Передняя оптика", items: LightCatalog.front)
            } label: {
                MenuTile(
                    title: "Передняя оптика",
                    detail: "Световые функции передней части",
                    symbol: "light.beacon.max.fill"
                )
            }
            .buttonStyle(.plain)

            NavigationLink {
                LightListView(title: "Задняя оптика", items: LightCatalog.rear)
            } label: {
                MenuTile(
                    title: "Задняя оптика",
                    detail: "Световые функции задней части",
                    symbol: "car.rear.waves.up"
                )
            }
            .buttonStyle(.plain)

            NavigationLink {
                StrobeView()
            } label: {
                MenuTile(
                    title: "Strobe",
                    detail: "Режим световых вспышек",
                    symbol: "light.beacon.max"
                )
            }
            .buttonStyle(.plain)

            NavigationLink {
                LightShowEditorView()
            } label: {
                MenuTile(
                    title: "Редактор сценариев",
                    detail: "Создание последовательностей",
                    symbol: "slider.horizontal.3"
                )
            }
            .buttonStyle(.plain)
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

    static let card = Color(
        red: 0.085,
        green: 0.095,
        blue: 0.115
    )

    static let accent = Color(
        red: 0.12,
        green: 0.42,
        blue: 0.95
    )

    static let secondaryButton = Color(
        red: 0.16,
        green: 0.18,
        blue: 0.22
    )
}

// MARK: - Custom Button Styles

struct StudioPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                AppColors.accent.opacity(configuration.isPressed ? 0.65 : 1),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct StudioSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                AppColors.secondaryButton.opacity(configuration.isPressed ? 0.6 : 1),
                in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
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
            AppColors.card,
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
            Button {
                bluetooth.scan()
            } label: {
                Label("Найти адаптер", systemImage: "magnifyingglass")
            }
            .buttonStyle(StudioPrimaryButtonStyle())

            Button {
                if bluetooth.isConnected {
                    bluetooth.disconnect()
                } else {
                    bluetooth.connectFirstVLinker()
                }
            } label: {
                Text(bluetooth.isConnected ? "Отключить" : "Подключить vLinker")
            }
            .buttonStyle(StudioSecondaryButtonStyle())
            .disabled(!bluetooth.isConnected && bluetooth.discoveredNames.isEmpty)
            .opacity(!bluetooth.isConnected && bluetooth.discoveredNames.isEmpty ? 0.45 : 1)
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

            Button {
                bluetooth.identifyOBDAdapter()
            } label: {
                Label("Проверить адаптер", systemImage: "waveform.path.ecg")
            }
            .buttonStyle(StudioPrimaryButtonStyle())
            .disabled(!bluetooth.obdReady)
            .opacity(bluetooth.obdReady ? 1 : 0.45)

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
                .foregroundStyle(.white)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.045),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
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
        .preferredColorScheme(.dark)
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

// MARK: - Protocol Assessment Screen

struct BMWProtocolAssessmentView: View {
    @ObservedObject var manager: BluetoothManager
    @State private var reportCopied = false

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

                HStack {
                    Text("ЖУРНАЛ ОБМЕНА")
                        .font(.caption.bold())
                        .tracking(1.5)

                    Spacer()

                    Button {
                        UIPasteboard.general.string = manager.fullDiagnosticReport
                        reportCopied = true
                    } label: {
                        Label(
                            reportCopied ? "Отчёт скопирован" : "Скопировать полный отчёт",
                            systemImage: reportCopied ? "checkmark" : "doc.on.doc"
                        )
                        .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(StudioSecondaryButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                }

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
        .preferredColorScheme(.dark)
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

// MARK: - BMW Light Studio Hub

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
                    .buttonStyle(.plain)

                    NavigationLink {
                        BMWLightShowBuilderView()
                    } label: {
                        hubCard(
                            "Конструктор сценариев",
                            "Создание световых эффектов",
                            "slider.horizontal.3"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        BMWLightShowLibraryView()
                    } label: {
                        hubCard(
                            "Мои сценарии",
                            "Сохранённые последовательности",
                            "square.stack"
                        )
                    }
                    .buttonStyle(.plain)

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
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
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
