import SwiftUI

struct BMWECUDiscoveryView: View {
    @ObservedObject var manager: BluetoothManager

    private let otherModules: [(String, String)] = [
        ("JBE", "Junction Box Electronics"),
        ("CAS", "Car Access System"),
        ("DME", "Блок управления двигателем"),
        ("EGS", "Блок управления коробкой передач"),
        ("DSC", "Система стабилизации"),
        ("KOMBI", "Комбинация приборов")
    ]

    private var frmStatus: String {
        if manager.frmIdentityConfirmed {
            return "Идентификатор FRM подтверждён"
        }
        if manager.frmAddressResponded {
            return "Адрес 0x72 ответил, тип ECU не подтверждён"
        }
        if manager.bmwGT1ProfileReady {
            return "KWP Fast Init настроен, адрес ещё не проверен"
        }
        if manager.isConnected {
            return "Адаптер подключён, диагностика не запускалась"
        }
        return "Нет активного соединения с адаптером"
    }

    private var frmStatusColor: Color {
        if manager.frmIdentityConfirmed { return .green }
        if manager.frmAddressResponded { return .orange }
        return .secondary
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 9) {
                    Text("BMW E90 · 2006")
                        .font(.headline)
                    Text("Проверка FRM-кандидата по KWP2000")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label(frmStatus, systemImage: manager.frmIdentityConfirmed ? "checkmark.seal.fill" : "info.circle")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(frmStatusColor)
                }
                .padding(.vertical, 5)
            }

            Section("Проверка FRM-кандидата · адрес 0x72") {
                Text(manager.frmProbeStatus)
                    .font(.subheadline)
                    .textSelection(.enabled)

                if !manager.frmResponseHex.isEmpty {
                    detail("KWP RX", manager.frmResponseHex)
                }

                if manager.frmChecksumValidated {
                    Label("Контрольная сумма KWP проверена", systemImage: "checkmark.seal.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }

                if !manager.frmIdentificationDataHex.isEmpty {
                    detail("Данные 1A 80 · HEX", manager.frmIdentificationDataHex)
                    detail("Данные 1A 80 · ASCII", manager.frmIdentificationASCII)
                    detail("Размер", "\(manager.frmIdentificationByteCount) байт")
                }

                ForEach(manager.frmIdentificationRecords.filter { $0.option != 0x80 }) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("1A \(record.id) · \(record.title)")
                            .font(.caption.weight(.semibold))
                        Text(record.hex.isEmpty ? "Пустые данные" : record.hex)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                        Text("ASCII: \(record.printableASCII)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)

                        if let partNumber = record.decodedBMWManufacturerPartNumber {
                            detail("Номер производителя", "\(partNumber) · BMW OEM 61359128184")
                        }
                    }
                    .padding(.vertical, 3)
                }

                Button {
                    manager.identifyOBDAdapter()
                } label: {
                    HStack {
                        if manager.obdTestRunning {
                            ProgressView()
                        }
                        Text(manager.obdTestRunning ? "Проверка выполняется…" : "Запустить проверку FRM")
                    }
                }
                .disabled(!manager.obdReady || manager.obdTestRunning)
            }

            Section("Остальные электронные блоки") {
                ForEach(Array(otherModules.enumerated()), id: \.offset) { _, module in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(module.0)
                            .font(.headline)
                        Text(module.1)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Не проверялся")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }
            }

            Section {
                Text(
                    manager.frmIdentityConfirmed
                    ? "FRM подтверждён по известному номеру аппаратной части BMW 9128184. Автоматический опрос остальных ECU пока не реализован. Управляющие команды, кодирование и запись в блок не выполняются."
                    : "Автоматический опрос остальных ECU пока не реализован. Ответ адреса 0x72 сам по себе не доказывает, что это FRM. Управляющие команды, кодирование и запись в блок не выполняются."
                )
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Блоки автомобиля")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
        }
        .padding(.vertical, 3)
    }
}
