
import SwiftUI

struct BMWProtocolAssessmentView: View {
    @ObservedObject var manager: BluetoothManager

    private var assessment: BMWProtocolAssessment {
        BMWProtocolAssessment.evaluate(
            log: manager.obdLog,
            isBluetoothConnected: manager.isConnected,
            isAdapterReady: manager.obdReady,
            frmAddressResponded: manager.frmAddressResponded,
            frmIdentityConfirmed: manager.frmIdentityConfirmed
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "waveform.path.ecg")
                    .foregroundColor(.orange)

                Text("Диагностика подключения")
                    .font(.headline)

                Spacer()

                Image(systemName: "arrow.clockwise")
                    .foregroundColor(.secondary)
            }

            Text(assessment.summary)
                .font(.subheadline)
                .foregroundColor(.primary)

            Divider()

            statusRow(
                title: "Bluetooth",
                level: assessment.bluetooth,
                details: manager.isConnected
                    ? "Соединение с адаптером установлено"
                    : "Нет соединения"
            )

            statusRow(
                title: "OBD-адаптер",
                level: assessment.adapter,
                details: assessment.adapterDetails
            )

            statusRow(
                title: "OBD-диагностика",
                level: assessment.obd,
                details: assessment.obdDetails
            )

            statusRow(
                title: "Контрольная сумма KWP",
                level: manager.frmChecksumValidated ? .confirmed : .unavailable,
                details: manager.frmChecksumValidated
                    ? "Контрольная сумма полученного KWP-кадра проверена."
                    : "Проверенная контрольная сумма пока отсутствует."
            )

            statusRow(
                title: manager.frmIdentityConfirmed ? "BMW FRM (адрес 0x72)" : "ECU-кандидат (адрес 0x72)",
                level: assessment.frm,
                details: assessment.frmDetails
            )

            Divider()

            Text(
                manager.frmIdentityConfirmed
                ? "FRM подтверждён по аппаратному номеру BMW 9128184. Точный вариант блока и поддерживаемые функции управления требуют отдельной проверки. Команды управления светом пока не отправляются."
                : "Ответ ECU по адресу 0x72 и успешная проверка KWP-кадра ещё не доказывают, что это блок FRM. Команды управления светом не отправляются."
            )
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private func statusRow(
        title: String,
        level: BMWEvidenceLevel,
        details: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconName(for: level))
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(color(for: level))
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                        .font(.subheadline.weight(.semibold))

                    Spacer()

                    Text(levelTitle(for: level))
                        .font(.caption.weight(.medium))
                        .foregroundColor(color(for: level))
                }

                Text(details)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func iconName(for level: BMWEvidenceLevel) -> String {
        switch level {
        case .unavailable:
            return "xmark.circle"
        case .detected:
            return "exclamationmark.circle"
        case .confirmed:
            return "checkmark.circle.fill"
        }
    }

    private func color(for level: BMWEvidenceLevel) -> Color {
        switch level {
        case .unavailable:
            return .secondary
        case .detected:
            return .orange
        case .confirmed:
            return .green
        }
    }

    private func levelTitle(for level: BMWEvidenceLevel) -> String {
        switch level {
        case .unavailable:
            return "Не подтверждено"
        case .detected:
            return "Обнаружено"
        case .confirmed:
            return "Подтверждено"
        }
    }
}
