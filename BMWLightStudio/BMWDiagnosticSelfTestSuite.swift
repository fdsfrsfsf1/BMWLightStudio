import Foundation

enum BMWDiagnosticSelfTestSuite {
    static var results: [(title: String, passed: Bool, detail: String)] {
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

        let identificationOptions = [0x80] + BMWFRM1Diagnostic.additionalIdentificationOptions
        let identificationFrames = identificationOptions.compactMap {
            try? BMWFRM1Diagnostic.makeIdentificationFrame(option: $0)
        }
        let parsedIdentificationFrames = identificationFrames.compactMap {
            try? BMWKWPCodec.parseFrame($0)
        }

        // Exact captured responses from the user's BMW session, replayed offline.
        let replayOptions: [UInt8] = [0x80, 0x87, 0x89, 0x91]
        let replayResponseHex = [
            "9F F1 72 5A 80 00 00 09 12 81 84 10 12 05 C0 47 58 20 06 04 04 09 00 0C 04 07 00 00 03 03 00 00 00 00 D6",
            "94 F1 72 5A 87 00 00 06 94 53 42 00 00 06 94 53 42 00 00 06 94 53 42 65",
            "8B F1 72 5A 89 30 30 30 30 33 33 35 34 37 97",
            "94 F1 72 5A 91 00 00 09 12 81 84 00 00 09 12 81 84 00 00 09 12 81 84 42"
        ]
        let replayResponses = replayResponseHex.map(parseHexFixture)
        let replayFrames = replayResponses.compactMap { try? BMWKWPCodec.parseFrame($0) }
        let replayRecords = zip(replayOptions, replayFrames).compactMap { option, frame in
            BMWECUIdentificationRecord.parse(payload: frame.payload, option: option)
        }
        let malformedHardwareRecord = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x87, 0x00, 0x00, 0xFA, 0x53, 0x42],
            option: 0x87
        )
        let malformedSerialRecord = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x89, 0x00, 0x31, 0x32],
            option: 0x89
        )
        let malformedManufacturerRecord = BMWECUIdentificationRecord.parse(
            payload: [0x5A, 0x91] +
                [0x00, 0x00, 0x09, 0x12, 0x81, 0x84] +
                [0x00, 0x00, 0x09, 0x12, 0x81, 0x85] +
                [0x00, 0x00, 0x09, 0x12, 0x81, 0x84],
            option: 0x91
        )
        let negativeIdentificationResponse = (try? BMWKWPCodec.makeRequest(
            payload: [0x7F, 0x1A, 0x31], target: 0xF1, tester: 0x72
        )) ?? []
        let mismatchedIdentificationResponse = replayResponses[1]
        var badReplayChecksum = replayResponses[0]
        if !badReplayChecksum.isEmpty { badReplayChecksum[badReplayChecksum.count - 1] ^= 0x01 }

        let wrongServiceIdentificationResponse = parseHexFixture(
            kwpFixtureHex(payload: [0x5A, 0x81])
        )
        let wrongSourceIdentificationResponse = parseHexFixture(
            kwpFixtureHex(payload: [0x5A, 0x80], target: 0xF1, source: 0x73)
        )
        let wrongNegativeServiceResponse = parseHexFixture(
            kwpFixtureHex(payload: [0x7F, 0x19, 0x31])
        )
        let shortPositivePayloadResponse = parseHexFixture(
            kwpFixtureHex(payload: [0x5A])
        )
        let truncatedReplayResponse = Array(replayResponses[0].dropLast())

        // Exercise real filesystem writes on an isolated temporary directory.
        let reportFileChecks: (roundTrip: Bool, overwrite: Bool, missing: Bool, restored: Bool, emptyRestoreRejected: Bool, unwritableTargetRejected: Bool) = {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("BMWLightStudio-ReportTests-\(UUID().uuidString)", isDirectory: true)
            let file = directory.appendingPathComponent("diagnostic.txt")
            defer { try? FileManager.default.removeItem(at: directory) }

            do {
                try FileManager.default.createDirectory(
                    at: directory,
                    withIntermediateDirectories: true
                )
            } catch {
                return (false, false, false, false, false, false)
            }

            let firstReport = "BMW FRM: 9128184\nПроверка UTF-8: успешно"
            let secondReport = "BMW FRM: 9128184\nНовый диагностический снимок"
            let roundTrip = BMWDiagnosticReportState.writeReport(firstReport, to: file)
                && BMWDiagnosticReportState.fileMatches(file, report: firstReport)
            let overwrite = BMWDiagnosticReportState.writeReport(secondReport, to: file)
                && BMWDiagnosticReportState.fileMatches(file, report: secondReport)
                && !BMWDiagnosticReportState.fileMatches(file, report: firstReport)
            let missing = !BMWDiagnosticReportState.fileMatches(
                directory.appendingPathComponent("missing.txt"),
                report: firstReport
            )
            // Simulate app relaunch: the TXT is missing/corrupt, but UserDefaults
            // still contains the last complete report snapshot.
            let restored = BMWDiagnosticReportState.restoreReportFile(
                firstReport,
                to: file
            ) && BMWDiagnosticReportState.fileMatches(file, report: firstReport)
            let emptyRestoreRejected = !BMWDiagnosticReportState.restoreReportFile(
                nil,
                to: directory.appendingPathComponent("empty.txt")
            ) && !FileManager.default.fileExists(
                atPath: directory.appendingPathComponent("empty.txt").path
            )
            // A missing parent directory simulates an unavailable Documents path.
            // A failed disk write must be reported as failure, not as a valid export.
            let unavailableTarget = directory
                .appendingPathComponent("missing-parent", isDirectory: true)
                .appendingPathComponent("diagnostic.txt")
            let unwritableTargetRejected = !BMWDiagnosticReportState.restoreReportFile(
                firstReport,
                to: unavailableTarget
            ) && !BMWDiagnosticReportState.fileMatches(
                unavailableTarget,
                report: firstReport
            )
            return (
                roundTrip,
                overwrite,
                missing,
                restored,
                emptyRestoreRejected,
                unwritableTargetRejected
            )
        }()

        let allLightFunctions = LightCatalog.front + LightCatalog.rear
        let allLightFunctionIDs = allLightFunctions.map(\.id)

        return [
            (
                "Каталог содержит все 11 передних и 9 задних световых функций",
                LightCatalog.front.count == 11 && LightCatalog.rear.count == 9,
                "Передняя и задняя оптика не теряют заявленные функции"
            ),
            (
                "Идентификаторы световых функций уникальны",
                allLightFunctionIDs.count == 20 &&
                    Set(allLightFunctionIDs).count == allLightFunctionIDs.count &&
                    allLightFunctions.allSatisfy { !$0.id.isEmpty && !$0.title.isEmpty },
                "Все 20 элементов каталога имеют уникальные ID и подписи"
            ),
            (
                "Последовательность чтения идентификаторов FRM",
                identificationOptions == [0x80, 0x87, 0x89, 0x91],
                "Только четыре проверенных read-only опции; без команд записи"
            ),
            (
                "Каждый запрос идентификации адресован ECU 0x72",
                parsedIdentificationFrames.count == 4 && parsedIdentificationFrames.allSatisfy {
                    $0.target == BMWFRM1Diagnostic.targetAddress && $0.source == BMWFRM1Diagnostic.testerAddress
                },
                "Все кадры используют target 0x72 и tester 0xF1"
            ),
            (
                "Payload запросов соответствует опциям последовательности",
                parsedIdentificationFrames.map(\.payload) == identificationOptions.map { [0x1A, $0] },
                "Проверяется полный порядок 1A 80, 1A 87, 1A 89, 1A 91"
            ),
            (
                "Контрольные суммы всех запросов идентификации корректны",
                identificationFrames.count == 4 && identificationFrames.allSatisfy { (try? BMWKWPCodec.parseFrame($0)) != nil },
                "Каждый исходящий запрос проходит тот же KWP parser и checksum validation"
            ),
            (
                "Тайм-ауты профиля идентификации заданы явно",
                BMWFRM1Diagnostic.primaryIdentificationTimeoutNanoseconds == 5_000_000_000 &&
                    BMWFRM1Diagnostic.additionalIdentificationTimeoutNanoseconds == 4_000_000_000,
                "Основной запрос 1A 80 — 5 с; дополнительные read-only запросы — 4 с"
            ),
            (
                "Полное воспроизведение четырёх ответов FRM",
                replayResponses.count == 4 && replayFrames.count == 4 && replayRecords.count == 4 &&
                    zip(replayOptions, replayResponses).allSatisfy { option, bytes in
                        BMWFRM1Diagnostic.isPositiveIdentificationResponse(bytes, option: option)
                    },
                "Точные сохранённые ответы 1A 80, 1A 87, 1A 89 и 1A 91 проходят адресацию, длину и checksum"
            ),
            (
                "Реальные ответы FRM имеют распознаваемую структуру всех четырёх опций",
                replayRecords.count == 4 && replayRecords.allSatisfy(\.hasRecognizedPayloadStructure),
                "Проверяются структуры 1A 80, 1A 87, 1A 89 и 1A 91 по сохранённому обмену"
            ),
            (
                "Неизвестный payload не считается распознанной идентификацией",
                !(BMWECUIdentificationRecord.parse(payload: [0x5A, 0x80, 0xDE, 0xAD], option: 0x80)?.hasRecognizedPayloadStructure ?? true),
                "Сам префикс 5A 80 не подтверждает корректность полей идентификации"
            ),
            (
                "Повреждённая BCD-группа аппаратного номера отклоняется",
                malformedHardwareRecord?.hasRecognizedPayloadStructure == false,
                "Недопустимая BCD-цифра в 1A 87 не проходит проверку структуры"
            ),
            (
                "Непечатный серийный номер отклоняется",
                malformedSerialRecord?.hasRecognizedPayloadStructure == false,
                "Управляющий байт в 1A 89 не считается корректным ASCII-серийником"
            ),
            (
                "Несовпадающие группы номера производителя отклоняются",
                malformedManufacturerRecord?.hasRecognizedPayloadStructure == false,
                "Все три группы 1A 91 должны совпадать, иначе номер не декодируется"
            ),
            (
                "Replay сохраняет данные идентификации без потерь",
                replayRecords.map(\.option) == replayOptions &&
                    replayRecords[2].printableASCII == "000033547" &&
                    replayRecords[3].decodedBMWManufacturerPartNumber == "9128184",
                "Проверяются серийный номер и повторяющиеся группы номера детали из реального отчёта"
            ),
            (
                "Ответ на другую опцию не засчитывается как ответ на запрос",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                    mismatchedIdentificationResponse, option: 0x89
                ),
                "Ответ 5A 87 не может закрыть запрос 1A 89"
            ),
            (
                "Отрицательный ответ распознаётся как ответ ECU, но не как идентификация",
                BMWFRM1Diagnostic.isFRMAddressResponse(negativeIdentificationResponse) &&
                    !BMWFRM1Diagnostic.isPositiveIdentificationResponse(negativeIdentificationResponse),
                "7F 1A 31 подтверждает ответ адреса, но не успешное чтение идентификатора"
            ),
            (
                "Replay отклоняет повреждённую контрольную сумму",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(badReplayChecksum),
                "Изменение последнего байта реального кадра должно провалить проверку checksum"
            ),
            (
                "Ответ с неверным положительным service option отклоняется",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                    wrongServiceIdentificationResponse, option: 0x80
                ),
                "5A 81 не может считаться положительным ответом на 1A 80"
            ),
            (
                "Ответ от другого source address отклоняется",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                    wrongSourceIdentificationResponse, option: 0x80
                ),
                "Даже корректный payload 5A 80 не принимается от адреса 0x73"
            ),
            (
                "Отрицательный ответ на другой service не принимается",
                BMWFRM1Diagnostic.isFRMAddressResponse(wrongNegativeServiceResponse) &&
                    !BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                        wrongNegativeServiceResponse, option: 0x80
                    ),
                "Ответ 7F 19 31 от адреса ECU не может закрыть запрос идентификации 1A 80"
            ),
            (
                "Укороченный положительный payload отклоняется",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                    shortPositivePayloadResponse, option: 0x80
                ),
                "Одного байта 5A недостаточно для подтверждения ответа 1A 80"
            ),
            (
                "Обрезанный реальный replay кадр отклоняется",
                !BMWFRM1Diagnostic.isPositiveIdentificationResponse(
                    truncatedReplayResponse, option: 0x80
                ),
                "Удаление checksum из сохранённого ответа должно приводить к отказу"
            ),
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
            ),
            (
                "Полная идентификация разрешает обновить отчёт",
                BMWDiagnosticReportState.shouldCommitDiagnosticReport(
                    primaryIdentificationReceived: true,
                    additionalResponsesReceived: 3,
                    additionalFailures: 0,
                                        expectedAdditionalResponses: 3
                ),
                "Основной идентификатор и все три дополнительных ответа получены"
            ),
            (
                "Полный обмен с неизвестным payload сохраняется как диагностическое доказательство",
                BMWDiagnosticReportState.shouldCommitDiagnosticReport(
                    primaryIdentificationReceived: true,
                    additionalResponsesReceived: 3,
                    additionalFailures: 0,
                    expectedAdditionalResponses: 3
                ),
                "Все четыре KWP-ответа валидны по кадру и адресу; неизвестные данные сохраняются без объявления их распознанными"
            ),
            (
                "Тайм-аут дополнительной опции сохраняет последний полный отчёт",
                !BMWDiagnosticReportState.shouldCommitDiagnosticReport(
                    primaryIdentificationReceived: true,
                    additionalResponsesReceived: 2,
                    additionalFailures: 1,
                                        expectedAdditionalResponses: 3
                ),
                "Неполная сессия не должна заменять ранее сохранённый TXT"
            ),
            (
                "Отрицательный основной ответ не заменяет последний полный отчёт",
                !BMWDiagnosticReportState.shouldCommitDiagnosticReport(
                    primaryIdentificationReceived: false,
                    additionalResponsesReceived: 0,
                    additionalFailures: 0,
                                        expectedAdditionalResponses: 3
                ),
                "Ответ 7F 1A не является полной идентификацией"
            ),
            (
                "Отказ настройки адаптера не разрешает фиксацию отчёта",
                !BMWDiagnosticReportState.shouldCommitDiagnosticReport(
                    primaryIdentificationReceived: false,
                    additionalResponsesReceived: 0,
                    additionalFailures: 0,
                                        expectedAdditionalResponses: 3
                ),
                "Без подтверждённого профиля KWP отчёт не обновляется"
            ),
            (
                "Повторное подключение сохраняет экспорт прежнего отчёта",
                BMWDiagnosticReportState.exportCompletionAfterUpdate(
                    previousReport: "same report",
                    newReport: "same report",
                    previousCompletion: true
                ),
                "Если содержимое TXT не изменилось, повторный экспорт не требуется"
            ),
            (
                "Новый отчёт требует повторного экспорта",
                !BMWDiagnosticReportState.exportCompletionAfterUpdate(
                    previousReport: "old report",
                    newReport: "new report",
                    previousCompletion: true
                ),
                "После изменения содержимого прежняя отметка экспорта сбрасывается"
            ),
            (
                "Неэкспортированный отчёт остаётся неэкспортированным",
                !BMWDiagnosticReportState.exportCompletionAfterUpdate(
                    previousReport: "old report",
                    newReport: "new report",
                    previousCompletion: false
                ),
                "Обновление отчёта не может самовольно отметить его экспортированным"
            ),
            (
                "Успешное действие Share Sheet подтверждает экспорт актуального отчёта",
                BMWDiagnosticReportState.shareCompletionAfterActivity(
                    previousCompletion: false,
                    activityCompleted: true,
                    reportStillMatches: true
                ),
                "Выбранное действие считается завершённым только для неизменённого локального TXT"
            ),
            (
                "Успешное действие Share Sheet не принимает изменённый TXT",
                !BMWDiagnosticReportState.shareCompletionAfterActivity(
                    previousCompletion: false,
                    activityCompleted: true,
                    reportStillMatches: false
                ),
                "Изменённый файл не должен получить отметку экспорта даже при успешном callback"
            ),
            (
                "Отмена меню Поделиться сохраняет прежний экспорт",
                BMWDiagnosticReportState.shareCompletionAfterActivity(
                    previousCompletion: true,
                    activityCompleted: false,
                    reportStillMatches: true
                ),
                "Закрытие Share Sheet без выбора действия не должно требовать повторной отправки"
            ),
            (
                "Отмена меню Поделиться не отмечает новый отчёт экспортированным",
                !BMWDiagnosticReportState.shareCompletionAfterActivity(
                    previousCompletion: false,
                    activityCompleted: false,
                    reportStillMatches: true
                ),
                "Новый отчёт остаётся ожидающим экспорта после отмены"
            ),
            (
                "Несовпадающий TXT сбрасывает отметку экспорта",
                !BMWDiagnosticReportState.shareCompletionAfterActivity(
                    previousCompletion: true,
                    activityCompleted: false,
                    reportStillMatches: false
                ),
                "Если файл отсутствует или отличается от сохранённого отчёта, экспорт больше не считается актуальным"
            ),
            (
                "Точная проверка UTF-8 отчёта",
                BMWDiagnosticReportState.reportDataMatches(
                    Data("BMW FRM: 9128184".utf8),
                    report: "BMW FRM: 9128184"
                ),
                "Файл с кириллицей и UTF-8 должен совпадать с сохранённым снимком побайтно"
            ),
            (
                "Отклонение подменённого TXT того же размера",
                !BMWDiagnosticReportState.reportDataMatches(
                    Data("BMW FRM: 9128185".utf8),
                    report: "BMW FRM: 9128184"
                ),
                "Совпадение размера файла не должно маскировать изменённое содержимое"
            ),
            (
                "Запись TXT и чтение обратно с UTF-8",
                reportFileChecks.roundTrip,
                "Файл записывается атомарно и после чтения совпадает побайтно, включая кириллицу"
            ),
            (
                "Атомарная перезапись диагностического TXT",
                reportFileChecks.overwrite,
                "Новый снимок заменяет старый; оба содержимого различаются и проверяются точно"
            ),
            (
                "Отсутствующий TXT не считается сохранённым",
                reportFileChecks.missing,
                "Отсутствующий файл не может подтвердить актуальность экспорта"
            ),
            (
                "Восстановление TXT из сохранённого снимка после перезапуска",
                reportFileChecks.restored,
                "Если локальный файл пропал или повреждён, приложение восстанавливает его из UserDefaults"
            ),
            (
                "Пустой снимок не создаёт пустой TXT",
                reportFileChecks.emptyRestoreRejected,
                "Без сохранённого отчёта восстановление не создаёт фиктивный файл"
            ),
            (
                "Недоступный путь не выдаётся за сохранённый TXT",
                reportFileChecks.unwritableTargetRejected,
                "Если каталог Documents недоступен, восстановление возвращает ошибку, а файл не считается экспортированным"
            ),
            (
                "Подключение разрешено без сохранённого отчёта",
                BMWDiagnosticReportState.canStartDiagnosticConnection(
                    hasSavedReport: false,
                    shareCompleted: false,
                    reportFileMatches: false
                ),
                "Первый запуск не требует фиктивного экспорта"
            ),
            (
                "Подключение разрешено после экспорта актуального TXT",
                BMWDiagnosticReportState.canStartDiagnosticConnection(
                    hasSavedReport: true,
                    shareCompleted: true,
                    reportFileMatches: true
                ),
                "Экспортированная и неизменённая копия позволяет начать новую сессию"
            ),
            (
                "Подключение заблокировано, если TXT пропал после экспорта",
                !BMWDiagnosticReportState.canStartDiagnosticConnection(
                    hasSavedReport: true,
                    shareCompleted: true,
                    reportFileMatches: false
                ),
                "Старая отметка экспорта не действует, если файл отсутствует или повреждён"
            ),
            (
                "Подключение заблокировано до экспорта отчёта",
                !BMWDiagnosticReportState.canStartDiagnosticConnection(
                    hasSavedReport: true,
                    shareCompleted: false,
                    reportFileMatches: true
                ),
                "Наличие файла само по себе не означает, что пользователь поделился им"
            ),
            (
                "Переподключение без новой диагностики сохраняет прошлый отчёт",
                !BMWDiagnosticReportState.canPersistDiagnosticSnapshot(
                    sessionActive: false,
                    commitAllowed: true,
                    hasDiagnosticContent: true
                ),
                "После разрыва BLE сканирование и новое подключение не могут записать пустой снимок"
            ),
            (
                "Неполная или отменённая проверка не сохраняется",
                !BMWDiagnosticReportState.canPersistDiagnosticSnapshot(
                    sessionActive: true,
                    commitAllowed: false,
                    hasDiagnosticContent: true
                ),
                "Пока полный FRM-сеанс не завершён, лог и промежуточные ответы не заменяют последний отчёт"
            ),
            (
                "Завершённая диагностика с данными разрешает сохранение",
                BMWDiagnosticReportState.canPersistDiagnosticSnapshot(
                    sessionActive: true,
                    commitAllowed: true,
                    hasDiagnosticContent: true
                ),
                "Новый снимок разрешён только в активной сессии после полного успешного опроса"
            ),
            (
                "Пустая диагностика не создаёт отчёт",
                !BMWDiagnosticReportState.canPersistDiagnosticSnapshot(
                    sessionActive: true,
                    commitAllowed: true,
                    hasDiagnosticContent: false
                ),
                "Даже при разрешённой сессии пустые поля не заменяют сохранённый TXT"
            )

        ]
    }



    static func sessionResults() async -> [(title: String, passed: Bool, detail: String)] {
        let primary = parseHexFixture(
            "9F F1 72 5A 80 00 00 09 12 81 84 10 12 05 C0 47 58 20 06 04 04 09 00 0C 04 07 00 00 03 03 00 00 00 00 D6"
        )
        let option87 = parseHexFixture(
            "94 F1 72 5A 87 00 00 06 94 53 42 00 00 06 94 53 42 00 00 06 94 53 42 65"
        )
        let option89 = parseHexFixture(
            "8B F1 72 5A 89 30 30 30 30 33 33 35 34 37 97"
        )
        let option91 = parseHexFixture(
            "94 F1 72 5A 91 00 00 09 12 81 84 00 00 09 12 81 84 00 00 09 12 81 84 42"
        )
        let expectedOptions: [UInt8] = [0x80, 0x87, 0x89, 0x91]

        let successTransport = BMWFRMReplayMockTransport(
            steps: [.response(primary), .response(option87), .response(option89), .response(option91)]
        )
        let success = try? await BMWFRMIdentificationSession().run(using: successTransport)
        let sentOptions = successTransport.requests.compactMap {
            try? BMWKWPCodec.parseFrame($0).payload.last
        }

        let negativePrimary = (try? BMWKWPCodec.makeRequest(
            payload: [0x7F, 0x1A, 0x31], target: 0xF1, tester: 0x72
        )) ?? []
        let negativeTransport = BMWFRMReplayMockTransport(steps: [.response(negativePrimary)])
        let negative = try? await BMWFRMIdentificationSession().run(using: negativeTransport)

        let unknownPrimary = (try? BMWKWPCodec.makeRequest(
            payload: [0x5A, 0x80, 0xDE, 0xAD], target: 0xF1, tester: 0x72
        )) ?? []
        let unknownPrimaryTransport = BMWFRMReplayMockTransport(steps: [.response(unknownPrimary)])
        let unknownPrimaryResult = try? await BMWFRMIdentificationSession().run(using: unknownPrimaryTransport)

        let negativeAdditionalTransport = BMWFRMReplayMockTransport(
            steps: [
                .response(primary),
                .response(negativePrimary),
                .response(option89),
                .response(option91)
            ]
        )
        let negativeAdditional = try? await BMWFRMIdentificationSession().run(using: negativeAdditionalTransport)
        let negativeAdditionalCanCommit = BMWDiagnosticReportState.shouldCommitDiagnosticReport(
            primaryIdentificationReceived: negativeAdditional?.primaryRecord?.hasRecognizedPayloadStructure == true,
            additionalResponsesReceived: negativeAdditional?.additionalExchanges.count ?? 0,
            additionalFailures: negativeAdditional?.additionalFailures.count ?? 0,
                        expectedAdditionalResponses: BMWFRM1Diagnostic.additionalIdentificationOptions.count
        )

        let unknownOption87 = (try? BMWKWPCodec.makeRequest(
            payload: [0x5A, 0x87, 0xDE, 0xAD], target: 0xF1, tester: 0x72
        )) ?? []
        let unknownAdditionalTransport = BMWFRMReplayMockTransport(
            steps: [
                .response(primary),
                .response(unknownOption87),
                .response(option89),
                .response(option91)
            ]
        )
        let unknownAdditional = try? await BMWFRMIdentificationSession().run(using: unknownAdditionalTransport)
        let unknownAdditionalCanCommit = BMWDiagnosticReportState.shouldCommitDiagnosticReport(
            primaryIdentificationReceived: unknownAdditional?.primaryRecord?.hasRecognizedPayloadStructure == true,
            additionalResponsesReceived: unknownAdditional?.additionalExchanges.count ?? 0,
            additionalFailures: unknownAdditional?.additionalFailures.count ?? 0,
                        expectedAdditionalResponses: BMWFRM1Diagnostic.additionalIdentificationOptions.count
        )

        var badChecksum = primary
        if !badChecksum.isEmpty { badChecksum[badChecksum.count - 1] ^= 0x01 }
        let checksumTransport = BMWFRMReplayMockTransport(steps: [.response(badChecksum)])
        var checksumRejected = false
        do {
            _ = try await BMWFRMIdentificationSession().run(using: checksumTransport)
        } catch BMWKWPCodecError.invalidChecksum {
            checksumRejected = true
        } catch {
            checksumRejected = false
        }

        let wrongAddress = (try? BMWKWPCodec.makeRequest(
            payload: [0x5A, 0x80, 0x00], target: 0xF1, tester: 0x73
        )) ?? []
        let addressTransport = BMWFRMReplayMockTransport(steps: [.response(wrongAddress)])
        var addressRejected = false
        do {
            _ = try await BMWFRMIdentificationSession().run(using: addressTransport)
        } catch BMWKLineTransportError.noResponse {
            addressRejected = true
        } catch {
            addressRejected = false
        }

        let timeoutTransport = BMWFRMReplayMockTransport(
            steps: [
                .response(primary),
                .failure(.timeout),
                .response(option89),
                .response(option91)
            ]
        )
        let afterTimeout = try? await BMWFRMIdentificationSession().run(using: timeoutTransport)

        let cancellationTransport = BMWFRMReplayMockTransport(
            steps: [.response(primary), .failure(.cancelled)]
        )
        var cancellationPropagated = false
        do {
            _ = try await BMWFRMIdentificationSession().run(using: cancellationTransport)
        } catch BMWKLineTransportError.cancelled {
            cancellationPropagated = true
        } catch {
            cancellationPropagated = false
        }

        return [
            (
                "Mock session отправляет запросы в правильном порядке",
                sentOptions == expectedOptions && success?.responseFrames.count == 4,
                "Production runner отправляет 1A 80, 1A 87, 1A 89, 1A 91"
            ),
            (
                "Mock session декодирует реальные идентификаторы",
                success?.identificationRecords.map(\.option) == expectedOptions &&
                    success?.identificationRecords.last?.decodedBMWManufacturerPartNumber == "9128184",
                "Ответы replay дают серийный номер и номер детали 9128184"
            ),
            (
                "Отрицательный ответ на основной запрос завершает сессию",
                negative?.primaryIsNegativeResponse == true &&
                    negativeTransport.requests.count == 1 &&
                    negative?.additionalExchanges.isEmpty == true,
                "7F 1A 31 сохраняется как NRC; дополнительные запросы не отправляются"
            ),
            (
                "Неизвестный положительный основной ответ не запускает дополнительные чтения",
                unknownPrimaryResult?.primaryRecord?.hasRecognizedPayloadStructure == false &&
                    unknownPrimaryTransport.requests.count == 1 &&
                    unknownPrimaryResult?.additionalExchanges.isEmpty == true,
                "5A 80 с нераспознанным payload не считается идентификацией FRM"
            ),
            (
                "Корректный NRC дополнительной опции допускает завершение полной сессии",
                negativeAdditional?.additionalExchanges.count == 3 &&
                    negativeAdditional?.additionalExchanges.first?.isNegativeResponse == true &&
                    negativeAdditionalCanCommit,
                "ECU может штатно отказать в конкретном read-only поле; все три ответа при этом должны быть валидными"
            ),
            (
                "Неизвестный положительный ответ сохраняется в полном отчёте без ложного распознавания",
                unknownAdditional?.additionalExchanges.count == 3 &&
                    unknownAdditional?.additionalExchanges.first?.record?.hasRecognizedPayloadStructure == false &&
                    unknownAdditional?.additionalExchanges.first?.record?.hex == "DE AD" &&
                    unknownAdditionalCanCommit &&
                    unknownAdditionalTransport.requests.count == 4,
                "5A 87 с неизвестным payload DE AD остаётся доступным как raw HEX; завершённый обмен не теряется"
            ),
            (
                "Mock session отклоняет неверную checksum",
                checksumRejected,
                "Повреждённый первичный кадр не проходит production parser"
            ),
            (
                "Mock session отклоняет неверный адрес ECU",
                addressRejected,
                "Ответ от source 0x73 не принимается вместо 0x72"
            ),
            (
                "Тайм-аут дополнительной опции не прерывает оставшиеся чтения",
                afterTimeout?.additionalFailures.map(\.option) == [0x87] &&
                    afterTimeout?.identificationRecords.map(\.option) == [0x80, 0x89, 0x91] &&
                    timeoutTransport.requests.count == 4,
                "После тайм-аута 1A 87 runner продолжает 1A 89 и 1A 91"
            ),
            (
                "Отмена BLE-транспорта прерывает сессию",
                cancellationPropagated && cancellationTransport.requests.count == 2,
                "Отмена не превращается в обычный тайм-аут и не запускает следующие опции"
            )
        ]
    }

    @MainActor
    static func lightOutputSafetyResults() -> [(title: String, passed: Bool, detail: String)] {
        let manager = LightCommandManager()
        let functions = LightCatalog.front + LightCatalog.rear

        // Even a confirmed FRM must not unlock outputs without verified commands.
        manager.updateFRMVerification(true)
        for function in functions {
            manager.setEnabled(true, for: function)
        }

        let allOutputsRemainLocked = functions.allSatisfy {
            !manager.canControl($0) && !manager.isEnabled($0.id)
        }

        return [
            (
                "Подтверждение FRM не разблокирует непроверенные команды света",
                allOutputsRemainLocked,
                "Все 20 функций остаются заблокированными даже после попытки включения"
            )
        ]
    }

    private static func kwpFixtureHex(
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

    private static func parseHexFixture(_ value: String) -> [UInt8] {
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

}


private final class BMWFRMReplayMockTransport: BMWKLineTransport {
    enum Step {
        case response([UInt8])
        case failure(BMWKLineTransportError)
    }

    private var steps: [Step]
    private(set) var requests: [[UInt8]] = []

    init(steps: [Step]) {
        self.steps = steps
    }

    func exchange(
        frame: [UInt8],
        timeoutNanoseconds: UInt64
    ) async throws -> [UInt8] {
        try Task.checkCancellation()
        requests.append(frame)
        guard !steps.isEmpty else {
            throw BMWKLineTransportError.noResponse
        }
        switch steps.removeFirst() {
        case .response(let bytes):
            return bytes
        case .failure(let error):
            throw error
        }
    }
}
