
import Foundation

extension BluetoothManager {

    var fullDiagnosticReport: String {
        var sections: [String] = []

        let assessment = BMWProtocolAssessment.evaluate(
            log: obdLog,
            isBluetoothConnected: isConnected,
            isAdapterReady: obdReady,
            identificationRecords: ecuIdentificationRecords
        )

        let frmStatus: String
        switch assessment.frm {
        case .unavailable: frmStatus = "НЕ ПОДТВЕРЖДЕНО"
        case .detected: frmStatus = "ОБНАРУЖЕНО"
        case .confirmed: frmStatus = "ОТВЕТ ECU ПОДТВЕРЖДЁН"
        }

        let frmIdentityStatus: String
        switch assessment.frmIdentity {
        case .unavailable: frmIdentityStatus = "НЕ ПОДТВЕРЖДЕНО"
        case .detected: frmIdentityStatus = "КАНДИДАТ 9128184"
        case .confirmed: frmIdentityStatus = "ПОДТВЕРЖДЁН OEM 61359128184"
        }

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "ru_RU")
        dateFormatter.dateFormat = "dd.MM.yyyy HH:mm:ss"

        sections.append("""
        ==================================================
        BMW LIGHT STUDIO
        ПОЛНЫЙ ДИАГНОСТИЧЕСКИЙ ОТЧЁТ
        ==================================================

        Дата формирования: \(dateFormatter.string(from: Date()))

        """)
        
        sections.append("""
        ================= СОЕДИНЕНИЕ =================

        Адаптер: \(adapterName)
        Состояние: \(stateText)
        BLE подключён: \(isConnected ? "ДА" : "НЕТ")
        OBD-канал готов: \(obdReady ? "ДА" : "НЕТ")
        Диагностика выполняется: \(obdTestRunning ? "ДА" : "НЕТ")

        """)
        
        sections.append("""
        ================= ДОПОЛНИТЕЛЬНЫЙ КАНАЛ =================

        Отдельный BMW native-канал не использовался в этой диагностической сессии.

        """)
        
        sections.append("""
        ================= ИНФОРМАЦИЯ АДАПТЕРА =================

        \(adapterName.isEmpty ? "Информация не получена" : adapterName)

        """)
        
        sections.append("""
        ================= НАЙДЕННЫЕ УСТРОЙСТВА =================

        \(discoveredNames.isEmpty
            ? "Нет данных"
            : discoveredNames.joined(separator: "\n"))

        """)
        
        sections.append("""
        ================= GATT / BLE =================

        \(gattDetails.isEmpty
            ? "Нет данных"
            : gattDetails.joined(separator: "\n"))

        """)
        
        sections.append("""
        ================= ПОЛНЫЙ ЖУРНАЛ ОБМЕНА =================

        \(obdLog.isEmpty
            ? "Журнал пуст"
            : obdLog.joined(separator: "\n"))

        """)
        
        let identificationLines = ecuIdentificationRecords.isEmpty
            ? "Запросы идентификации в этой сессии не выполнялись."
            : ecuIdentificationRecords.map { record in
                """
                Запрос: \(record.command)
                Статус: \(record.status.rawValue)
                Время: \(record.timestamp)
                Время ответа адаптера: \(record.durationMilliseconds.map { "\($0) мс" } ?? "не измерено")
                Адреса: target \(record.targetAddress.map { String(format: "%02X", $0) } ?? "—") / source \(record.sourceAddress.map { String(format: "%02X", $0) } ?? "—")
                Контрольная сумма: \(record.checksumValid ? "ПРОВЕРЕНА" : "НЕ ПОДТВЕРЖДЕНА")
                KWP HEX: \(record.rawFrameHex.isEmpty ? "нет корректного кадра" : record.rawFrameHex)
                Тип поля: \(record.identification?.title ?? "структура не распознана")
                Данные идентификатора HEX: \(record.identifierHex.isEmpty ? "нет" : record.identifierHex)
                Данные идентификатора ASCII (только справочно): \(record.identifierASCII.isEmpty ? "нет" : record.identifierASCII)
                Номер BMW: \(record.decodedBMWManufacturerPartNumber ?? record.leadingBMWPartNumberCandidate ?? "не распознан")
                Аппаратный номер ECU (1A 87): \(record.decodedECUHardwareNumber ?? "не распознан")
                Серийный номер поставщика (1A 89): \(record.decodedSupplierSerial ?? "не распознан")
                Ответ адаптера: \(record.rawResponse.isEmpty ? "нет" : record.rawResponse)
                """
            }.joined(separator: "\n\n")

        sections.append("""
        ================= РЕЗУЛЬТАТЫ ECU IDENTIFICATION =================

        \(identificationLines)

        """)

        let channelMappingLines = LightCatalog.all.map { function in
            let channels = function.frm87LampReferenceIDs.isEmpty
                ? "не сопоставлен"
                : function.frm87LampReferenceIDs.map { String(format: "0x%02X", $0) }.joined(separator: ", ")
            return "\(function.title): \(channels)"
        }.joined(separator: "\n")

