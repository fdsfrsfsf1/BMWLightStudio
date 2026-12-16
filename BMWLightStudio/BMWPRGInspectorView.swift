import SwiftUI
import UniformTypeIdentifiers

private struct BMWPRGJobRow: Identifiable {
    let name: String
    let argumentCount: Int
    let resultCount: Int
    let details: [String]
    var id: String { name }
}

@MainActor
private final class BMWPRGInspectorModel: ObservableObject {
    @Published var importedFiles: [String] = []
    @Published var selectedFileName: String?
    @Published var jobs: [BMWPRGJobRow] = []
    @Published var selectedJobName: String?
    @Published var ecuName = ""
    @Published var origin = ""
    @Published var revision = ""
    @Published var tableCount = 0
    @Published var statusText = "Импортируй PRG или GRP из своей установки BMW Standard Tools."
    @Published var isLoaded = false
    @Published var dryRunStatus = ""
    @Published var dryRunTrace: [String] = []
    @Published var dryRunRequestHex = ""

    private var session: OpaquePointer?
    private var fileData: [String: Data] = [:]

    init() {
        session = bmw_probe_create()
        if session == nil {
            statusText = "Не удалось создать EDIABASX runtime."
        }
    }

    deinit {
        if let session {
            bmw_probe_destroy(session)
        }
    }

