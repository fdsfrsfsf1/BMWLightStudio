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
                        subtitle: "Подключение через CoreBluetooth. Фактическое состояние отображается на главном экране.",
                        status: "Проверяется при подключении",
                        statusColor: .orange,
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
                        subtitle: "Профиль ATSP5 проверяется по ответам ATSP5, ATST40, ATDP и ATDPN. Это не доказывает доступ к BMW ECU.",
                        status: "Профиль требует проверки",
                        statusColor: .orange,
                        symbol: "arrow.left.arrow.right"
                    )
                }

                Divider()

                VStack(alignment: .leading, spacing: 14) {
                    sectionTitle("BMW ДИАГНОСТИКА")

                    DiagnosticTransportRow(
                        title: "KWP адрес FRM-кандидата",
                        subtitle: "0x72 → tester 0xF1. Это проверяемая конфигурация, а не гарантированный адрес конкретного автомобиля.",
                        status: "Не подтверждён автомобилем",
                        statusColor: .orange,
                        symbol: "questionmark.circle"
                    )

                    DiagnosticTransportRow(
                        title: "Сервис идентификации",
                        subtitle: "1A 80, запрос только на чтение. Ответ проверяется по длине кадра, контрольной сумме и адресам.",
                        status: "Read-only probe",
                        statusColor: .blue,
                        symbol: "doc.text.magnifyingglass"
                    )

                    DiagnosticTransportRow(
                        title: "FRM1",
                        subtitle: "Идентификация считается подтверждённой только при положительном ответе и явном идентификаторе FRM в данных ответа.",
                        status: "Ожидает проверки",
                        statusColor: .orange,
                        symbol: "cpu"
                    )
                }

                warningCard

                Text("Экран описывает реализованный диагностический путь. Он не является отчётом о текущем соединении и не заменяет проверку на автомобиле.")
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

            Text("BMW E90 · 05/2006 · профиль FRM-кандидата")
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

            Text("Ответ адаптера и успешная настройка ATSP5 не означают, что блок FRM доступен.")

            Text("Даже ответ от адреса 0x72 не доказывает тип ECU без идентификационных данных. Команды управления светом остаются заблокированными.")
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
