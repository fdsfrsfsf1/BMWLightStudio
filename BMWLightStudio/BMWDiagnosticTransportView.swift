import SwiftUI

struct BMWDiagnosticTransportView: View {
    @ObservedObject var manager: BluetoothManager

    private var hasAddressedECUResponse: Bool {
        manager.ecuIdentificationRecords.contains {
            $0.hasValidAddressedKWPFrame
        }
    }

    private var hasConfirmedFRMIdentity: Bool {
        manager.ecuIdentificationRecords.contains {
            $0.confirmsKnownBMWFRMPartNumber
        }
    }

    private var nativeChannelDetected: Bool {
        manager.gattDetails.contains {
            $0.localizedCaseInsensitiveContains("BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F")
        }
    }

    private var recentStatusRecords: [BMWFRM87ServiceRecord] {
        Array(manager.frm87ServiceRecords.filter {
            $0.command.hasPrefix("STATUS_")
        }.suffix(3).reversed())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("BMW LIGHT STUDIO")
                        .font(.caption.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(.secondary)

                    Text("Диагностические интерфейсы")
                        .font(.title2.bold())

                    Text("Текущие данные подключения, без заранее заданных результатов")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                section("АДАПТЕР") {
                    evidenceRow(
                        "BLE",
                        value: manager.isConnected ? "Подключён" : "Не подключён",
                        good: manager.isConnected
                    )
                    evidenceRow(
                        "Устройство",
                        value: manager.adapterName.isEmpty ? "Не определено" : manager.adapterName,
                        good: manager.isConnected
                    )
                    evidenceRow(
                        "OBD-транспорт 18F0",
                        value: manager.obdReady ? "Готов" : "Не готов",
                        good: manager.obdReady
                    )
                    evidenceRow(
                        "BMW GT1 / KWP Fast Init",
                        value: manager.bmwGT1ProfileReady ? "Профиль настроен" : "Не подтверждён",
                        good: manager.bmwGT1ProfileReady
                    )
                }

                section("ОТВЕТ ЭБУ") {
                    evidenceRow(
                        "Адрес ECU 0x72",
                        value: hasAddressedECUResponse ? "Ответ с проверенным KWP-кадром" : "Не подтверждён",
                        good: hasAddressedECUResponse
                    )
                    evidenceRow(
                        "Идентификация FRM",
                        value: hasConfirmedFRMIdentity ? "OEM 61359128184 · FRM_87" : "Не подтверждена",
                        good: hasConfirmedFRMIdentity
                    )
                    Text("Ответ ECU по адресу 0x72 и аппаратная идентификация FRM учитываются отдельно. Сам факт настройки KWP не означает, что блок света найден.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                section("GATT / BLE") {
                    if manager.gattDetails.isEmpty {
                        Text("Данные GATT появятся после подключения адаптера.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(manager.gattDetails.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                                .foregroundStyle(.secondary)
                        }
                    }

                    evidenceRow(
                        "Дополнительная native-характеристика",
                        value: nativeChannelDetected ? "Обнаружена в GATT; протокол не изучен" : "Не обнаружена",
                        good: false
                    )
                }

                section("ПОСЛЕДНИЕ READ-ONLY ЗАПРОСЫ FRM_87") {
                    if recentStatusRecords.isEmpty {
                        Text("Запросы статусов ещё не выполнялись.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(recentStatusRecords.enumerated()), id: \.offset) { _, record in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(record.command)
                                        .font(.caption.weight(.semibold))
                                    Spacer()
                                    Text(record.status.rawValue)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Text("Запрос: \(record.requestHex.isEmpty ? "—" : record.requestHex)")
                                Text("Ответ: \(record.payloadHex.isEmpty ? "—" : record.payloadHex)")
                                Text(record.rawStatusEvidence?.structureDescription ?? "Структура не распознана")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label("Экспериментальный режим FRM_87", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                    Text("Доступен только отдельный импульс ON → OFF на 1 секунду для подтверждённого FRM_87. Постоянные переключатели, сброс короткого замыкания, кодирование и программирование заблокированы. Неизвестные данные native BLE не отправляются.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(18)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Интерфейсы")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func evidenceRow(
        _ title: String,
        value: String,
        good: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.subheadline)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(good ? .green : .secondary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}