    func importFiles(_ urls: [URL]) {
        var imported = 0
        var failures: [String] = []

        for url in urls {
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let data = try Data(contentsOf: url)
                let key = url.lastPathComponent.lowercased()
                fileData[key] = data
                imported += 1
            } catch {
                failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        importedFiles = fileData.keys.sorted()
        if imported == 0 {
            statusText = failures.isEmpty
                ? "Файлы не выбраны."
                : failures.joined(separator: "\n")
            return
        }

        let candidate = importedFiles.first(where: { $0.hasSuffix(".prg") })
            ?? importedFiles.first(where: { $0.hasSuffix(".grp") })
        guard let candidate else {
            statusText = "Нужен файл .PRG или .GRP. Остальные файлы сохранены в списке, но не загружаются."
            return
        }

        selectedFileName = candidate
        loadSelectedFile()
    }

    func loadSelectedFile() {
        if let currentSession = session {
            bmw_probe_destroy(currentSession)
        }
        session = bmw_probe_create()
        guard let session, let selectedFileName else {
            statusText = "Не удалось создать EDIABASX runtime."
            return
        }
        isLoaded = false
        jobs = []
        selectedJobName = nil
        ecuName = ""
        origin = ""
        revision = ""
        tableCount = 0
        statusText = "Разбор \(selectedFileName)…"

        let result = bmw_probe_load_sgbd(session, selectedFileName)
        let finalStatus = serviceFileRequests(startingAt: result)

        if finalStatus == 0 {
            refreshMetadata()
            isLoaded = true
            statusText = "SGBD загружен. Заданий: \(jobs.count). Выполнение заданий пока не подключено к автомобильному транспорту."
        } else if finalStatus == 2 {
            statusText = "PRG загружен, но его инициализация запросила ECU. Для этого профиля ещё не настроен транспорт."
            refreshMetadata()
        } else if finalStatus == 3 {
            statusText = "PRG запросил дополнительный файл, которого нет среди импортированных."
        } else {
            let error = bmw_probe_last_error(session)
            statusText = "Ошибка разбора SGBD. Код EDIABAS: \(error). Проверь файл и соответствие формату PRG/GRP."
        }
    }

    func runOfflineDryRun(arguments: String) {
        let preferredJob = selectedJobName
        loadSelectedFile()
        if let preferredJob, jobs.contains(where: { $0.name == preferredJob }) {
            selectedJobName = preferredJob
        }
        guard let session, let jobName = selectedJobName, isLoaded else {
            dryRunStatus = "Сначала загрузи корректный PRG/GRP."
            return
        }

        dryRunTrace = []
        dryRunRequestHex = ""
        dryRunStatus = "Выполняется офлайн-анализ до первого запроса к ECU. Ничего не отправляется."

        var status = bmw_probe_exec(session, jobName, arguments)
        var steps = 0

        while steps < 256 {
            steps += 1
            switch status {
            case 0:
                dryRunStatus = "Задание завершилось без обращения к транспорту."
                return
            case 1:
                dryRunStatus = "Офлайн-анализ остановлен. Код EDIABAS: \(bmw_probe_last_error(session))."
                return
            case 2:
                let operation = bmw_probe_request_op(session)
                let argument0 = bmw_probe_request_arg0(session)
                let argument1 = bmw_probe_request_arg1(session)
                var requestLength = 0
                let requestHex: String
                if let requestBytes = bmw_probe_request_bytes(session, &requestLength), requestLength > 0 {
                    let requestData = Data(bytes: UnsafeRawPointer(requestBytes), count: requestLength)
                    requestHex = requestData.map { String(format: "%02X", $0) }.joined(separator: " ")
                } else {
                    requestHex = ""
                }

                switch operation {
                case 1:
                    dryRunTrace.append("CONNECT · виртуально подтверждено, без адаптера")
                case 2:
                    dryRunTrace.append("DISCONNECT · виртуально подтверждено")
                case 3:
                    dryRunTrace.append("SET_PARAM · индекс \(argument0) = 0x\(String(argument1, radix: 16, uppercase: true))")
                case 4:
                    dryRunTrace.append("SET_ANSWER_LEN · \(requestHex)")
                case 5, 17:
                    dryRunTrace.append("SEND/RAW · остановка перед передачей данных")
                    dryRunRequestHex = requestHex
                    dryRunStatus = requestHex.isEmpty
                        ? "Задание дошло до отправки, но PRG не передал байты."
                        : "Найден первый запрос PRG. Передача в ECU не выполнялась."
                    return
                case 6, 7:
                    dryRunTrace.append("FREQUENT I/O · остановка перед передачей данных")
                    dryRunRequestHex = requestHex
                    dryRunStatus = "Задание запросило частый обмен. Ничего не отправлялось."
                    return
                case 8:
                    dryRunTrace.append("STOP_FREQ · виртуально подтверждено")
                case 18:
                    dryRunTrace.append("SET_PORT · порт \(argument0), значение \(argument1)")
                default:
                    dryRunTrace.append("Операция \(operation) требует реального значения интерфейса; анализ остановлен.")
                    dryRunStatus = "Остановлено до потенциально влияющей на логику операции. Обмена с автомобилем не было."
                    return
                }

                if operation == 1 || operation == 2 || operation == 3 || operation == 4 || operation == 8 || operation == 18 {
                    bmw_probe_reply(session, 0, 0, nil, 0)
                    status = bmw_probe_resume(session)
                } else {
                    dryRunStatus = "Остановлено до передачи данных."
                    return
                }
            case 3:
                status = serviceFileRequests(startingAt: status)
            case 4:
                let wait = bmw_probe_request_ms(session)
                dryRunTrace.append("WAIT_TIME · \(wait) мс · задержка пропущена в офлайн-режиме")
                bmw_probe_reply(session, 0, 0, nil, 0)
                status = bmw_probe_resume(session)
            default:
                dryRunStatus = "Неизвестный статус PROBE: \(status)."
                return
            }
        }

        dryRunStatus = "Достигнут лимит офлайн-шагов. Анализ безопасно остановлен."
    }

    private func serviceFileRequests(startingAt initialStatus: Int32) -> Int32 {
        guard let session else { return 1 }
        var status = initialStatus
        var steps = 0

        while status == 3 && steps < 32 {
            steps += 1
            var length = 0
            let requestedName: String
            if let bytes = bmw_probe_request_bytes(session, &length), length > 0 {
                let request = Data(bytes: UnsafeRawPointer(bytes), count: length)
                let nameBytes = request.prefix { $0 != 0 }
                let requestedPath = String(decoding: nameBytes, as: UTF8.self)
                    .replacingOccurrences(of: "\\\\", with: "/")
                if let lastComponent = requestedPath.split(separator: "/").last {
                    requestedName = String(lastComponent).lowercased()
                } else {
                    requestedName = requestedPath.lowercased()
                }
            } else {
                status = 1
                break
            }

            guard let data = fileData[requestedName] else {
                bmw_probe_reply_file(session, 1, nil, 0)
                status = bmw_probe_resume(session)
                break
            }

            data.withUnsafeBytes { rawBuffer in
                let bytes = rawBuffer.bindMemory(to: UInt8.self)
                bmw_probe_reply_file(session, 0, bytes.baseAddress, bytes.count)
            }
            status = bmw_probe_resume(session)
        }

        if steps >= 32 && status == 3 {
            return 1
        }
        return status
    }

    private func cString(_ pointer: UnsafePointer<CChar>?) -> String {
        guard let pointer else { return "" }
        return String(cString: pointer)
    }

    private func refreshMetadata() {
        guard let session else { return }
        ecuName = cString(bmw_probe_ecu_name(session))
        origin = cString(bmw_probe_origin(session))
        revision = cString(bmw_probe_revision(session))
        tableCount = Int(bmw_probe_table_count(session))

        var detailsByJob: [String: [String]] = [:]
        var currentJobName: String?
        let descriptionCount = bmw_probe_description_count(session)
        if descriptionCount > 0 {
            for index in 0..<descriptionCount {
                let key = bmw_probe_description_key(session, index)
                guard let valuePointer = bmw_probe_description_value(session, index) else { continue }
                let value = String(cString: valuePointer)
                if key == 0 {
                    currentJobName = value
                    detailsByJob[value] = []
                    continue
                }
                guard let currentJobName else { continue }
                let prefix: String
                switch key {
                case 1: prefix = "Описание"
                case 2: prefix = "Аргумент"
                case 3: prefix = "Тип аргумента"
                case 4: prefix = "Пояснение аргумента"
                case 5: prefix = "Результат"
                case 6: prefix = "Тип результата"
                case 7: prefix = "Пояснение результата"
                default: prefix = "Данные"
                }
                detailsByJob[currentJobName, default: []].append("\(prefix): \(value)")
            }
        }

        let count = bmw_probe_job_count(session)
        var parsed: [BMWPRGJobRow] = []
        if count > 0 {
            for index in 0..<count {
                guard let namePointer = bmw_probe_job_name(session, index) else {
                    continue
                }
                let name = String(cString: namePointer)
                parsed.append(
                    BMWPRGJobRow(
                        name: name,
                        argumentCount: Int(bmw_probe_job_arg_count(session, index)),
                        resultCount: Int(bmw_probe_job_result_count(session, index)),
                        details: detailsByJob[name] ?? []
                    )
                )
            }
        }
        jobs = parsed
        selectedJobName = parsed.first?.name
    }
}

struct BMWPRGInspectorView: View {
    @StateObject private var model = BMWPRGInspectorModel()
    @State private var showImporter = false
    @State private var jobArguments = ""

