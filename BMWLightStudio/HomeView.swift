import SwiftUI
import UIKit

struct HomeView: View {
    @StateObject private var bluetooth = BluetoothManager()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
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
                    connectionCard
                    VStack(spacing: 12) {
                        NavigationLink { LightListView(title: "Передняя оптика", items: LightCatalog.front) } label: {
                            MenuTile(title: "Передняя оптика", detail: "14 функций", symbol: "light.beacon.max.fill")
                        }
                        NavigationLink { LightListView(title: "Задняя оптика", items: LightCatalog.rear) } label: {
                            MenuTile(title: "Задняя оптика", detail: "12 функций", symbol: "car.rear.waves.up")
                        }
                        NavigationLink { PlaceholderView(title: "Live Control", subtitle: "Ручное управление светом в реальном времени") } label: {
                            MenuTile(title: "Live Control", detail: "Ручное управление", symbol: "slider.horizontal.3")
                        }
                        NavigationLink { PlaceholderView(title: "Световые шоу", subtitle: "Сценарии будут доступны после проверки команд FRM") } label: {
                            MenuTile(title: "Световые шоу", detail: "Сценарии освещения", symbol: "sparkles")
                        }
                    }
                    Text("Пока доступен интерфейс и BLE-поиск. Команды управления FRM не отправляются.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .background(Color(red: 0.035, green: 0.04, blue: 0.05))
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Color(red: 1.0, green: 0.27, blue: 0.0))
    }

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle().fill(bluetooth.isConnected ? .green : .orange).frame(width: 8, height: 8)
                Text(bluetooth.isConnected ? "АДАПТЕР ПОДКЛЮЧЁН" : "ПОДКЛЮЧЕНИЕ")
                    .font(.system(size: 11, weight: .bold)).tracking(1.5)
                Spacer()
                Image(systemName: "wave.3.right").foregroundStyle(.secondary)
            }
            Text(bluetooth.adapterName).font(.system(size: 17, weight: .semibold))
            Text(bluetooth.stateText).font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button("Найти адаптер") { bluetooth.scan() }
                    .buttonStyle(.borderedProminent)
                Button(bluetooth.isConnected ? "Отключить" : "Подключить vLinker") {
                    bluetooth.isConnected ? bluetooth.disconnect() : bluetooth.connectFirstVLinker()
                }
                .buttonStyle(.bordered)
                .disabled(!bluetooth.isConnected && bluetooth.discoveredNames.isEmpty)
            }
            if !bluetooth.discoveredNames.isEmpty {
                Text("Найдено: " + bluetooth.discoveredNames.joined(separator: ", "))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            if !bluetooth.gattDetails.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("BLE / GATT")
                        .font(.caption.weight(.bold)).tracking(1)
                        .foregroundStyle(.secondary)
                    ForEach(Array(bluetooth.gattDetails.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.top, 4)
            }
            if bluetooth.isConnected {
                VStack(alignment: .leading, spacing: 8) {
                    Text("OBD / ELM327")
                        .font(.caption.weight(.bold)).tracking(1)
                        .foregroundStyle(.secondary)
                    Text(bluetooth.obdReady ? "Канал 18F0 готов" : "Ожидание OBD-канала…")
                        .font(.footnote)
                        .foregroundStyle(bluetooth.obdReady ? .green : .secondary)
                    Button(bluetooth.obdTestRunning ? "Настройка GT1…" : "Настроить BMW GT1") {
                        bluetooth.identifyOBDAdapter()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!bluetooth.obdReady || bluetooth.obdTestRunning)
                    Text(bluetooth.bmwGT1ProfileReady
                         ? "Профиль KWP Fast Init / ATST40 подтверждён адаптером. Связь с FRM_87 ещё не проверена."
                         : "Настройка vLinker: BMW K-Line · KWP Fast Init · GT1 ATST40. Команды управления светом пока не отправляются.")
                        .font(.caption2).foregroundStyle(bluetooth.bmwGT1ProfileReady ? .green : .secondary)
                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = bluetooth.obdLog.joined(separator: "\n")
                        } label: {
                            Label("Скопировать журнал", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)
                        .tint(Color(red: 1.0, green: 0.27, blue: 0.0))
                        .disabled(bluetooth.obdLog.isEmpty)

                        Button {
                            UIPasteboard.general.string = bluetooth.gattDetails.joined(separator: "\n")
                        } label: {
                            Label("Скопировать ID", systemImage: "number")
                        }
                        .buttonStyle(.bordered)
                        .tint(Color(red: 1.0, green: 0.27, blue: 0.0))
                        .disabled(bluetooth.gattDetails.isEmpty)
                    }
                    .font(.caption)

                    ForEach(Array(bluetooth.obdLog.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08)))
    }
}

struct MenuTile: View {
    let title: String
    let detail: String
    let symbol: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium)).frame(width: 42, height: 42)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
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
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(.body.weight(.medium))
                            Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { enabledIDs.contains(item.id) },
                            set: { value in if value { enabledIDs.insert(item.id) } else { enabledIDs.remove(item.id) } }
                        )).labelsHidden()
                    }
                    .padding(.vertical, 3)
                }
            } footer: {
                Text("Демонстрационные переключатели. Они не отправляют команды в автомобиль.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.035, green: 0.04, blue: 0.05))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PlaceholderView: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.circle").font(.system(size: 42)).foregroundStyle(.secondary)
            Text(title).font(.title2.bold())
            Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text("В разработке").font(.caption.weight(.semibold)).tracking(1.2).padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.white.opacity(0.08), in: Capsule())
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.04, blue: 0.05))
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}
