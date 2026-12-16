import SwiftUI

struct BMWFRM87CaptureRecord: Identifiable {
    let command: String
    let status: String
    let payload: [UInt8]

    var id: String { command }
}

struct BMWFRM87CaptureDelta: Identifiable {
    let command: String
    let summary: String
    let changedBytes: [String]

    var id: String { command }
}

enum BMWFRM87CaptureComparator {

    static func parse(_ report: String) -> [BMWFRM87CaptureRecord] {
        // Accept both the app's exported report format and the full diagnostic
        // log pasted directly from the BLE/ELM session. Raw KWP frames are
        // trusted only after the shared codec validates length and checksum.
        if report.contains("KWP RX FRAME:") {
            return parseRawKWPLog(report)
        }

        var records: [BMWFRM87CaptureRecord] = []
        var command: String?
        var status = ""
        var checksumValid = false
        var payload: [UInt8] = []

        func appendCurrent() {
            guard let command,
                  status.localizedCaseInsensitiveContains("ПОЛОЖИТЕЛЬНЫЙ"),
                  checksumValid,
                  !payload.isEmpty else {
                return
            }

            records.append(
                BMWFRM87CaptureRecord(
                    command: command,
                    status: status,
                    payload: payload
                )
            )
        }

        for rawLine in report.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

            if line.hasPrefix("STATUS_") {
                appendCurrent()
                command = line
                status = ""
                checksumValid = false
                payload = []
            } else if line.hasPrefix("Статус:") {
                status = String(line.dropFirst("Статус:".count))
                    .trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("Checksum:") {
                checksumValid = line.localizedCaseInsensitiveContains("OK")
            } else if line.hasPrefix("Payload HEX:") {
                let hex = String(line.dropFirst("Payload HEX:".count))
                payload = parseHexBytes(hex)
            }
        }

        appendCurrent()
        return records
    }

    private static func parseRawKWPLog(_ report: String) -> [BMWFRM87CaptureRecord] {
        var records: [BMWFRM87CaptureRecord] = []
        var pendingIdentifier: UInt8?

        let commandNames: [UInt8: String] = [
            0x02: "STATUS_LAMPEN_DIGITAL",
            0x14: "STATUS_LAMPEN_KURZSCHLUSS",
            0x16: "STATUS_LAMPEN_KURZSCHLUSS_COUNTER"
        ]

        for rawLine in report.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

            if line.hasPrefix("ELM TX:") {
                let request = String(line.dropFirst("ELM TX:".count))
                    .filter { !$0.isWhitespace }
                    .uppercased()
                guard request.count == 6,
                      request.hasPrefix("30"),
                      request.hasSuffix("01"),
                      let identifier = UInt8(String(request.dropFirst(2).dropLast(2)), radix: 16),
                      commandNames[identifier] != nil else {
                    pendingIdentifier = nil
                    continue
                }
                pendingIdentifier = identifier
            } else if line.hasPrefix("KWP RX FRAME:") {
                guard let identifier = pendingIdentifier,
                      let expectedName = commandNames[identifier] else {
                    pendingIdentifier = nil
                    continue
                }

                let hex = String(line.dropFirst("KWP RX FRAME:".count))
                let bytes = parseHexBytes(hex)
                guard let frame = try? BMWKWPCodec.parseFrame(bytes),
                      frame.target == 0xF1,
                      frame.source == 0x72,
                      frame.payload.count >= 2,
                      frame.payload[0] == 0x70,
                      frame.payload[1] == identifier else {
                    pendingIdentifier = nil
                    continue
                }

                records.append(
                    BMWFRM87CaptureRecord(
                        command: expectedName,
                        status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ · KWP CHECKSUM OK",
                        payload: frame.payload
                    )
                )
                pendingIdentifier = nil
            }
        }

