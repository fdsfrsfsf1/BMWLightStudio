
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

                    NavigationLink("ПЕРЕДНИЕ СТРОБОСКОПЫ") {
                        StrobeView()
                    }

                    NavigationLink("РЕДАКТОР СЦЕНАРИЕВ") {
                        LightShowEditorView()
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

            Text("E90 · 2006 · FRM")
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    private var menuView: some View {
        VStack(spacing: 12) {
            NavigationLink {
                LightListView(title: "Передняя оптика", items: LightCatalog.front)
            } label: {
                MenuTile(
                    title: "Передняя оптика",
                    detail: "14 функций",
                    symbol: "light.beacon.max.fill"
                )
            }

            NavigationLink {
                LightListView(title: "Задняя оптика", items: LightCatalog.rear)
            } label: {
                MenuTile(
                    title: "Задняя оптика",
                    detail: "12 функций",
                    symbol: "car.rear.waves.up"
                )
            }

            NavigationLink {
                PlaceholderView(
                    title: "Live Control",
                    subtitle: "Ручное управление светом в реальном времени"
                )
            } label: {
                MenuTile(
                    title: "Live Control",
                    detail: "Ручное управление",
                    symbol: "slider.horizontal.3"
                )
            }

            NavigationLink {
                PlaceholderView(
                    title: "Световые шоу",
                    subtitle: "Сценарии будут доступны после проверки команд FRM"
                )
            } label: {
                MenuTile(
                    title: "Световые шоу",
                    detail: "Сценарии освещения",
                    symbol: "sparkles"
                )
            }
        }
    }

    private var footerView: some View {
        Text("Пока доступен интерфейс и BLE-поиск. Команды управления FRM не отправляются.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }
}

private enum AppColors {
    static let background = Color(
        red: 0.035,
        green: 0.04,
        blue: 0.05
    )
}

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

            Button("Проверить адаптер (ATI)") {
                bluetooth.identifyOBDAdapter()
            }
            .buttonStyle(.borderedProminent)
            .disabled(!bluetooth.obdReady)

            Text("Отправляется только команда идентификации адаптера. Команды управления блоками автомобиля не отправляются.")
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

struct LightListView: View {
    let title: String
    let items: [LightFunction]

    @State private var enabledIDs: Set<String> = []

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    LightFunctionRow(item: item, enabledIDs: $enabledIDs)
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
