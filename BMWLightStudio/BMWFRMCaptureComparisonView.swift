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

    static func compare(
        baseline: [BMWFRM87CaptureRecord],
        capture: [BMWFRM87CaptureRecord]
    ) -> [BMWFRM87CaptureDelta] {
        let baselineByCommand = Dictionary(
            baseline.map { ($0.command, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let captureByCommand = Dictionary(
            capture.map { ($0.command, $0) },
            uniquingKeysWith: { first, _ in first }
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

            let count = max(before.payload.count, after.payload.count)
            var changes: [String] = []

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

            return BMWFRM87CaptureDelta(
                command: command,
                summary: changes.isEmpty
                    ? "RAW payload не изменился"
                    : "Изменено байтов: \(changes.count)",
                changedBytes: changes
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

        return baseline.count == 1
            && changed.count == 1
            && invalid.isEmpty
            && deltas.count == 1
            && deltas[0].changedBytes == ["Байт 3: 00 → 01"]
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                reportInput(
                    title: "ИСХОДНОЕ СОСТОЯНИЕ",
                    subtitle: "Отчёт, когда проверяемая лампа выключена",
                    text: $baselineReport
                )

                reportInput(
                    title: "СОСТОЯНИЕ С ВКЛЮЧЁННОЙ ЛАМПОЙ",
                    subtitle: "Отчёт после включения одной лампы штатным переключателем",
                    text: $captureReport
                )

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

            Text("Вставь два полных отчёта, созданных приложением в одинаковых условиях.")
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
        Сравнение показывает только различия сырых байтов в ответах FRM_87.
        Оно не определяет, какой байт относится к конкретной лампе, не устанавливает состояние ВКЛ/ВЫКЛ и не отправляет команды автомобилю.
        Сопоставление каналов допускается только после повторяемых парных измерений.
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
