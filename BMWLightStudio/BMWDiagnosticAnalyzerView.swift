
import SwiftUI

struct BMWDiagnosticAnalyzerView: View {

    @ObservedObject var manager: BluetoothManager

    @State private var response = """
    86F11841008018001179
    86F1124100BF9FA89161
    """

    private var analyses: [BMWDiagnosticAnalysis] {
        response
            .components(separatedBy: .newlines)
            .filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .map {
                BMWDiagnosticResponseAnalyzer.analyze($0)
            }
    }

    // Извлекаем только данные из диагностических RX-блоков.
    // Служебные BLE RX и TX-команды сюда не попадают.
    private var liveResponses: [String] {
        manager.frmResponseFrames
    }

    private var liveAnalyses: [BMWDiagnosticAnalysis] {
        liveResponses.map {
            BMWDiagnosticResponseAnalyzer.analyze($0)
        }
    }

    private var selfTests: [(title: String, passed: Bool, detail: String)] {
        let first = BMWDiagnosticResponseAnalyzer.analyze(
            "86F11841008018001179"
        )

        let second = BMWDiagnosticResponseAnalyzer.analyze(
            "86F1124100BF9FA89161"
        )

        let frmFixture = BMWDiagnosticResponseAnalyzer.analyze(
            "9F F1 72 5A 80 00 00 09 12 81 84 10 12 05 C0 47 58 20 06 04 04 09 00 0C 04 07 00 00 03 03 00 00 00 00 D6"
        )

        let hardwareNumber87 = BMWDiagnosticResponseAnalyzer.analyze(
            "94 F1 72 5A 87 00 00 06 94 53 42 00 00 06 94 53 42 00 00 06 94 53 42 65"
        )
        let supplierSerial89 = BMWDiagnosticResponseAnalyzer.analyze(
            "8B F1 72 5A 89 30 30 30 30 33 33 35 34 37 97"
        )
        let manufacturerNumber91 = BMWDiagnosticResponseAnalyzer.analyze(
            "94 F1 72 5A 91 00 00 09 12 81 84 00 00 09 12 81 84 00 00 09 12 81 84 42"
        )

        // Captured vLinker / vehicle fixtures: keep the exact payloads as
        // regression coverage so later parser changes cannot silently alter them.
        let captured87 = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x87] + parseHexFixture(
                "00 00 06 94 53 42 00 00 06 94 53 42 00 00 06 94 53 42"
            ),
            option: 0x87
        )
        let captured89 = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x89] + Array("000033547".utf8),
            option: 0x89
        )
        let captured91 = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x91] + parseHexFixture(
                "00 00 09 12 81 84 00 00 09 12 81 84 00 00 09 12 81 84"
            ),
            option: 0x91
        )
        let unknown91 = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x91] + parseHexFixture(
                "00 00 01 23 45 67 00 00 01 23 45 67 00 00 01 23 45 67"
            ),
            option: 0x91
        )
        let inconsistent91 = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x91] + parseHexFixture(
                "00 00 09 12 81 84 00 00 09 12 81 84 00 00 01 23 45 67"
            ),
            option: 0x91
        )
        let captured80 = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x80] + parseHexFixture(
                "00 00 09 12 81 84 10 12 05 C0 47 58 20 06 04 04 09 00 0C 04 07 00 00 03 03 00 00 00 00"
            ),
            option: 0x80
        )

        let corrupted = BMWDiagnosticResponseAnalyzer.analyze(
            "86F11841008018001178"
        )

        let negativeKWP = BMWDiagnosticResponseAnalyzer.analyze(
            kwpFixtureHex(payload: [0x7F, 0x1A, 0x31])
        )

        let validOBDEvidence = BMWProtocolAssessment.evaluate(
            log: ["[DIAGNOSTIC] 41 00 18 00 00 00"],
            isBluetoothConnected: false,
            isAdapterReady: false
        )
        let invalidOBDEvidence = BMWProtocolAssessment.evaluate(
            log: ["[DIAGNOSTIC] 41 CAFE"],
            isBluetoothConnected: false,
            isAdapterReady: false
        )
        let incompleteOBDEvidence = BMWProtocolAssessment.evaluate(
            log: ["[DIAGNOSTIC] 41 00"],
            isBluetoothConnected: false,
            isAdapterReady: false
        )
        let falseLabelOBDEvidence = BMWProtocolAssessment.evaluate(
            log: ["OBD RESPONSE: no data received"],
            isBluetoothConnected: false,
            isAdapterReady: false
        )
        let addressOnlyEvidence = BMWProtocolAssessment.evaluate(
            log: [],
            isBluetoothConnected: false,
            isAdapterReady: false,
            frmAddressResponded: true
        )

        let validFRMMarker = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x80] + Array("FRM3 1234567".utf8),
            option: 0x80
        )
        let misplacedFRMMarker = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x80] + Array("CONTROL FRM 1234567".utf8),
            option: 0x80
        )
        let invalidFRMPartNumber = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x80] + Array("FRM3 ABCDEFG".utf8),
            option: 0x80
        )

        let frmFixtureBytes = parseHexFixture(
            "9F F1 72 5A 80 00 00 09 12 81 84 10 12 05 C0 47 58 20 06 04 04 09 00 0C 04 07 00 00 03 03 00 00 00 00 D6"
        )
        let wrongAddressFrame = (try? BMWKWPCodec.makeRequest(
            payload: [0x5A, 0x80],
            target: 0xF1,
            tester: 0x73
        )) ?? []

        let validFrameOne = kwpFixtureHex(payload: [0x5A, 0x80])
        let validFrameTwo = kwpFixtureHex(payload: [0x5A, 0x87])
        let concatenatedFrames = BMWKWPCodec.extractFrames(
            from: "\(validFrameOne)\r\n\(validFrameTwo)"
        )

        let compactValidFrame = validFrameOne.filter { !$0.isWhitespace }
        let splitIndex = compactValidFrame.index(
            compactValidFrame.startIndex,
            offsetBy: compactValidFrame.count / 2
        )
        let elmBuffer = ELM327Manager()
        elmBuffer.receive(String(compactValidFrame[..<splitIndex]))
        let promptBeforeCompletion = elmBuffer.takeCompletedResponse()
        elmBuffer.receive(String(compactValidFrame[splitIndex...]) + ">")
        let reassembledResponse = elmBuffer.takeCompletedResponse() ?? ""
        let reassembledFrames = BMWKWPCodec.extractFrames(from: reassembledResponse)

        let multiPromptBuffer = ELM327Manager()
        multiPromptBuffer.receive("FIRST>SECOND>")
        let firstPromptResponse = multiPromptBuffer.takeCompletedResponse()
        let secondPromptResponse = multiPromptBuffer.takeCompletedResponse()

        let boundedBuffer = ELM327Manager()
        boundedBuffer.receive(String(repeating: "A", count: 20_000))
        let boundedPartial = boundedBuffer.takePartialResponse()

        let resetBuffer = ELM327Manager()
        resetBuffer.receive("INCOMPLETE RESPONSE")
        resetBuffer.reset()
        let resetClearedBuffer = resetBuffer.takePartialResponse().isEmpty

        let truncatedFrame = BMWKWPCodec.extractFrames(
            from: String(compactValidFrame.dropLast(2))
        )
        let corruptedFrameBytes = parseHexFixture(validFrameOne)
        var corruptedFrame = corruptedFrameBytes
        if !corruptedFrame.isEmpty {
            corruptedFrame[corruptedFrame.count - 1] ^= 0x01
        }
        let corruptedExtractedFrames = BMWKWPCodec.extractFrames(
            from: BMWKWPCodec.hex(corruptedFrame)
        )

        return [
            (
                "Первый ответ адаптера",
                first.type == .obd,
                "86F11841008018001179"
            ),
            (
                "Второй ответ адаптера",
                second.type == .obd,
                "86F1124100BF9FA89161"
            ),
            (
                "Тестовый кадр KWP 1A 80",
                frmFixture.type == .kwpFrame,
                "9F F1 72 ... D6"
            ),
            (
                "Ответ на опцию 1A 87",
                hardwareNumber87.type == .kwpFrame &&
                    hardwareNumber87.explanation.contains("1A 87"),
                "94 F1 72 ... 65"
            ),
            (
                "Ответ на опцию 1A 89",
                supplierSerial89.type == .kwpFrame &&
                    supplierSerial89.explanation.contains("1A 89"),
                "8B F1 72 ... 97"
            ),
            (
                "Ответ на опцию 1A 91",
                manufacturerNumber91.type == .kwpFrame &&
                    manufacturerNumber91.explanation.contains("1A 91") &&
                    manufacturerNumber91.explanation.contains("9128184"),
                "94 F1 72 ... 42"
            ),
            (
                "Разбор реального payload 1A 87",
                captured87?.hex == "00 00 06 94 53 42 00 00 06 94 53 42 00 00 06 94 53 42",
                "Сохраняются все 18 байт ответа автомобиля"
            ),
            (
                "Разбор реального payload 1A 89",
                captured89?.printableASCII == "000033547",
                "ASCII-значение не теряет ведущие нули"
            ),
            (
                "Разбор реального payload 1A 91",
                captured91?.byteCount == 18 &&
                    captured91?.hex == "00 00 09 12 81 84 00 00 09 12 81 84 00 00 09 12 81 84",
                "Сохраняются все три повторяющиеся группы"
            ),
            (
                "Распознавание номера BMW FRM 9128184",
                captured91?.decodedBMWManufacturerPartNumber == "9128184" &&
                    captured91?.confirmsKnownBMWFRMPartNumber == true,
                "Три одинаковые BCD-группы 1A 91 дают номер детали 9128184"
            ),
            (
                "Сверка номера BMW в 1A 80",
                captured80?.leadingBMWPartNumberCandidate == "9128184" &&
                    captured80?.corroboratesKnownBMWFRMPartNumber == true &&
                    captured91?.confirmsKnownBMWFRMPartNumber == true,
                "Начальное поле 1A 80 совпадает с независимо подтверждённым номером 1A 91"
            ),
            (
                "Отклонение неизвестного номера детали",
                unknown91?.confirmsKnownBMWFRMPartNumber == false &&
                    unknown91?.decodedBMWManufacturerPartNumber == "1234567",
                "Другой корректный BCD-номер не должен подтверждать FRM"
            ),
            (
                "Отклонение несовпадающих повторов 1A 91",
                inconsistent91?.decodedBMWManufacturerPartNumber == nil,
                "Все повторённые группы аппаратного номера должны совпадать"
            ),
            (
                "Неизвестный ECU не объявляется FRM по бинарному 1A 80",
                captured80?.containsExplicitFRMMarker == false,
                "Фактический ответ 1A 80 не содержит явного FRM-маркера"
            ),
            (
                "Проверка контрольной суммы",
                corrupted.type == .checksumError,
                "Последний байт изменён с 79 на 78"
            ),
            (
                "Проверка адресов ECU и тестера",
                BMWFRM1Diagnostic.isPositiveIdentificationResponse(frmFixtureBytes),
                "Ожидаются target F1 и source 72"
            ),
            (
                "Отклонение чужого адреса ECU",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(wrongAddressFrame),
                "Кадр от source 73 не должен считаться ответом ECU-кандидата"
            ),
            (
                "Отклонение неподдерживаемого формата адресации",
                (try? BMWKWPCodec.parseFrame([0xC2, 0xF1, 0x72, 0x5A, 0x80, 0x00])) == nil,
                "Формат 0xC0 не должен разбираться как стандартный трёхбайтовый заголовок"
            ),
            (
                "Отклонение неподдерживаемой адресации в анализаторе",
                BMWDiagnosticResponseAnalyzer.analyze(
                    "C2 F1 72 5A 80 5F"
                ).type != .kwpFrame,
                "Формат 0xC0 не должен классифицироваться как стандартный KWP-кадр"
            ),
            (
                "Извлечение двух KWP-кадров из одного ответа",
                concatenatedFrames.count == 2,
                "Ожидаются оба корректных кадра из последовательного ответа"
            ),
            (
                "Сборка фрагментированного BLE-ответа",
                promptBeforeCompletion == nil && reassembledFrames.count == 1,
                "До символа > ответ не завершён; после него кадр собирается целиком"
            ),
            (
                "Отклонение обрезанного KWP-кадра",
                truncatedFrame.isEmpty,
                "Неполный кадр не должен попадать в результаты"
            ),
            (
                "Отклонение кадра с повреждённой контрольной суммой",
                corruptedExtractedFrames.isEmpty,
                "Кадр с неверной checksum не должен извлекаться"
            ),
            (
                "Разделение нескольких ответов по prompt",
                firstPromptResponse == "FIRST>" && secondPromptResponse == "SECOND>",
                "Два ответа, пришедшие одним BLE-фрагментом, должны извлекаться отдельно"
            ),
            (
                "Ограничение размера буфера ELM",
                !boundedPartial.isEmpty && boundedPartial.count <= 8_192,
                "При переполнении буфер сокращается, а не растёт бесконечно"
            ),
            (
                "Сброс незавершённого ответа ELM",
                resetClearedBuffer,
                "Перед новой командой остаток предыдущего ответа удаляется"
            ),
            (
                "Игнорирование служебных строк ELM327",
                BMWKWPCodec.extractFrames(from: "ATSHF172F1\r\n> ").isEmpty,
                "Команды заголовка и prompt не являются ECU-кадрами"
            ),
            (
                "Отрицательный ответ внутри KWP",
                negativeKWP.type == .negative &&
                    negativeKWP.explanation.contains("31"),
                "7F 1A 31 должен распознаваться как NRC 31"
            ),
            (
                "Подтверждение корректного OBD Mode 01",
                validOBDEvidence.obd == .confirmed,
                "PID 00 содержит четыре байта маски поддерживаемых PID после заголовка 41 00"
            ),
            (
                "Отклонение случайного текста с числом 41",
                invalidOBDEvidence.obd == .unavailable,
                "Слово из HEX-символов не должно приниматься за байты ответа"
            ),
            (
                "Отклонение неполного OBD PID 00",
                incompleteOBDEvidence.obd == .unavailable,
                "PID 00 требует четырёх байтов маски поддерживаемых PID"
            ),
            (
                "Отклонение ложной подписи OBD RESPONSE",
                falseLabelOBDEvidence.obd == .unavailable,
                "Одна текстовая подпись без валидного HEX-ответа ничего не подтверждает"
            ),
            (
                "Адресной ответ не выдаётся за положительную идентификацию",
                addressOnlyEvidence.frmDetails.contains("не гарантирует положительный"),
                "Сам факт корректного KWP-кадра не доказывает положительный ответ 1A 80"
            ),
            (
                "Подтверждение структурированного маркера FRM",
                validFRMMarker?.containsExplicitFRMMarker == true,
                "FRM3 должен быть первым полем, после него требуется числовой номер детали"
            ),
            (
                "Отклонение случайного упоминания FRM",
                misplacedFRMMarker?.containsExplicitFRMMarker == false,
                "Упоминание FRM во втором поле не должно идентифицировать блок"
            ),
            (
                "Отклонение нечислового номера детали FRM",
                invalidFRMPartNumber?.containsExplicitFRMMarker == false,
                "Нечисловое поле номера детали не подтверждает семейство блока"
            )
        ]
    }

    private func kwpFixtureHex(
        payload: [UInt8],
        target: UInt8 = 0xF1,
        source: UInt8 = 0x72
    ) -> String {
        guard let frame = try? BMWKWPCodec.makeRequest(
            payload: payload,
            target: target,
            tester: source
        ) else {
            return ""
        }
        return BMWKWPCodec.hex(frame)
    }

    private func parseHexFixture(_ value: String) -> [UInt8] {
        let compact = value.filter { !$0.isWhitespace }
        guard compact.count.isMultiple(of: 2) else { return [] }
        var bytes: [UInt8] = []
        var index = compact.startIndex
        while index < compact.endIndex {
            let next = compact.index(index, offsetBy: 2)
            guard let byte = UInt8(compact[index..<next], radix: 16) else {
                return []
            }
            bytes.append(byte)
            index = next
        }
        return bytes
    }

    private var passedTests: Int {
        selfTests.filter { $0.passed }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                liveSection

                inputSection

                analysisSection

                selfTestSection

                limitationsSection
            }
            .padding(20)
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundStyle(.white)
        .navigationTitle("Анализатор")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("BMW LIGHT STUDIO")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.secondary)

            Text("Анализатор диагностики")
                .font(.title2.bold())

            Text("Обработка ответов диагностического адаптера")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var liveSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("ЖИВОЙ ЖУРНАЛ АДАПТЕРА")

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Полученные ответы")
                        .font(.subheadline.bold())

                    Text("Из Bluetooth-журнала приложения")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(liveResponses.count)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.blue)
            }

            if liveAnalyses.isEmpty {
                Text("Пока нет распознанных HEX-ответов. Подключи адаптер и выполни проверку ELM327.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
            } else {
                ForEach(Array(liveAnalyses.enumerated()), id: \.offset) { index, item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("RX \(index + 1)")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)

                            Spacer()

                            Text(item.type.rawValue)
                                .font(.caption.bold())
                                .foregroundStyle(.blue)
                        }

                        Text(item.normalizedValue)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)

                        Text(item.explanation)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        Color.white.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                }
            }

            Text("Экран читает журнал. Новые команды адаптеру не отправляются.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("РУЧНОЙ АНАЛИЗ")

            TextEditor(text: $response)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 130)
                .padding(8)
                .scrollContentBackground(.hidden)
                .background(
                    Color.white.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 14)
                )

            HStack {
                Button("Очистить") {
                    response = ""
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Пример") {
                    response = """
                    86F11841008018001179
                    86F1124100BF9FA89161
                    """
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var analysisSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("РЕЗУЛЬТАТ РУЧНОГО АНАЛИЗА")

            if analyses.isEmpty {
                Text("Нет данных для анализа")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(analyses.enumerated()), id: \.offset) { index, item in
                    resultCard(index: index, item: item)
                }
            }
        }
    }

    private var selfTestSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("САМОПРОВЕРКА ДЕКОДЕРА")

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(passedTests)")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(
                        passedTests == selfTests.count ? .green : .orange
                    )

                Text("/ \(selfTests.count) теста пройдено")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                ForEach(Array(selfTests.enumerated()), id: \.offset) { _, test in
                    HStack(alignment: .top, spacing: 12) {
                        Image(
                            systemName: test.passed
                                ? "checkmark.circle.fill"
                                : "xmark.circle.fill"
                        )
                        .foregroundStyle(test.passed ? .green : .red)
                        .font(.title3)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(test.title)
                                .font(.subheadline.bold())

                            Text(test.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 0)
                    }
                }
            }
            .padding()
            .background(
                Color.white.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 14)
            )
        }
    }

    private var limitationsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("ОГРАНИЧЕНИЯ")

            Text("""
            Анализатор обрабатывает журнал Bluetooth и введённые данные.

            Он не определяет FRM1 только по адресу источника.

            Стандартный OBD-II не означает наличие доступа к блокам кузовной электроники.

            Управляющие команды автомобилю не отправляются.
            """)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineSpacing(4)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.05),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func resultCard(
        index: Int,
        item: BMWDiagnosticAnalysis
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ОТВЕТ \(index + 1)")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                Spacer()

                Text(item.type.rawValue)
                    .font(.caption.bold())
                    .foregroundStyle(.blue)
            }

            Text(item.normalizedValue)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)

            Divider()
                .overlay(Color.white.opacity(0.12))

            Text(item.explanation)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineSpacing(4)
                .textSelection(.enabled)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.white.opacity(0.06),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .tracking(1.5)
            .foregroundStyle(.secondary)
    }
}