        sections.append("""
        ================= FRM_87 LAMPNRTEXTE · СПРАВОЧНАЯ КАРТА =================

        \(channelMappingLines)

        Важно: это документированные аргументы ORT для задания STEUERN_LAMPEN_DIGITAL, а не индексы записей live-статуса FRM_87.
        Справочные аргументы ON/OFF документированы для FRM_87, но приложение не отправляет команды управления: исходное состояние каждого выхода пока нельзя надёжно декодировать и восстановить.

        """)

        let frm87StatusServiceLines = frm87ServiceRecords
            .filter { $0.command.hasPrefix("STATUS_") }
            .map { record in
                """
                \(record.command)
                Request HEX: \(record.requestHex.isEmpty ? "нет" : record.requestHex)
                Статус: \(record.status.rawValue)
                Время ответа: \(record.durationMilliseconds.map { "\($0) мс" } ?? "не измерено")
                Адреса: target=\(record.targetAddress.map { String(format: "0x%02X", $0) } ?? "—") / source=\(record.sourceAddress.map { String(format: "0x%02X", $0) } ?? "—")
                Checksum: \(record.checksumValid ? "OK" : "не подтверждена")
                Расшифровка каналов: ОТКЛЮЧЕНА (формат FRM_87 не подтверждён)
                Ответ адаптера: \(record.rawResponse.isEmpty ? "нет" : record.rawResponse)
                KWP frame HEX: \(record.rawFrameHex.isEmpty ? "нет" : record.rawFrameHex)
                Payload HEX: \(record.payloadHex.isEmpty ? "нет" : record.payloadHex)
                Структура RAW: \(record.rawStatusEvidence?.structureDescription ?? "не распознана")
                Индексированные RAW-значения: \(record.rawStatusEvidence?.indexedRecordsSummary ?? "нет")
                Непрозрачный остаток HEX: \(record.rawStatusEvidence?.opaqueBytesHex ?? "нет")
                """
            }.joined(separator: "\n")

        let frm87ControlServiceLines = frm87ServiceRecords
            .filter { !$0.command.hasPrefix("STATUS_") }
            .map { record in
                """
                \(record.command)
                Request HEX: \(record.requestHex.isEmpty ? "нет" : record.requestHex)
                Статус: \(record.status.rawValue)
                Время ответа: \(record.durationMilliseconds.map { "\($0) мс" } ?? "не измерено")
                Адреса: target=\(record.targetAddress.map { String(format: "0x%02X", $0) } ?? "—") / source=\(record.sourceAddress.map { String(format: "0x%02X", $0) } ?? "—")
                Checksum: \(record.checksumValid ? "OK" : "не подтверждена")
                Результат / примечание: \(record.rawResponse.isEmpty ? "нет" : record.rawResponse)
                Payload HEX: \(record.payloadHex.isEmpty ? "нет" : record.payloadHex)
                """
            }.joined(separator: "\n")

        let lampStatusLines = LightCatalog.all.map { function in
            "\(function.title): \(lampStatusSummary(for: function) ?? "статус недоступен")"
        }.joined(separator: "\n")

        sections.append("""
        ================= FRM_87 · STATUS READOUT =================

        \(frm87StatusServiceLines.isEmpty ? "Запросы статусов FRM_87 ещё не выполнялись." : frm87StatusServiceLines)

        Состояние функций:
        \(lampStatusLines)

        В этом разделе только ReportCurrentState. Экспериментальные импульсы ON/OFF отражаются отдельно ниже. Сброс короткого замыкания не выполняется.

        """)

        sections.append("""
        ================= FRM_87 · OUTPUT TEST =================

        \(frm87ControlServiceLines.isEmpty ? "Тесты ламп ещё не запускались." : frm87ControlServiceLines)

        Результат последнего теста:
        \(lastLampTestMessage)
        Блокировка безопасности: \(frm87OutputSafetyLockout ? "АКТИВНА" : "не активна")

        Постоянное управление исполнительными выходами: ЗАБЛОКИРОВАНО.
        Отдельно доступен экспериментальный импульс ON на 1 секунду → OFF → ReturnControlToECU для FRM_87 после проверки идентификации и транспорта.
        Это не подтверждённая функция: физический результат нужно оценивать визуально. При неподтверждённом OFF или возврате управления включается блокировка безопасности.

        """)

        sections.append("""
        ================= ИТОГОВЫЙ СТАТУС =================

        BLE: \(isConnected ? "ПОДКЛЮЧЁН" : "НЕ ПОДКЛЮЧЁН")
        Транспорт 18F0: \(obdReady ? "ГОТОВ" : "НЕ ГОТОВ")
        Ответ ECU 0x72: \(frmStatus)
        Аппаратная идентификация FRM: \(frmIdentityStatus)
        \(assessment.frmIdentityDetails)
        Результат: \(assessment.summary)
        \(assessment.frmDetails)
        Управление исполнительными выходами FRM_87: ПОЛНОСТЬЮ ЗАБЛОКИРОВАНО до декодирования исходного состояния и проверки безопасного восстановления.

        ==================================================
        КОНЕЦ ОТЧЁТА
        ==================================================
        """)

        return sections.joined(separator: "\n")
    }
}
