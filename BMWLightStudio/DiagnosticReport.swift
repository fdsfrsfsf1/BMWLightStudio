
import Foundation

extension BluetoothManager {

    var fullDiagnosticReport: String {
        var sections: [String] = []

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
        
        sections.append("""
        ================= ПРОВЕРЕННЫЕ KWP-КАДРЫ =================

        \(frmResponseFrames.isEmpty
            ? "Нет сохранённых кадров"
            : frmResponseFrames.enumerated().map { index, frame in
                "Кадр \(index + 1): \(frame)"
            }.joined(separator: "\n"))

        """)

        sections.append("""
        ================= ИТОГОВЫЙ СТАТУС =================

        BLE: \(isConnected ? "ПОДКЛЮЧЁН" : "НЕ ПОДКЛЮЧЁН")
        Транспорт 18F0: \(obdReady ? "ГОТОВ" : "НЕ ГОТОВ")
        Ответ адреса 0x72: \(frmAddressResponded ? "ПОЛУЧЕН" : "НЕ ПОЛУЧЕН")
        Контрольная сумма KWP: \(frmChecksumValidated ? "ПРОВЕРЕНА" : "НЕ ПРОВЕРЕНА")
        Данные ответа 1A 80: \(frmIdentificationDataHex.isEmpty ? "НЕТ" : frmIdentificationDataHex)
        Номер аппаратной части производителя (1A 91): \(frmIdentificationRecords.first(where: { $0.option == 0x91 })?.decodedBMWManufacturerPartNumber ?? "НЕ РАСПОЗНАН")
        Начальное поле номера BMW (1A 80): \(frmIdentificationRecords.first(where: { $0.option == 0x80 })?.leadingBMWPartNumberCandidate ?? "НЕ РАСПОЗНАНО")
        Совпадение номера 1A 80 и 1A 91: \(
            frmIdentificationRecords.first(where: { $0.option == 0x80 })?.corroboratesKnownBMWFRMPartNumber == true &&
            frmIdentificationRecords.first(where: { $0.option == 0x91 })?.confirmsKnownBMWFRMPartNumber == true
                ? "ДА"
                : "НЕТ / НЕДОСТАТОЧНО ДАННЫХ"
        )
        Длина данных идентификации: \(frmIdentificationByteCount) байт
        ASCII-представление: \(frmIdentificationASCII.isEmpty ? "НЕТ" : frmIdentificationASCII)
        Дополнительные идентификаторы:
        \(frmIdentificationRecords.filter { $0.option != 0x80 }.map { "1A \($0.id) \($0.title): \($0.hex) | ASCII: \($0.printableASCII)" }.joined(separator: "\n"))
        Идентификатор FRM: \(frmIdentityConfirmed ? "ПОДТВЕРЖДЁН" : "НЕ ПОДТВЕРЖДЁН")
        Статус: \(frmProbeStatus)
        Управление светом: НЕ РЕАЛИЗОВАНО

        ==================================================
        КОНЕЦ ОТЧЁТА
        ==================================================
        """)

        return sections.joined(separator: "\n")
    }
}