        return records
    }

    static func compare(
        baseline: [BMWFRM87CaptureRecord],
        capture: [BMWFRM87CaptureRecord]
    ) -> [BMWFRM87CaptureDelta] {
        // Full ELM logs can contain several captures of the same status
        // command. Keep the last valid sample, which is the latest state in
        // the pasted log, instead of silently comparing against the first.
        let baselineByCommand = Dictionary(
            baseline.map { ($0.command, $0) },
            uniquingKeysWith: { _, latest in latest }
        )
        let captureByCommand = Dictionary(
            capture.map { ($0.command, $0) },
            uniquingKeysWith: { _, latest in latest }
        )

        let commands = Set(baselineByCommand.keys)
            .union(captureByCommand.keys)
            .sorted()

        return commands.map { command in
            guard let before = baselineByCommand[command] else {
                return BMWFRM87CaptureDelta(
                    command: command,
                    summary: "Есть только в отчёте после включения",
                    changedBytes: []
                )
            }

            guard let after = captureByCommand[command] else {
                return BMWFRM87CaptureDelta(
                    command: command,
                    summary: "Есть только в исходном отчёте",
                    changedBytes: []
                )
            }

            var changes: [String] = []
            let digitalChannelChanges = command == "STATUS_LAMPEN_DIGITAL"
                ? compareDigitalChannels(before.payload, after.payload)
                : nil
            let counterChannelChanges = command == "STATUS_LAMPEN_KURZSCHLUSS_COUNTER"
                ? compareShortCircuitCounters(before.payload, after.payload)
                : nil

            if let digitalChannelChanges {
                changes = digitalChannelChanges
            } else if let counterChannelChanges {
                changes = counterChannelChanges
            } else {
                let count = max(before.payload.count, after.payload.count)

                for index in 0..<count {
                    let oldValue: UInt8? = index < before.payload.count
                        ? before.payload[index]
                        : nil
                    let newValue: UInt8? = index < after.payload.count
                        ? after.payload[index]
                        : nil

                    guard oldValue != newValue else { continue }

                    let oldHex = oldValue.map { String(format: "%02X", $0) } ?? "—"
                    let newHex = newValue.map { String(format: "%02X", $0) } ?? "—"
                    changes.append("Байт \(index): \(oldHex) → \(newHex)")
                }
            }

            return BMWFRM87CaptureDelta(
                command: command,
                summary: changes.isEmpty
                    ? "RAW payload не изменился"
                    : digitalChannelChanges != nil
                        ? "Изменено каналов: \(changes.count)"
                        : counterChannelChanges != nil
                            ? "Изменено счётчиков: \(changes.count)"
                            : "Изменено байтов: \(changes.count)",
                changedBytes: changes
            )
        }
    }

    /// Decodes only the documented shape observed in captured 300201
    /// replies: 32 indexed entries, each carrying an opaque two-byte value.
    /// Channel numbers are preserved as raw identifiers; no lamp names or
    /// electrical meanings are inferred here.
    private static func compareDigitalChannels(
        _ before: [UInt8],
        _ after: [UInt8]
    ) -> [String]? {
        func entries(_ payload: [UInt8]) -> [UInt8: UInt16]? {
            guard payload.count == 99,
                  Array(payload.prefix(3)) == [0x70, 0x02, 0x01] else {
                return nil
            }

            var result: [UInt8: UInt16] = [:]
            for expectedIndex in UInt8(0)...UInt8(31) {
                let offset = 3 + Int(expectedIndex) * 3
                guard payload[offset] == expectedIndex else {
                    return nil
                }
                result[expectedIndex] =
                    (UInt16(payload[offset + 1]) << 8)
                    | UInt16(payload[offset + 2])
            }
            return result
        }

        guard let oldEntries = entries(before),
              let newEntries = entries(after) else {
            return nil
        }

        return (UInt8(0)...UInt8(31)).compactMap { index in
            guard let oldValue = oldEntries[index],
                  let newValue = newEntries[index],
                  oldValue != newValue else {
                return nil
            }

            return String(
                format: "Канал %02X: %04X → %04X",
                index,
                oldValue,
                newValue
            )
        }
    }

    /// Compares the indexed one-byte records observed in valid 301601
    /// replies. IDs are retained as protocol record identifiers only; this
    /// deliberately does not map them to LampNrTexte or named lamp outputs.
    private static func compareShortCircuitCounters(
        _ before: [UInt8],
        _ after: [UInt8]
    ) -> [String]? {
        func entries(_ payload: [UInt8]) -> [UInt8: UInt8]? {
            // Captured 301601 payload is 73 bytes: the 3-byte positive
            // response header followed by 35 [recordID, rawCounter] pairs,
            // indexed from 0x00 through 0x22 inclusive.
            guard payload.count == 73,
                  Array(payload.prefix(3)) == [0x70, 0x16, 0x01] else {
                return nil
            }

            var result: [UInt8: UInt8] = [:]
            for recordID in UInt8(0)...UInt8(0x22) {
                let offset = 3 + Int(recordID) * 2
                guard payload[offset] == recordID else {
                    return nil
                }
                result[recordID] = payload[offset + 1]
            }
            return result
        }

        guard let oldEntries = entries(before),
              let newEntries = entries(after) else {
            return nil
        }

        return (UInt8(0)...UInt8(0x22)).compactMap { recordID in
            guard let oldValue = oldEntries[recordID],
                  let newValue = newEntries[recordID],
                  oldValue != newValue else {
                return nil
            }

            return String(
                format: "Запись %02X: %02X → %02X",
                recordID,
                oldValue,
                newValue
            )
        }
    }

    static func capturedFixtureSelfTest() -> Bool {
        let baselineReport = """
        STATUS_FIXTURE
        Статус: ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ
        Checksum: OK
        Payload HEX: 70 02 01 00
        """

        let changedReport = """
        STATUS_FIXTURE
        Статус: ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ
        Checksum: OK
        Payload HEX: 70 02 01 01
        """

        let invalidReport = """
        STATUS_INVALID
        Статус: ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ
        Checksum: не подтверждена
        Payload HEX: 70 02 01 FF
        """

        let baseline = parse(baselineReport)
        let changed = parse(changedReport)
        let invalid = parse(invalidReport)
        let deltas = compare(baseline: baseline, capture: changed)

        var capturedPayload: [UInt8] = [0x70, 0x02, 0x01]
        let capturedValues: [UInt8: [UInt8]] = [
            0x0D: [0x11, 0xE4],
            0x17: [0xD5, 0x83],
            0x18: [0xD5, 0x83]
        ]
        for index in UInt8(0)...UInt8(31) {
            capturedPayload.append(index)
            capturedPayload.append(contentsOf: capturedValues[index] ?? [0x00, 0x00])
        }
        var capturedFrame: [UInt8] = [
            0x80, 0xF1, 0x72, UInt8(capturedPayload.count)
        ]
        capturedFrame.append(contentsOf: capturedPayload)
        capturedFrame.append(BMWKWPCodec.calculateChecksum(capturedFrame))
        let rawLog = """
        ELM TX: 300201
        KWP RX FRAME: \(BMWKWPCodec.hex(capturedFrame))
        """
        var laterPayload = capturedPayload
        laterPayload[3 + 0x0D * 3 + 1] = 0x22
        var laterFrame: [UInt8] = [
            0x80, 0xF1, 0x72, UInt8(laterPayload.count)
        ]
        laterFrame.append(contentsOf: laterPayload)
        laterFrame.append(BMWKWPCodec.calculateChecksum(laterFrame))
        let repeatedRawLog = """
        ELM TX: 300201
        KWP RX FRAME: \(BMWKWPCodec.hex(capturedFrame))
        ELM TX: 300201
        KWP RX FRAME: \(BMWKWPCodec.hex(laterFrame))
        """
        let rawRecords = parse(repeatedRawLog)
        let latestSampleComparison = compare(
            baseline: [rawRecords[0]],
            capture: rawRecords
        )

        var malformedIndexedPayload = capturedPayload
        malformedIndexedPayload[3 + 0x0D * 3] = 0x0C
        let malformedIndexComparison = compare(
            baseline: [
                BMWFRM87CaptureRecord(
                    command: "STATUS_LAMPEN_DIGITAL",
                    status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ",
                    payload: capturedPayload
                )
            ],
            capture: [
                BMWFRM87CaptureRecord(
                    command: "STATUS_LAMPEN_DIGITAL",
                    status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ",
                    payload: malformedIndexedPayload
                )
            ]
        )

        var counterBaseline: [UInt8] = [0x70, 0x16, 0x01]
        var counterChanged: [UInt8] = [0x70, 0x16, 0x01]
        for recordID in UInt8(0)...UInt8(0x22) {
            counterBaseline.append(contentsOf: [recordID, 0x00])
            counterChanged.append(contentsOf: [
                recordID,
                recordID == 0x00 ? 0x11 : recordID == 0x0D ? 0x32 : recordID == 0x22 ? 0x7F : 0x00
            ])
        }
        let counterComparison = compare(
            baseline: [
                BMWFRM87CaptureRecord(
                    command: "STATUS_LAMPEN_KURZSCHLUSS_COUNTER",
                    status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ",
                    payload: counterBaseline
                )
            ],
            capture: [
                BMWFRM87CaptureRecord(
                    command: "STATUS_LAMPEN_KURZSCHLUSS_COUNTER",
                    status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ",
                    payload: counterChanged
                )
            ]
        )
        var malformedCounterPayload = counterChanged
        malformedCounterPayload[3 + 0x0D * 2] = 0x0C
        let malformedCounterComparison = compare(
            baseline: [
                BMWFRM87CaptureRecord(
                    command: "STATUS_LAMPEN_KURZSCHLUSS_COUNTER",
                    status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ",
                    payload: counterBaseline
                )
            ],
            capture: [
                BMWFRM87CaptureRecord(
                    command: "STATUS_LAMPEN_KURZSCHLUSS_COUNTER",
                    status: "ПОЛОЖИТЕЛЬНЫЙ ОТВЕТ",
                    payload: malformedCounterPayload
                )
            ]
        )

        var corruptedFrame = capturedFrame
        corruptedFrame[corruptedFrame.count - 1] ^= 0x01
        let invalidRawLog = """
        ELM TX: 300201
        KWP RX FRAME: \(BMWKWPCodec.hex(corruptedFrame))
        """

        return baseline.count == 1
            && changed.count == 1
            && invalid.isEmpty
            && deltas.count == 1
            && deltas[0].changedBytes == ["Байт 3: 00 → 01"]
            && rawRecords.count == 2
            && rawRecords[0].command == "STATUS_LAMPEN_DIGITAL"
            && rawRecords[0].payload == capturedPayload
            && rawRecords[1].payload == laterPayload
            && latestSampleComparison.count == 1
            && latestSampleComparison[0].changedBytes == ["Канал 0D: 11E4 → 1122"]
            && malformedIndexComparison.count == 1
            && malformedIndexComparison[0].changedBytes == ["Байт 42: 0D → 0C"]
            && counterBaseline.count == 73
            && counterBaseline[3] == 0x00
            && counterBaseline[71] == 0x22
            && counterComparison.count == 1
            && counterComparison[0].changedBytes == ["Запись 00: 00 → 11", "Запись 0D: 00 → 32", "Запись 22: 00 → 7F"]
            && malformedCounterComparison.count == 1
            && malformedCounterComparison[0].changedBytes == ["Байт 29: 0D → 0C"]
            && parse(invalidRawLog).isEmpty
    }

    private static func parseHexBytes(_ input: String) -> [UInt8] {
        let tokens = input.split(whereSeparator: { $0.isWhitespace })
        guard !tokens.isEmpty else { return [] }

        var bytes: [UInt8] = []
        for token in tokens {
            guard token.count == 2,
                  let byte = UInt8(token, radix: 16) else {
                return []
            }
            bytes.append(byte)
        }
        return bytes
    }
}

