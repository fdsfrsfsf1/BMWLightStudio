
import SwiftUI

struct BMWProtocolAssessmentView: View {
    @ObservedObject var manager: BluetoothManager
    @State private var selectedLampReferenceProfile = "FRM_87"

    private var lampReferenceEntries: [BMWFRMLampReferenceEntry] {
        selectedLampReferenceProfile == "FRM_70"
            ? BMWFRMLampReferenceCatalog.frm70
            : BMWFRMLampReferenceCatalog.frm87
    }

    private var assessment: BMWProtocolAssessment {
        BMWProtocolAssessment.evaluate(
            log: manager.obdLog,
            isBluetoothConnected: manager.isConnected,
            isAdapterReady: manager.obdReady,
            identificationRecords: manager.ecuIdentificationRecords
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
                title: "ECU 0x72 · тип уточняется",
                level: assessment.frm,
                details: assessment.frmDetails
            )

            statusRow(
                title: "Аппаратная идентификация FRM",
                level: assessment.frmIdentity,
                details: assessment.frmIdentityDetails
            )

            VStack(alignment: .leading, spacing: 9) {
                Text("РЕЕСТР ПРОФИЛЕЙ FRM E-СЕРИИ")
                    .font(.caption.weight(.bold))
                    .tracking(1)

                ForEach(BMWFRMProfileCatalog.profiles) { profile in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(profile.title)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(profile.readiness.rawValue)
                                .font(.caption2)
                                .foregroundColor(profile.canReadLiveStatus ? .green : .secondary)
                                .multilineTextAlignment(.trailing)
                        }
                        Text(profile.evidence)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 3)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("МАТРИЦА АВТОМОБИЛЕЙ И СВЕТОВЫХ БЛОКОВ")
                    .font(.caption.weight(.bold))
                    .tracking(1)

                ForEach(BMWLightingModuleVehicleCatalog.profiles) { vehicleProfile in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(vehicleProfile.chassis)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(vehicleProfile.evidence.rawValue)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.trailing)
                        }
                        Text("\(vehicleProfile.module) · \(vehicleProfile.diagnosticBus)")
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                        Text("SGBD: \(vehicleProfile.sgbd ?? "не указан") · PRG: \(vehicleProfile.prgReference ?? "не указан")")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                        Text(vehicleProfile.note)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 3)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("СПРАВОЧНИК LAMPNRTEXTE")
                    .font(.caption.weight(.bold))
                    .tracking(1)

                Picker("Поколение блока", selection: $selectedLampReferenceProfile) {
                    Text("FRM1 · FRM_87").tag("FRM_87")
                    Text("FRM2/3 · FRM_70").tag("FRM_70")
                }
                .pickerStyle(.segmented)

                Text("Номера для Tool32: счётчики короткого замыкания и сброс блокировки. Это не команды включения ламп.")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                ForEach(lampReferenceEntries) { entry in
                    HStack(alignment: .top, spacing: 9) {
                        Text(entry.hexID)
                            .font(.caption.monospaced().weight(.semibold))
                            .frame(width: 42, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title)
                                .font(.caption)
                            Text(entry.symbol)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("ЗАДАНИЯ TOOL32 / EDIABAS")
                    .font(.caption.weight(.bold))
                    .tracking(1)

                Text("Это названия заданий из PRG и публичных примеров. Здесь они не запускаются: для реального выполнения нужен совместимый PRG, его транспорт и проверенный сценарий возврата управления.")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                ForEach(BMWTool32JobCatalog.jobs) { job in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(job.jobName)
                                .font(.caption.monospaced().weight(.semibold))
                            Spacer()
                            Text(job.evidence.rawValue)
                                .font(.system(size: 9))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.trailing)
                        }
                        Text("\(job.ecuFile) · \(job.purpose)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        if let argument = job.exampleArgument {
                            Text("Аргумент: \(argument)")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Последние запросы ECU")
                    .font(.subheadline.weight(.semibold))

                if manager.ecuIdentificationRecords.isEmpty {
                    Text("Запросы идентификации ещё не выполнялись.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(manager.ecuIdentificationRecords.indices.suffix(4), id: \.self) { index in
                        let record = manager.ecuIdentificationRecords[index]
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(record.command)
                                    .font(.caption.monospaced().weight(.semibold))
                                Spacer()
                                Text(record.status.rawValue)
                                    .font(.caption2)
                                    .foregroundColor(record.status == .positive ? .green : .secondary)
                            }
                            HStack {
                                Text(record.durationMilliseconds.map { "Ответ: \($0) мс" } ?? "Время ответа: —")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            if let partNumber = record.decodedBMWManufacturerPartNumber {
                                Text("BMW OEM: 6135\(partNumber)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                            }
                            if let hardwareNumber = record.decodedECUHardwareNumber {
                                Text("HW: \(hardwareNumber)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                            }
                            if let serial = record.decodedSupplierSerial {
                                Text("S/N: \(serial)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                            }
                            if !record.identifierHex.isEmpty {
                                Text("HEX: \(record.identifierHex)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("FRM_87 · ответы статусов")
                    .font(.subheadline.weight(.semibold))

                if manager.frm87ServiceRecords.isEmpty {
                    Text("Запросы статусов ещё не выполнялись.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(manager.frm87ServiceRecords.indices.suffix(3), id: \.self) { index in
                        let record = manager.frm87ServiceRecords[index]
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(record.command)
                                    .font(.caption.monospaced().weight(.semibold))
                                Spacer()
                                Text(record.status.rawValue)
                                    .font(.caption2)
                                    .foregroundColor(record.status == .positive ? .green : .secondary)
                            }
                            Text("REQ: \(record.requestHex.isEmpty ? "—" : record.requestHex)")
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                            if record.command.hasPrefix("STATUS_") {
                                Text(statusSummary(for: record))
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            } else {
                                Text("Короткий тест / возврат управления · \(record.durationMilliseconds.map { "\($0) мс" } ?? "время не измерено")")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            if !record.rawResponse.isEmpty {
                                Text("RX: \(record.rawResponse)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                                    .textSelection(.enabled)
                            }
                            if !record.rawFrameHex.isEmpty {
                                Text("KWP: \(record.rawFrameHex)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                                    .textSelection(.enabled)
                            }
                            if !record.payloadHex.isEmpty {
                                Text("PAYLOAD: \(record.payloadHex)")
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                                    .textSelection(.enabled)
                            }
                            if record.checksumValid {
                                Text("Адреса ECU: \(record.targetAddress.map { String(format: "%02X", $0) } ?? "—") ← \(record.sourceAddress.map { String(format: "%02X", $0) } ?? "—") · checksum OK")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            if let evidence = record.rawStatusEvidence {
                                Text("Структура: \(evidence.structureDescription)")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                if let leadingByte = evidence.leadingByte {
                                    Text("Дополнительный байт заголовка: \(String(format: "%02X", leadingByte))")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                }
                                if !evidence.indexedRecords.isEmpty {
                                    Text("RAW INDEXED: \(evidence.indexedRecordsSummary)")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                        .textSelection(.enabled)
                                }
                                if !evidence.opaqueBytes.isEmpty {
                                    Text("RAW OPAQUE: \(evidence.opaqueBytesHex)")
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
            }

            Divider()

            Text("Адрес 0x72 сам по себе не доказывает FRM. Номер 9128184 подтверждается только по проверенной структуре 1A 91; поколение, ПО и кодировка блока этим не определяются.")
                .font(.caption)
                .foregroundColor(.secondary)

            Text("FRM контролирует электрические выходы и может отключить цепь при коротком замыкании. Перед любыми тестами активации нужно проверить проводку и нагрузку. Команды остаются заблокированы до проверки точного варианта блока и диагностических процедур.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func statusSummary(for record: BMWFRM87ServiceRecord) -> String {
        let duration = record.durationMilliseconds.map { "\($0) мс" } ?? "время не измерено"
        if record.parsedValueCount > 0 {
            return "\(record.parsedValueCount) значений декодировано · \(duration)"
        }
        if let evidence = record.rawStatusEvidence,
           !evidence.indexedRecords.isEmpty {
            return "\(evidence.indexedRecords.count) индексированных записей выделено · значения RAW · \(duration)"
        }
        return "Ответ получен, значения не декодированы · \(duration)"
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
