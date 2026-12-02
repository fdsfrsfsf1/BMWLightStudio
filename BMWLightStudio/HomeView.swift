
import SwiftUI
import UIKit

struct HomeView: View {
    @StateObject private var bluetooth = BluetoothManager()
    @StateObject private var diagnostic = BMWDiagnosticManager()
    @StateObject private var lightCommands = LightCommandManager()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {

                    // MARK: Header

                    VStack(alignment: .leading, spacing: 6) {
                        Text("BMW LIGHT")
                            .font(.system(
                                size: 12,
                                weight: .semibold,
                                design: .rounded
                            ))
                            .tracking(3)
                            .foregroundStyle(.secondary)

                        Text("Light Studio")
                            .font(.system(
                                size: 34,
                                weight: .bold,
                                design: .rounded
                            ))

                        Text(
                            bluetooth.frmIdentityConfirmed
                            ? "E90 · 2006 · BMW FRM подтверждён"
                            : "E90 · 2006 · FRM-кандидат"
                        )
                        .font(.system(
                            size: 14,
                            weight: .medium,
                            design: .monospaced
                        ))
                        .foregroundStyle(.secondary)
                    }

                    // MARK: Connection

                    connectionCard

                    BMWProtocolAssessmentView(manager: bluetooth)

                    // MARK: Main menu

                    VStack(spacing: 12) {

                        NavigationLink {
                            LightListView(
                                title: "Передняя оптика",
                                items: LightCatalog.front,
                                manager: lightCommands
                            )
                        } label: {
                            MenuTile(
                                title: "Передняя оптика",
                                detail: "\(LightCatalog.front.count) функций",
                                symbol: "light.beacon.max.fill"
                            )
                        }

                        NavigationLink {
                            LightListView(
                                title: "Задняя оптика",
                                items: LightCatalog.rear,
                                manager: lightCommands
                            )
                        } label: {
                            MenuTile(
                                title: "Задняя оптика",
                                detail: "\(LightCatalog.rear.count) функций",
                                symbol: "car.rear.waves.up"
                            )
                        }

                        NavigationLink {
                            BMWDiagnosticAnalyzerView(manager: bluetooth)
                        } label: {
                            MenuTile(
                                title: "Анализатор",
                                detail: "KWP · идентификация ECU",
                                symbol: "waveform.path.ecg"
                            )
                        }

                        NavigationLink {
                            BMWECUDiscoveryView(manager: bluetooth)
                        } label: {
                            MenuTile(
                                title: "Блоки автомобиля",
                                detail: "Статус FRM и остальных ECU",
                                symbol: "cpu"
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
                            LightShowEditorView()
                        } label: {
                            MenuTile(
                                title: "Конструктор световых шоу",
                                detail: "Создание сценариев · OFFLINE",
                                symbol: "sparkles"
                            )
                        }

                        NavigationLink {
                            BMWLightShowBuilderView()
                        } label: {
                            MenuTile(
                                title: "Мои световые шоу",
                                detail: "Сохранённые сценарии · OFFLINE",
                                symbol: "rectangle.stack"
                            )
                        }
                    }

                    // MARK: Footer

                    Text(
                        bluetooth.frmIdentityConfirmed
                        ? "BMWLightStudio · BMW FRM подтверждён. Управление светом пока заблокировано."
                        : "BMWLightStudio · FRM-кандидат. Идентификация блока продолжается; управление светом заблокировано."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .background(
                Color(red: 0.035, green: 0.04, blue: 0.05)
            )
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Color(red: 1.0, green: 0.27, blue: 0.0))
        // MARK: iOS 16 compatible observers

        .onChange(of: bluetooth.isConnected) { connected in
            diagnostic.updateConnection(isConnected: connected)

            if !connected {
                lightCommands.reset()
            }
        }
        .onChange(of: bluetooth.bmwGT1ProfileReady) { ready in
            diagnostic.updateAdapterProfile(isReady: ready)
        }
        .onChange(of: bluetooth.frmAddressResponded) { responded in
            diagnostic.updateFRMIdentification(
                addressResponded: responded,
                identityConfirmed: bluetooth.frmIdentityConfirmed
            )
            lightCommands.updateFRMVerification(bluetooth.frmIdentityConfirmed)
        }
        .onChange(of: bluetooth.frmIdentityConfirmed) { confirmed in
            diagnostic.updateFRMIdentification(
                addressResponded: bluetooth.frmAddressResponded,
                identityConfirmed: confirmed
            )
            lightCommands.updateFRMVerification(confirmed)
        }
    }

    // MARK: - Connection Card

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                Circle()
                    .fill(bluetooth.isConnected ? .green : .orange)
                    .frame(width: 8, height: 8)

                Text(
                    bluetooth.isConnected
                    ? "АДАПТЕР ПОДКЛЮЧЁН"
                    : "ПОДКЛЮЧЕНИЕ"
                )
                .font(.system(size: 11, weight: .bold))
                .tracking(1.5)

                Spacer()

                Image(systemName: "wave.3.right")
                    .foregroundStyle(.secondary)
            }

