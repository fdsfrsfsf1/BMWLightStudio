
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

                        Text("E-СЕРИЯ · FRM / LM")
                            .font(.system(
                                size: 14,
                                weight: .medium,
                                design: .monospaced
                            ))
                            .foregroundStyle(.secondary)
                    }

                    // MARK: Connection

                    connectionCard

                    // MARK: Main menu

                    VStack(spacing: 12) {

                        NavigationLink {
                            LightListView(
                                title: "Передняя оптика",
                                items: LightCatalog.front,
                                manager: lightCommands,
                                bluetooth: bluetooth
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
                                manager: lightCommands,
                                bluetooth: bluetooth
                            )
                        } label: {
                            MenuTile(
                                title: "Задняя оптика",
                                detail: "\(LightCatalog.rear.count) функций",
                                symbol: "car.rear.waves.up"
                            )
                        }

                        NavigationLink {
                            LightListView(
                                title: "Дополнительные световые цепи",
                                items: LightCatalog.auxiliary,
                                manager: lightCommands,
                                bluetooth: bluetooth
                            )
                        } label: {
                            MenuTile(
                                title: "Дополнительные световые цепи",
                                detail: "\(LightCatalog.auxiliary.count) выходов FRM_87",
                                symbol: "lightbulb.2.fill"
                            )
                        }

                        NavigationLink {
                            LightListView(
                                title: "Все каналы FRM_87",
                                items: LightCatalog.individualChannels,
                                manager: lightCommands,
                                bluetooth: bluetooth
                            )
                        } label: {
                            MenuTile(
                                title: "Все каналы FRM_87",
                                detail: "\(LightCatalog.individualChannels.count) отдельных выходов",
                                symbol: "switch.2"
                            )
                        }

                        NavigationLink {
                            LightListView(
                                title: "Диагностика FRM_87",
                                items: LightCatalog.all,
                                manager: lightCommands,
                                bluetooth: bluetooth
                            )
                        } label: {
                            MenuTile(
                                title: "Диагностика FRM_87",
                                detail: "Идентификация и сырые ответы",
                                symbol: "slider.horizontal.3"
                            )
                        }

                        NavigationLink {
                            BMWFRM87RawStatusView(bluetooth: bluetooth)
                        } label: {
                            MenuTile(
                                title: "Состояния выходов FRM_87",
                                detail: "Чтение 0x02 · 0x14 · 0x16 · RAW",
                                symbol: "waveform.path.ecg"
                            )
                        }

                        NavigationLink {
                            BMWPRGInspectorView()
                        } label: {
                            MenuTile(
                                title: "PRG / Tool32",
                                detail: "Импорт SGBD · список заданий ECU",
                                symbol: "doc.badge.gearshape"
                            )
                        }

                        NavigationLink {
                            BMWDiagnosticTransportView(manager: bluetooth)
                        } label: {
                            MenuTile(
                                title: "Диагностические интерфейсы",
                                detail: "BLE · KWP · ответы FRM",
                                symbol: "wave.3.right"
                            )
                        }

                        NavigationLink {
                            BMWDiagnosticAnalyzerView(manager: bluetooth)
                        } label: {
                            MenuTile(
                                title: "Анализатор ответов",
                                detail: "HEX · KWP · контрольные суммы",
                                symbol: "waveform.path"
                            )
                        }

                        NavigationLink {
                            BMWFRMCaptureComparisonView(manager: bluetooth)
                        } label: {
                            MenuTile(
                                title: "Сравнение отчётов FRM",
                                detail: "Поиск повторяемых RAW-изменений",
                                symbol: "arrow.left.arrow.right"
                            )
                        }

                        NavigationLink {
                            BMWLightPanelView()
                        } label: {
                            MenuTile(
                                title: "Симулятор световых функций",
                                detail: "21 элемент · без команд автомобилю",
                                symbol: "lightbulb"
                            )
                        }

                        NavigationLink {
                            LightShowEditorView()
                        } label: {
                            MenuTile(
                                title: "Световые шоу",
                                detail: "Конструктор и предпросмотр · офлайн",
                                symbol: "sparkles"
                            )
                        }
                    }

                    // MARK: Footer

                    Text("Профили световых блоков E-серии. Доступность функций определяется точным SGBD и подтверждённым протоколом.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)

                    Link(
                        "Based on PROBE by Michał Jaskólski",
                        destination: URL(string: "https://github.com/emdzej/ediabasx-embedded")!
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                    Link(
                        "Лицензия AGPL-3.0 · NOTICE",
                        destination: URL(string: "https://github.com/fdsfrsfsf1/BMWLightStudio/blob/main/LICENSE")!
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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
        .onChange(of: bluetooth.ecuIdentificationRecords.count) { _ in
            let records = bluetooth.ecuIdentificationRecords
            let frmIdentityConfirmed = records.contains {
                $0.confirmsKnownBMWFRMPartNumber
            }
            lightCommands.updateFRMVerification(frmIdentityConfirmed)
            diagnostic.updateFRMIdentification(
                addressResponded: records.contains {
                    $0.hasValidAddressedKWPFrame
                },
                identityConfirmed: frmIdentityConfirmed
            )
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

            Text(diagnostic.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)

            BMWProtocolAssessmentView(manager: bluetooth)

            VStack(alignment: .leading, spacing: 5) {
                Text("СВЯЗЬ С БЛОКОМ FRM")
                    .font(.caption.weight(.bold))
                    .tracking(1)
                    .foregroundStyle(.secondary)

                if bluetooth.ecuIdentificationRecords.contains(where: { $0.confirmsKnownBMWFRMPartNumber }) {
                    Label("FRM_87 идентифицирован", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.green)
                    Text("Идентификация подтверждена. Команды ламп временно заблокированы: приложение пока не умеет безопасно восстановить исходное состояние уже включённого выхода.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if bluetooth.ecuIdentificationRecords.contains(where: { $0.hasValidAddressedKWPFrame }) {
                    Label("Блок по адресу 0x72 ответил, профиль не подтверждён", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text("Ответ ECU получен, но отправлять команды управления лампами нельзя до точной идентификации.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if bluetooth.isConnected && bluetooth.bmwGT1ProfileReady {
                    Label("Адаптер готов, ответа FRM пока нет", systemImage: "bolt.horizontal.circle")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text("Bluetooth-соединение не означает связь с автомобилем. Проверь зажигание, K-Line/D-CAN совместимость и диагностический разъём.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Label("Ожидается настройка адаптера и ответ FRM", systemImage: "car.side")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))

            Button {
                UIPasteboard.general.string = bluetooth.fullDiagnosticReport
            } label: {
                Label("Скопировать полный отчёт", systemImage: "doc.text")
            }
            .buttonStyle(.bordered)
            .tint(Color(red: 1.0, green: 0.27, blue: 0.0))

            ShareLink(item: bluetooth.fullDiagnosticReport) {
                Label("Поделиться отчётом", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)

            // MARK: Bluetooth Buttons

            HStack(spacing: 10) {
                Button("Найти адаптер") {
                    bluetooth.scan()
                }
                .buttonStyle(.borderedProminent)
                .disabled(bluetooth.lightTestRunning)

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
                    bluetooth.lightTestRunning ||
                    (!bluetooth.isConnected && bluetooth.discoveredNames.isEmpty)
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
                        bluetooth.ecuIdentificationRecords.contains {
                            $0.confirmsKnownBMWFRMPartNumber
                        }
                        ? "Аппаратный номер 9128184 / профиль FRM_87 подтверждён. Доступно чтение сырых статусов; управление выходами заблокировано до декодирования исходного состояния и проверки восстановления."
                        : (bluetooth.bmwGT1ProfileReady
                            ? "Профиль KWP Fast Init / ATST40 подтверждён адаптером. Связь с FRM_87 ещё не подтверждена."
                            : "Настройка vLinker: BMW K-Line · KWP Fast Init · GT1 ATST40. Команды активации не отправляются.")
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
                    .font(.caption)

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
    @ObservedObject var bluetooth: BluetoothManager
    @State private var showPulseConfirmation = false
    @State private var showSafetyResetConfirmation = false
    @State private var selectedFunction: LightFunction?
    @State private var selectedOutputEnabled = true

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

                            if let status = bluetooth.lampStatusSummary(for: item) {
                                Text(status)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        if bluetooth.lightTestRunning {
                            ProgressView()
                        } else if manager.canControl(item) {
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
                        } else if !item.frm87LampReferenceIDs.isEmpty {
                            HStack(spacing: 6) {
                                Button("ВКЛ") {
                                    selectedFunction = item
                                    selectedOutputEnabled = true
                                    showPulseConfirmation = true
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                .controlSize(.small)
                                .disabled(!bluetooth.canRunFRM87ManualOutput(for: item))

                                Button("ВЫКЛ") {
                                    selectedFunction = item
                                    selectedOutputEnabled = false
                                    showPulseConfirmation = true
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(!bluetooth.canRunFRM87ManualOutput(for: item) && !bluetooth.frm87ManualControlActive)
                            }
                        } else {
                            Text("Нет подтверждённого канала")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 112)
                        }
                    }
                    .padding(.vertical, 5)
                }
            } header: {
                Text("Световые функции")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Показаны справочные ID LampNrTexte. Они не подтверждают соответствие реальным каналам статуса FRM_87.")

                    Text(manager.lastMessage)
                        .foregroundStyle(.secondary)

                    Text("Доступны прямые команды ON/OFF для документированных каналов FRM_87 при точной идентификации блока и активном KWP-соединении. После команды управление остаётся у диагностического тестера до подтверждённого ReturnControlToECU. Положительный ответ FRM не гарантирует физическое свечение лампы. DRL, ангельские глазки и подсветка поворотов оставлены без назначенного ID.")
                        .foregroundStyle(.secondary)

                    if bluetooth.frm87ManualControlActive {
                        Text("FRM находится под управлением диагностического тестера. После завершения нажми «Вернуть управление FRM».")
                            .foregroundStyle(.orange)
                        Button("Вернуть управление FRM") {
                            Task { await bluetooth.returnFRM87ManualControlToECU() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(bluetooth.lightTestRunning || !bluetooth.isConnected)
                    }

                    if bluetooth.lastLampTestMessage != "Тест ламп не запускался" {
                        Text(bluetooth.lastLampTestMessage)
                            .foregroundStyle(.secondary)
                    }

                    if bluetooth.frm87OutputSafetyLockout {
                        Text("Блокировка безопасности активна. Выключи зажигание и отсоедини адаптер перед снятием блокировки.")
                            .foregroundStyle(.red)
                        Button("Снять блокировку после отключения питания") {
                            showSafetyResetConfirmation = true
                        }
                        .buttonStyle(.bordered)
                        .disabled(bluetooth.isConnected || bluetooth.lightTestRunning)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(
            Color(red: 0.035, green: 0.04, blue: 0.05)
        )
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Управление выходом FRM_87", isPresented: $showPulseConfirmation) {
            Button("Отмена", role: .cancel) {
                selectedFunction = nil
            }
            Button(selectedOutputEnabled ? "Включить выход" : "Выключить выход", role: .destructive) {
                if let function = selectedFunction {
                    Task {
                        await bluetooth.setFRM87ManualOutput(for: function, enabled: selectedOutputEnabled)
                    }
                }
                selectedFunction = nil
            }
        } message: {
            Text("Команда отправится напрямую в FRM_87 через KWP2000. Автомобиль должен стоять неподвижно. После управления обязательно нажми «Вернуть управление FRM».")
        }
        .confirmationDialog(
            "Снятие блокировки безопасности",
            isPresented: $showSafetyResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Подтверждаю: зажигание выключено, адаптер отключён", role: .destructive) {
                bluetooth.clearFRM87OutputSafetyLockoutAfterPowerCycle()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Снимать блокировку можно только после выключения зажигания и физического отключения OBD-адаптера.")
        }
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


// MARK: - FRM_87 raw status inspector

struct BMWFRM87RawStatusView: View {
    @ObservedObject var bluetooth: BluetoothManager

    private func latestRecord(_ identifier: UInt8) -> BMWFRM87ServiceRecord? {
        bluetooth.frm87ServiceRecords.last {
            $0.localIdentifier == identifier
        }
    }

    var body: some View {
        List {
            Section {
                Text("Только чтение. Индексы и байты показаны как RAW: приложение пока не переводит их в состояния ВКЛ/ВЫКЛ и не связывает с физическими лампами.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button {
                    Task {
                        await bluetooth.refreshFRM87StatusForDisplay()
                    }
                } label: {
                    HStack {
                        if bluetooth.frm87StatusRefreshRunning {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(bluetooth.frm87StatusRefreshRunning ? "Читаю FRM…" : "Обновить статусы FRM")
                    }
                }
                .disabled(
                    bluetooth.frm87StatusRefreshRunning ||
                    bluetooth.obdTestRunning ||
                    bluetooth.lightTestRunning
                )
            }

            Section("STATUS_LAMPEN_DIGITAL · 0x02") {
                if let record = latestRecord(0x02) {
                    LabeledContent("Время", value: record.timestamp)
                    LabeledContent("Ответ", value: record.status.rawValue)
                    LabeledContent("Payload", value: record.payloadHex.isEmpty ? "нет данных" : record.payloadHex)
                    if let evidence = record.rawStatusEvidence,
                       !evidence.indexedRecords.isEmpty {
                        ForEach(evidence.indexedRecords) { item in
                            HStack {
                                Text(String(format: "Индекс %02X", item.recordIndex))
                                    .font(.system(.body, design: .monospaced))
                                Spacer()
                                Text(item.hex.isEmpty ? "—" : item.hex)
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Text("Структура ответа не распознана. Сохранён исходный payload.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Ответ ещё не получен.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("STATUS_LAMPEN_KURZSCHLUSS · 0x14") {
                if let record = latestRecord(0x14) {
                    LabeledContent("Время", value: record.timestamp)
                    LabeledContent("Ответ", value: record.status.rawValue)
                    Text(record.rawStatusEvidence?.opaqueBytesHex.isEmpty == false
                         ? record.rawStatusEvidence!.opaqueBytesHex
                         : (record.payloadHex.isEmpty ? "нет данных" : record.payloadHex))
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                    Text("Байты не расшифрованы. Они не используются как признак отсутствия или наличия короткого замыкания.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Ответ ещё не получен.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("STATUS_LAMPEN_KURZSCHLUSS_COUNTER · 0x16") {
                if let record = latestRecord(0x16) {
                    LabeledContent("Время", value: record.timestamp)
                    LabeledContent("Ответ", value: record.status.rawValue)
                    if let evidence = record.rawStatusEvidence,
                       !evidence.indexedRecords.isEmpty {
                        ForEach(evidence.indexedRecords) { item in
                            HStack {
                                Text(String(format: "Запись %02X", item.recordIndex))
                                    .font(.system(.body, design: .monospaced))
                                Spacer()
                                Text(item.hex.isEmpty ? "—" : item.hex)
                                    .font(.system(.body, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Text(record.payloadHex.isEmpty ? "нет данных" : record.payloadHex)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    Text("Индекс записи не считается номером LampNrTexte. Значение счётчика пока не интерпретируется.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Ответ ещё не получен.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(red: 0.035, green: 0.04, blue: 0.05))
        .navigationTitle("Состояния FRM_87")
        .navigationBarTitleDisplayMode(.inline)
    }
}
