
import SwiftUI

struct BMWDiagnosticTransportView: View {

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                header

                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("Проверенные интерфейсы")

                    DiagnosticTransportRow(
                        title: "ELM327 v2.2",
                        subtitle: "Bluetooth-адаптер отвечает на AT-команды",
                        status: "Работает",
                        statusColor: .green,
                        symbol: "checkmark.circle.fill"
                    )

                    DiagnosticTransportRow(
                        title: "OBD-II",
                        subtitle: "Получен положительный ответ на запрос 0100",
                        status: "Подтверждён",
                        statusColor: .green,
                        symbol: "checkmark.circle.fill"
                    )

                    DiagnosticTransportRow(
                        title: "ISO 14230-4 KWP FAST",
                        subtitle: "Адаптер автоматически выбрал протокол A5",
                        status: "Подтверждён",
                        statusColor: .green,
                        symbol: "checkmark.circle.fill"
                    )
                }

                Divider()

                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("BMW-интерфейсы")

                    DiagnosticTransportRow(
                        title: "vLinker Native BLE",
                        subtitle: "Обнаружены отдельный GATT-сервис и характеристика",
                        status: "Обнаружен",
                        statusColor: .blue,
                        symbol: "dot.radiowaves.left.and.right"
                    )

                    DiagnosticTransportRow(
                        title: "Native-характеристика",
                        subtitle: "Чтение выполнено, полезных данных не получено. Протокол неизвестен",
                        status: "Не изучена",
                        statusColor: .orange,
                        symbol: "questionmark.circle"
                    )

                    DiagnosticTransportRow(
                        title: "BMW D-Bus",
                        subtitle: "Доступ к диагностической шине автомобиля пока не подтверждён",
                        status: "Не проверен",
                        statusColor: .orange,
                        symbol: "exclamationmark.circle"
                    )

                    DiagnosticTransportRow(
                        title: "FRM1",
                        subtitle: "Блок света ещё не обнаружен и не идентифицирован",
                        status: "Не найден",
                        statusColor: .orange,
                        symbol: "exclamationmark.circle"
                    )
                }

                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle("Результаты последней проверки")

                    EvidenceCard(
                        title: "Адаптер",
                        value: "ELM327 v2.2",
                        detail: "Прошивка 5.4.3 · Hardware 1.2"
                    )

                    EvidenceCard(
                        title: "Выбранный протокол",
                        value: "A5 · ISO 14230-4 KWP FAST",
                        detail: "Определён после стандартного OBD-запроса"
                    )

                    EvidenceCard(
                        title: "OBD-запрос",
                        value: "0100",
                        detail: "Получен положительный ответ с данными 41 00"
                    )

                    EvidenceCard(
                        title: "Native BLE",
                        value: "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2",
                        detail: "Характеристика BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F обнаружена. Ответ на чтение пустой."
                    )
                }

                warningCard

                Text("Данные основаны на диагностическом отчёте от 29.11.2026. При повторном подключении результаты могут отличаться.")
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

            Text("BMW E90 · 05/2006 · FRM1")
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

            Text("Ответ KWP FAST подтверждает работу стандартного OBD-доступа, но не доказывает доступ к BMW D-Bus или блоку FRM.")

            Text("Приложение пока не отправляет команды управления светом и не записывает данные в неизвестные характеристики адаптера.")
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

private struct EvidenceCard: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .textSelection(.enabled)

            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 13))
    }
}
