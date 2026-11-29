
import SwiftUI

struct BMWECUDiscoveryView: View {
    @StateObject private var discovery = BMWECUDiscovery()

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Обнаружение блоков")
                            .font(.headline)

                        Spacer()

                        statusBadge
                    }

                    HStack(spacing: 20) {
                        statistic(
                            title: "Найдено",
                            value: discovery.detectedCount
                        )

                        statistic(
                            title: "Опознано",
                            value: discovery.identifiedCount
                        )
                    }

                    Text("Поиск блоков FRM, JBE и других электронных модулей автомобиля.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }

            Section("Электронные блоки") {
                ForEach(discovery.controlUnits) { ecu in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ecu.name)
                                    .font(.headline)

                                Text(ecu.description)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            ecuStatus(ecu.status)
                        }

                        if let address = ecu.diagnosticAddress {
                            detailRow(
                                title: "Адрес",
                                value: address
                            )
                        }

                        if let identification = ecu.identification {
                            detailRow(
                                title: "Идентификация",
                                value: identification
                            )
                        }

                        if let response = ecu.lastResponse {
                            detailRow(
                                title: "Ответ",
                                value: response
                            )
                        }
                    }
                    .padding(.vertical, 5)
                }
            }

            Section("Журнал") {
                if discovery.events.isEmpty {
                    Text("Событий пока нет")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(discovery.events) { event in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.message)
                                .font(.subheadline)

                            Text(event.date.formatted(
                                date: .omitted,
                                time: .standard
                            ))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }

            Section {
                Text("Реальное обнаружение ECU ещё не подключено. Положительные ответы OBD PID 00 подтверждают связь с диагностической сетью, но не идентифицируют FRM.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Блоки автомобиля")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Сбросить") {
                    discovery.resetDiscovery()
                }
            }
        }
    }

    private var statusBadge: some View {
        Text(discovery.isSearching ? "Поиск" : "Ожидание")
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                discovery.isSearching
                    ? Color.orange.opacity(0.15)
                    : Color.secondary.opacity(0.12)
            )
            .foregroundStyle(
                discovery.isSearching ? .orange : .secondary
            )
            .clipShape(Capsule())
    }

    private func statistic(
        title: String,
        value: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(value)")
                .font(.title2.weight(.semibold))
                .monospacedDigit()

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func ecuStatus(
        _ status: BMWECUDiscoveryStatus
    ) -> some View {
        Text(statusTitle(status))
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(statusColor(status).opacity(0.12))
            .foregroundStyle(statusColor(status))
            .clipShape(Capsule())
    }

    private func statusTitle(
        _ status: BMWECUDiscoveryStatus
    ) -> String {
        switch status {
        case .notChecked:
            return "Не проверен"
        case .searching:
            return "Поиск"
        case .detected:
            return "Обнаружен"
        case .identified:
            return "Опознан"
        case .unavailable:
            return "Недоступен"
        case .error:
            return "Ошибка"
        }
    }

    private func statusColor(
        _ status: BMWECUDiscoveryStatus
    ) -> Color {
        switch status {
        case .notChecked:
            return .secondary
        case .searching:
            return .orange
        case .detected:
            return .blue
        case .identified:
            return .green
        case .unavailable:
            return .secondary
        case .error:
            return .red
        }
    }

    private func detailRow(
        title: String,
        value: String
    ) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundStyle(.secondary)

            Spacer()

            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.caption)
    }
}