            Text(bluetooth.adapterName)
                .font(.system(size: 17, weight: .semibold))

            Text(bluetooth.stateText)
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let savedReport = bluetooth.savedDiagnosticReport,
               !bluetooth.isConnected {
                VStack(alignment: .leading, spacing: 8) {
                    Label(
                        "Последняя диагностическая сессия сохранена",
                        systemImage: "externaldrive.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = savedReport
                        } label: {
                            Label("Копировать отчёт", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.bordered)

                        DiagnosticReportShareButton(manager: bluetooth, title: "Экспорт отчёта")
                    }
                    .font(.caption)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color.green.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 10)
                )
            }

            Text(diagnostic.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(bluetooth.frmProbeStatus)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            if !bluetooth.frmResponseHex.isEmpty {
                Text("KWP RX: \(bluetooth.frmResponseHex)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            if bluetooth.frmChecksumValidated {
                Label("Контрольная сумма KWP проверена", systemImage: "checkmark.seal.fill")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }

            if !bluetooth.frmIdentificationDataHex.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ДАННЫЕ ИДЕНТИФИКАЦИИ · 1A 80")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)

                    Text("\(bluetooth.frmIdentificationByteCount) байт")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Text(bluetooth.frmIdentificationDataHex)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)

                    Text("ASCII-представление: \(bluetooth.frmIdentificationASCII)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)

                    ForEach(bluetooth.frmIdentificationRecords.filter { $0.option != 0x80 }) { record in
                        Divider().overlay(Color.white.opacity(0.08))
                        Text("\(record.title) · 1A \(record.id)")
                            .font(.caption.weight(.semibold))
                        Text(record.hex.isEmpty ? "Пустые данные" : record.hex)
                            .font(.system(size: 10, design: .monospaced))
                            .textSelection(.enabled)
                        Text("ASCII: \(record.printableASCII)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            }

            // MARK: Bluetooth Buttons

            if !bluetooth.isConnected,
               bluetooth.savedDiagnosticReport != nil,
               !bluetooth.canStartNewDiagnosticConnection {
                Label(
                    "Перед новым подключением необходимо экспортировать отчёт предыдущей сессии.",
                    systemImage: "lock.fill"
                )
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button("Найти адаптер") {
                    bluetooth.scan()
                }
                .buttonStyle(.borderedProminent)

                Button(
                    bluetooth.isConnected
                    ? "Отключить"
                    : "Подключить vLinker"
                ) {
                    if bluetooth.isConnected {
                        bluetooth.disconnect()
                    } else {
                        bluetooth.connectFirstVLinker()
                    }
                }
                .buttonStyle(.bordered)
                .disabled(
                    !bluetooth.isConnected &&
                    (
                        bluetooth.discoveredNames.isEmpty ||
                        (
                            bluetooth.savedDiagnosticReport != nil &&
                            !bluetooth.canStartNewDiagnosticConnection
                        )
                    )
                )
            }

            if !bluetooth.discoveredNames.isEmpty {
                Text(
                    "Найдено: " +
                    bluetooth.discoveredNames.joined(separator: ", ")
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            // MARK: GATT Information

            if !bluetooth.gattDetails.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("BLE / GATT")
                        .font(.caption.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(.secondary)

                    ForEach(
                        Array(bluetooth.gattDetails.enumerated()),
                        id: \.offset
                    ) { _, line in
                        Text(line)
                            .font(.system(
                                size: 10,
                                design: .monospaced
                            ))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.top, 4)
            }

            // MARK: OBD / ELM327

            if bluetooth.isConnected {
                VStack(alignment: .leading, spacing: 8) {

                    Text("OBD / ELM327")
                        .font(.caption.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(.secondary)

                    Text(
                        bluetooth.obdReady
                        ? "Канал 18F0 готов"
                        : "Ожидание OBD-канала…"
                    )
                    .font(.footnote)
                    .foregroundStyle(
                        bluetooth.obdReady ? .green : .secondary
                    )

                    Button {
                        bluetooth.identifyOBDAdapter()
                    } label: {
                        HStack(spacing: 8) {
                            if bluetooth.obdTestRunning {
                                ProgressView()
                                    .tint(.white)
                            }

                            Text(
                                bluetooth.obdTestRunning
                                ? "Настройка GT1…"
                                : "Настроить BMW GT1"
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        !bluetooth.obdReady ||
                        bluetooth.obdTestRunning
                    )

                    Text(
                        bluetooth.bmwGT1ProfileReady
                        ? "Профиль KWP Fast Init / ATST40 подтверждён адаптером. Тип блока по адресу 0x72 ещё не подтверждён."
                        : "Настройка vLinker: BMW K-Line · KWP Fast Init · GT1 ATST40. Команды управления светом не отправляются."
                    )
                    .font(.caption2)
                    .foregroundStyle(
                        bluetooth.bmwGT1ProfileReady
                        ? .green
                        : .secondary
                    )

                    // MARK: Copy Buttons

                    HStack(spacing: 10) {

                        Button {
                            UIPasteboard.general.string =
                                bluetooth.obdLog.joined(separator: "\n")
                        } label: {
                            Label(
                                "Скопировать журнал",
                                systemImage: "doc.on.doc"
                            )
                        }
                        .buttonStyle(.bordered)
                        .tint(
                            Color(red: 1.0, green: 0.27, blue: 0.0)
                        )
                        .disabled(bluetooth.obdLog.isEmpty)

                        Button {
                            UIPasteboard.general.string =
                                bluetooth.gattDetails.joined(separator: "\n")
                        } label: {
                            Label(
                                "Скопировать ID",
                                systemImage: "number"
                            )
                        }
                        .buttonStyle(.bordered)
                        .tint(
                            Color(red: 1.0, green: 0.27, blue: 0.0)
                        )
                        .disabled(bluetooth.gattDetails.isEmpty)
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = bluetooth.fullDiagnosticReport
                        } label: {
                            Label("Полный отчёт", systemImage: "doc.text")
                        }
                        .buttonStyle(.bordered)
                        .disabled(
                            bluetooth.obdLog.isEmpty &&
                            bluetooth.frmIdentificationRecords.isEmpty
                        )

                        DiagnosticReportShareButton(manager: bluetooth, title: "Экспорт")
                        .disabled(
                            bluetooth.obdLog.isEmpty &&
                            bluetooth.frmIdentificationRecords.isEmpty
                        )
                    }
                    .font(.caption)

                    if let savedReport = bluetooth.savedDiagnosticReport {
                        HStack(spacing: 10) {
                            Button {
                                UIPasteboard.general.string = savedReport
                            } label: {
                                Label("Скопировать сохранённый", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.bordered)

                            DiagnosticReportShareButton(manager: bluetooth, title: "Отправить сохранённый")
                        }
                        .font(.caption)

                        Text("Это последний сохранённый отчёт. Если после него выполнялась новая диагностика, отправляй свежий отчёт из текущей сессии.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    // MARK: Diagnostic Log

                    ForEach(
                        Array(bluetooth.obdLog.enumerated()),
                        id: \.offset
                    ) { _, line in
                        Text(line)
                            .font(.system(
                                size: 11,
                                design: .monospaced
                            ))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.08))
        )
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

    @ObservedObject var manager: LightCommandManager

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.body.weight(.medium))

                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if manager.canControl(item) {
                            Toggle(
                                "",
                                isOn: Binding(
                                    get: {
                                        manager.isEnabled(item.id)
                                    },
                                    set: { value in
                                        manager.setEnabled(
                                            value,
                                            for: item
                                        )
                                    }
                                )
                            )
                            .labelsHidden()
                        } else {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 5)
                }
            } header: {
                Text("Световые функции")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Управление временно заблокировано.")

                    Text(manager.lastMessage)
                        .foregroundStyle(.secondary)

                    Text(
                        "После подтверждения типа блока и отдельной проверки команд управление можно будет реализовать."
                    )
                    .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(
            Color(red: 0.035, green: 0.04, blue: 0.05)
        )
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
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
                .background(
                    Color.white.opacity(0.08),
                    in: Capsule()
                )
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            Color(red: 0.035, green: 0.04, blue: 0.05)
        )
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}


// MARK: - Diagnostic report sharing

private struct DiagnosticReportShareButton: View {
    @ObservedObject var manager: BluetoothManager
    let title: String

    @State private var isPresentingShareSheet = false
    @State private var shareURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                guard let url = manager.prepareDiagnosticReportForSharing() else {
                    manager.recordDiagnosticShareCompletion(false)
                    return
                }
                shareURL = url
                isPresentingShareSheet = true
            } label: {
                Label(title, systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
            .disabled(manager.savedDiagnosticReport == nil || manager.obdTestRunning)

            if manager.savedDiagnosticReport != nil &&
                manager.canStartNewDiagnosticConnection {
                Text("Действие в выбранном приложении завершено. Фактическую доставку адресату iOS не подтверждает.")
                    .font(.caption2)
                    .foregroundStyle(.green)
            } else {
                Text("Отчёт сохранён локально или требует повторного экспорта. Для передачи выбери приложение в меню «Поделиться».")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $isPresentingShareSheet, onDismiss: {
            shareURL = nil
        }) {
            if let shareURL {
                DiagnosticActivityView(fileURL: shareURL) { completed in
                    manager.recordDiagnosticShareCompletion(completed)
                    isPresentingShareSheet = false
                }
            }
        }
    }
}

private struct DiagnosticActivityView: UIViewControllerRepresentable {
    let fileURL: URL
    let onCompletion: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: [fileURL],
            applicationActivities: nil
        )
        controller.completionWithItemsHandler = { activityType, completed, _, error in
            // A completed callback alone is not enough if iOS reports an error
            // or does not identify a selected activity.
            let activitySucceeded =
                completed && activityType != nil && error == nil

            DispatchQueue.main.async {
                onCompletion(activitySucceeded)
            }
        }
        return controller
    }

    func updateUIViewController(
        _ controller: UIActivityViewController,
        context: Context
    ) {}
}
