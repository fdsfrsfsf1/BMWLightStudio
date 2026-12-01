import SwiftUI

struct BMWDiagnosticTransportView: View {

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("ТЕКУЩАЯ АРХИТЕКТУРА")

                    DiagnosticTransportRow(
                        title: "vLinker BLE",
                        subtitle: "CoreBluetooth обнаружил vLinker BM-IOS; характеристики 2AF0 (Notify) и 2AF1 (Write) успешно использованы в реальном обмене.",
                        status: "Проверено на автомобиле",
                        statusColor: .green,
                        symbol: "dot.radiowaves.left.and.right"
                    )

                    DiagnosticTransportRow(
                        title: "ELM327",
                        subtitle: "Команды настройки отправляются по BLE UART. Ответы собираются до приглашения >.",
                        status: "Канал адаптера",
                        statusColor: .blue,
                        symbol: "terminal"
                    )

                    DiagnosticTransportRow(
                        title: "KWP Fast Init",
                        subtitle: "На автомобиле подтверждён профиль ATSP5: ATDP вернул ISO 14230-4 (KWP FAST), ATDPN — 5.",
                        status: "Проверено на BMW E90",
                        statusColor: .green,
                        symbol: "arrow.left.arrow.right"
                    )
                }

                Divider()

                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("BMW ДИАГНОСТИКА")

                    DiagnosticTransportRow(
                        title: "Адрес блока FRM",
                        subtitle: "0x72 → tester 0xF1. Получены корректные ответы ECU с совпадающими адресами и проверенной контрольной суммой.",
                        status: "Подтверждён на BMW E90",
                        statusColor: .green,
                        symbol: "checkmark.circle.fill"
                    )

                    DiagnosticTransportRow(
                        title: "Идентификация ECU",
                        subtitle: "1A 80, 1A 87, 1A 89 и 1A 91. Номер 9128184 совпал в 1A 80 и 1A 91; 1A 91 содержит три одинаковые группы.",
                        status: "FRM 9128184 подтверждён",
                        statusColor: .green,
                        symbol: "doc.text.magnifyingglass"
                    )

                    DiagnosticTransportRow(
                        title: "BMW FRM",
                        subtitle: "Аппаратный номер BMW 9128184 (OEM 61359128184) подтверждён ответом 1A 91 и дополнительно совпал с начальным полем 1A 80. Точный программный вариант ещё не установлен.",
                        status: "Идентификация подтверждена",
                        statusColor: .green,
                        symbol: "cpu"
                    )
                }

                        VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("СЛЕДУЮЩИЕ ЭТАПЫ")

                    DiagnosticTransportRow(
                        title: "Память ошибок FRM",
                        subtitle: "Нужно подтвердить поддерживаемую блоком процедуру чтения и формат записей. Запросы чтения пока не отправляются.",
                        status: "Не реализовано",
                        statusColor: .orange,
                        symbol: "doc.text"
                    )

                    DiagnosticTransportRow(
                        title: "Параметры и состояния",
                        subtitle: "Нужны проверенные диагностические идентификаторы для выключателей, выходов и контроля коротких замыканий.",
                        status: "Не реализовано",
                        statusColor: .orange,
                        symbol: "waveform.path"
                    )

                    DiagnosticTransportRow(
                        title: "Активация и кодирование",
                        subtitle: "Остаются заблокированными до подтверждения точной версии FRM, адресации, условий безопасности и процедур восстановления.",
                        status: "Заблокировано",
                        statusColor: .red,
                        symbol: "lock.fill"
                    )
                }

                warningCard

                Text("Экран показывает результаты последней подтверждённой проверки на BMW E90. Он не отображает текущее состояние BLE-соединения и не заменяет новый диагностический отчёт.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(18)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Интерфейсы")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BMW Light Studio")
                .font(.title2.bold())

            Text("Диагностическая инфраструктура")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("BMW E90 · 05/2006 · FRM 9128184 · проверено на автомобиле")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
    }

    private var warningCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Важно", systemImage: "info.circle.fill")
                .font(.headline)
                .foregroundStyle(.orange)

            Text("На тестовой BMW E90 связь с адресом 0x72 и идентификация аппаратного номера FRM 9128184 подтверждены реальными KWP-ответами.")

            Text("Это подтверждает идентификацию аппаратной части, но не точную программную модификацию, память ошибок или поддержку отдельных функций. Чтение ошибок и параметров ещё не реализовано; команды управления светом остаются заблокированными.")
        }
        .font(.subheadline)
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.headline)
    }
}

private struct DiagnosticTransportRow: View {
    let title: String
    let subtitle: String
    let status: String
    let statusColor: Color
    let symbol: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 19))
                .foregroundStyle(statusColor)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 13))
    }
}