struct BMWFRMCaptureComparisonView: View {

    @ObservedObject var manager: BluetoothManager
    @State private var baselineReport = ""
    @State private var captureReport = ""
    @State private var comparison: [BMWFRM87CaptureDelta] = []
    @State private var hasCompared = false

    private var baselineRecords: [BMWFRM87CaptureRecord] {
        BMWFRM87CaptureComparator.parse(baselineReport)
    }

    private var captureRecords: [BMWFRM87CaptureRecord] {
        BMWFRM87CaptureComparator.parse(captureReport)
    }

    private var hasLiveFRMStatus: Bool {
        manager.frm87ServiceRecords.contains {
            $0.command.hasPrefix("STATUS_") &&
                $0.status == .positive &&
                $0.checksumValid &&
                $0.targetAddress == 0xF1 &&
                $0.sourceAddress == 0x72 &&
                !$0.payloadHex.isEmpty
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                reportInput(
                    title: "ИСХОДНОЕ СОСТОЯНИЕ",
                    subtitle: "Отчёт, когда проверяемая лампа выключена",
                    text: $baselineReport
                )

                Button {
                    baselineReport = manager.fullDiagnosticReport
                    hasCompared = false
                } label: {
                    Label("Снять исходный отчёт из текущей сессии", systemImage: "camera")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!manager.isConnected || manager.obdTestRunning || !hasLiveFRMStatus)

                reportInput(
                    title: "СОСТОЯНИЕ С ВКЛЮЧЁННОЙ ЛАМПОЙ",
                    subtitle: "Отчёт после включения одной лампы штатным переключателем",
                    text: $captureReport
                )

                Button {
                    captureReport = manager.fullDiagnosticReport
                    hasCompared = false
                } label: {
                    Label("Снять отчёт после включения лампы", systemImage: "camera")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!manager.isConnected || manager.obdTestRunning || !hasLiveFRMStatus)

                Text("Перед каждым снимком сначала запусти «Настроить BMW GT1» на главном экране. Между снимками включай или выключай только одну лампу штатным переключателем.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    comparison = BMWFRM87CaptureComparator.compare(
                        baseline: baselineRecords,
                        capture: captureRecords
                    )
                    hasCompared = true
                } label: {
                    Text("Сравнить RAW-ответы")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                }
                .buttonStyle(.borderedProminent)
                .disabled(baselineRecords.isEmpty || captureRecords.isEmpty)

                if hasCompared {
                    resultsSection
                }

                safetyNote
            }
            .padding(20)
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .navigationTitle("Сравнение FRM")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BMW LIGHT STUDIO")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Сравнение диагностических отчётов")
                .font(.title2.bold())

            Text("Можно вставить экспортированный отчёт приложения или полный журнал с ELM TX и KWP RX FRAME.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack {
                Text("Исходных записей: \(baselineRecords.count)")
                Spacer()
                Text("Новых записей: \(captureRecords.count)")
            }
            .font(.caption.monospaced())
            .foregroundStyle(.secondary)

            Text(
                BMWFRM87CaptureComparator.capturedFixtureSelfTest()
                    ? "Самопроверка сравнения: пройдена"
                    : "Самопроверка сравнения: ошибка"
            )
            .font(.caption)
            .foregroundStyle(
                BMWFRM87CaptureComparator.capturedFixtureSelfTest()
                    ? .green
                    : .red
            )
        }
    }

    private func reportInput(
        title: String,
        subtitle: String,
        text: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.bold())
                .tracking(1.2)

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)

            ZStack(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text("Вставь полный диагностический отчёт…")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 15)
                }

                TextEditor(text: text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 180)
                    .padding(7)
                    .scrollContentBackground(.hidden)
            }
            .background(
                Color.white.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 12)
            )
        }
    }

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("РЕЗУЛЬТАТ СРАВНЕНИЯ")
                .font(.caption.bold())
                .tracking(1.2)
                .foregroundStyle(.secondary)

            if comparison.isEmpty {
                Text("В обоих отчётах не найдены подходящие положительные ответы FRM_87 с проверенной контрольной суммой.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(comparison) { item in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(item.command)
                            .font(.caption.bold())
                            .foregroundStyle(.blue)
                            .textSelection(.enabled)

                        Text(item.summary)
                            .font(.subheadline)

                        ForEach(item.changedBytes, id: \.self) { change in
                            Text(change)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                }
            }
        }
    }

    private var safetyNote: some View {
        Text("""
        Для 300201 отображаются только изменившиеся индексированные каналы и их двухбайтовые значения.
        Номера каналов не расшифрованы в названия ламп, значения не трактуются как ВКЛ/ВЫКЛ.
        Для остальных ответов показываются изменения сырых байтов. Экран работает только на чтение и не отправляет команды автомобилю.
        """)
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineSpacing(4)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.orange.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 12)
        )
    }
}
