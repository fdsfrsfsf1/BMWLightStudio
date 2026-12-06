
import Foundation

extension BluetoothManager {

    var fullDiagnosticReport: String {
        var sections: [String] = []

        let assessment = BMWProtocolAssessment.evaluate(
            log: obdLog,
            isBluetoothConnected: isConnected,
            isAdapterReady: obdReady
        )

        let frmStatus: String
        switch assessment.frm {
        case .unavailable: frmStatus = "НЕ ПОДТВЕРЖДЕНО"
        case .detected: frmStatus = "ОБНАРУЖЕНО"
        case .confirmed: frmStatus = "ОТВЕТ ECU ПОДТВЕРЖДЁН"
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
        
        sections.append("""
        ================= ИТОГОВЫЙ СТАТУС =================

        BLE: \(isConnected ? "ПОДКЛЮЧЁН" : "НЕ ПОДКЛЮЧЁН")
        Транспорт 18F0: \(obdReady ? "ГОТОВ" : "НЕ ГОТОВ")
        Ответ ECU 0x72: \(frmStatus)
        Семейство FRM: НЕ ПОДТВЕРЖДЕНО
        \(assessment.frmIdentityDetails)
        Результат: \(assessment.summary)
        \(assessment.frmDetails)
        Управление светом: НЕ РЕАЛИЗОВАНО

        ==================================================
        КОНЕЦ ОТЧЁТА
        ==================================================
        """)

        return sections.joined(separator: "\n")
    }
}