    private var prgTypes: [UTType] {
        [UTType(filenameExtension: "prg") ?? .data,
         UTType(filenameExtension: "grp") ?? .data,
         .data]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("EDIABAS / TOOL32")
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.secondary)
                    Text("PRG Inspector")
                        .font(.largeTitle.weight(.bold))
                    Text("Чтение структуры SGBD без подключения к автомобилю.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Button {
                    showImporter = true
                } label: {
                    Label("Импортировать PRG / GRP", systemImage: "doc.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                if !model.importedFiles.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ИМПОРТИРОВАННЫЕ ФАЙЛЫ")
                            .font(.caption.weight(.bold))
                            .tracking(1)
                        Picker("SGBD", selection: Binding(
                            get: { model.selectedFileName ?? "" },
                            set: { model.selectedFileName = $0; model.loadSelectedFile() }
                        )) {
                            ForEach(model.importedFiles.filter {
                                $0.hasSuffix(".prg") || $0.hasSuffix(".grp")
                            }, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("СОСТОЯНИЕ")
                        .font(.caption.weight(.bold))
                        .tracking(1)
                    Text(model.statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if !model.ecuName.isEmpty {
                        metadataRow("ECU", model.ecuName)
                        if let profile = BMWFRMProfileCatalog.profile(
                            manufacturerPartNumber: nil,
                            sgbdIdentifier: model.ecuName
                        ) {
                            metadataRow("Профиль", profile.title)
                            metadataRow("Готовность", profile.readiness.rawValue)
                            Text(profile.evidence)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if let selectedFileName = model.selectedFileName,
                                  let lightingProfile = BMWLightingModulePRGReferenceCatalog.profiles.first(where: {
                                      $0.prgReference?.lowercased() == selectedFileName.lowercased()
                                  }) {
                            metadataRow("Световой блок", lightingProfile.module)
                            metadataRow("Справочные кузова", lightingProfile.chassis)
                            metadataRow("Шина", lightingProfile.diagnosticBus)
                            Text(lightingProfile.note)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            metadataRow("Профиль", "Нет точного совпадения · raw only")
                        }
                    }
                    if !model.origin.isEmpty {
                        metadataRow("Origin", model.origin)
                    }
                    if !model.revision.isEmpty {
                        metadataRow("Revision", model.revision)
                    }
                    if model.isLoaded {
                        metadataRow("Таблицы", String(model.tableCount))
                        metadataRow("Задания", String(model.jobs.count))
                    }
                }
                .padding(14)
                .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14))

                if model.isLoaded {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ЗАДАНИЯ ECU")
                            .font(.caption.weight(.bold))
                            .tracking(1)
                        if !model.jobs.isEmpty {
                            Picker("Задание", selection: Binding(
                                get: { model.selectedJobName ?? model.jobs.first?.name ?? "" },
                                set: { model.selectedJobName = $0 }
                            )) {
                                ForEach(model.jobs) { job in
                                    Text(job.name).tag(job.name)
                                }
                            }
                            .pickerStyle(.menu)

                            if let selected = model.jobs.first(where: { $0.name == model.selectedJobName }) {
                                Text("Аргументы: \(selected.argumentCount) · Результаты: \(selected.resultCount)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if selected.details.isEmpty {
                                    Text("В этом PRG нет текстового описания выбранного задания.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    ForEach(selected.details.indices, id: \.self) { index in
                                        Text(selected.details[index])
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }

                        TextField("Аргументы Tool32, например AUSGANG_FL_LINKS;ein", text: $jobArguments)
                            .font(.system(.caption, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button {
                            model.runOfflineDryRun(arguments: jobArguments)
                        } label: {
                            Label("Анализировать задание без отправки", systemImage: "waveform.path.ecg")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(model.jobs.isEmpty)

                        if !model.dryRunStatus.isEmpty {
                            Text(model.dryRunStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(model.dryRunTrace.indices, id: \.self) { index in
                            Text(model.dryRunTrace[index])
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        if !model.dryRunRequestHex.isEmpty {
                            Text("ПЕРВЫЙ ЗАПРОС PRG · ПЕРЕДАЧА НЕ ВЫПОЛНЯЛАСЬ")
                                .font(.caption.weight(.bold))
                                .tracking(0.7)
                            Text(model.dryRunRequestHex)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("ДВИЖОК")
                        .font(.caption.weight(.bold))
                        .tracking(1)
                    Text("BEST/2 runtime · EDIABASX embedded")
                        .font(.subheadline.weight(.semibold))
                    Text("Based on PROBE by Michał Jaskólski")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Link("Исходный проект и лицензия", destination: URL(string: "https://github.com/emdzej/ediabasx-embedded")!)
                        .font(.caption)
                }
                .padding(.top, 4)
            }
            .padding(20)
        }
        .background(Color(red: 0.035, green: 0.04, blue: 0.05))
        .navigationTitle("PRG Inspector")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: prgTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                model.importFiles(urls)
            case .failure(let error):
                model.statusText = "Ошибка импорта: \(error.localizedDescription)"
            }
        }
        .preferredColorScheme(.dark)
    }

    private func metadataRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.caption)
    }
}
