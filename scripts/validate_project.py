#!/usr/bin/env python3
"""Static regression checks for the BMW Light Studio catalog and safety gate."""

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
obsolete_catalog = ROOT / "BMWLightStudio/LightCatalog.swift"
assert not obsolete_catalog.exists(), (
    "Obsolete duplicate LightCatalog.swift must not return; Models.swift is the canonical catalog"
)
models = (ROOT / "BMWLightStudio/Models.swift").read_text(encoding="utf-8")
manager = (ROOT / "BMWLightStudio/LightCommandManager.swift").read_text(encoding="utf-8")
home = (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assessment = (ROOT / "BMWLightStudio/BMWProtocolAssessment.swift").read_text(encoding="utf-8")
report = (ROOT / "BMWLightStudio/DiagnosticReport.swift").read_text(encoding="utf-8")
assert "это документированные аргументы ORT для задания STEUERN_LAMPEN_DIGITAL" in report
assert "а не индексы записей live-статуса FRM_87" in report
print("PASS: exported report distinguishes reference IDs from live status indexes")


swift_sources = list((ROOT / "BMWLightStudio").glob("*.swift"))
assert all("frm87LampChannelIDs" not in path.read_text(encoding="utf-8") for path in swift_sources), (
    "Old channel-ID property name must not remain in Swift sources"
)


def parse_catalog(section: str):
    match = re.search(
        rf"static let {section}: \[LightFunction\] = \[(.*?)^    \]",
        models,
        re.MULTILINE | re.DOTALL,
    )
    if not match:
        raise AssertionError(f"Catalog section '{section}' was not found")
    return re.findall(
        r'\.init\(id: "([^"]+)", title: "([^"]+)", subtitle:',
        match.group(1),
    )


front = parse_catalog("front")
rear = parse_catalog("rear")
auxiliary = parse_catalog("auxiliary")
individual_channels = parse_catalog("individualChannels")

assert len(front) == 11, f"Expected 11 front functions, found {len(front)}"
assert len(rear) == 10, f"Expected 10 rear functions, found {len(rear)}"
assert len(auxiliary) == 5, f"Expected 5 auxiliary functions, found {len(auxiliary)}"
assert len(individual_channels) == 31, (
    f"Expected 31 individually addressable FRM_87 channels, found {len(individual_channels)}"
)

all_items = front + rear + auxiliary + individual_channels
ids = [item_id for item_id, _ in all_items]
titles = [title for _, title in all_items]

assert all(ids), "A light function has an empty identifier"
assert len(ids) == len(set(ids)), "Light function identifiers must be globally unique"
assert all(titles), "A light function has an empty title"
assert len(titles) == len(set(titles)), "Light function titles must be globally unique"

assert "frmVerified && commandsVerified && !function.frm87LampReferenceIDs.isEmpty" in manager, (
    "UI controls must require FRM, command verification, and a mapped FRM_87 channel"
)

assert "guard frmVerified else" in manager
assert "guard !function.frm87LampReferenceIDs.isEmpty else" in manager
assert "guard commandsVerified else" in manager

assert "commandsVerified = true" not in manager, (
    "Command verification must not be enabled without a verified implementation"
)

# FRM_87 LampNrTexte IDs are documented job arguments, not decoded live-status indexes.
reference_groups = re.findall(r"frm87LampReferenceIDs: \[(.*?)\]", models)
reference_ids = [
    int(value, 16)
    for group in reference_groups
    for value in re.findall(r"0x([0-9A-Fa-f]{2})", group)
]
assert reference_groups, "No FRM_87 reference IDs were added"
assert all(0x00 <= reference_id <= 0x1F for reference_id in reference_ids)
for mapping in (
    'frm87LampReferenceIDs: [0x02, 0x03]',
    'frm87LampReferenceIDs: [0x00, 0x01]',
    'frm87LampReferenceIDs: [0x08, 0x09, 0x0A, 0x0B]',
    'frm87LampReferenceIDs: [0x19, 0x1A]',
    'frm87LampReferenceIDs: [0x15]',
    'frm87LampReferenceIDs: [0x1B, 0x1C]',
):
    assert mapping in models, f"Missing documented FRM_87 mapping: {mapping}"

# Exact FRM_87 LampNrTexte mapping for all exposed experimental light functions.
expected_frm87 = {
    "front_low_beam": [0x02, 0x03],
    "front_high_beam": [0x00, 0x01],
    "front_position": [0x04, 0x05],
    "front_turn_left": [0x08],
    "front_turn_right": [0x09],
    "front_hazard": [0x08, 0x09, 0x0A, 0x0B],
    "front_fog": [0x06, 0x07],
    "front_flash": [0x00, 0x01],
    "rear_position": [0x11, 0x12, 0x13, 0x14],
    "rear_brake": [0x0E, 0x0F],
    "rear_third_brake": [0x10],
    "rear_turn_left": [0x0A],
    "rear_turn_right": [0x0B],
    "rear_hazard": [0x0A, 0x0B],
    "rear_reverse": [0x19, 0x1A],
    "rear_fog": [0x17, 0x18],
    "rear_license_plate": [0x15],
    "rear_brake_force_display": [0x1B, 0x1C],
    "aux_wbl_button": [0x0D],
    "aux_interior": [0x16],
    "aux_terminal_58g": [0x1D],
    "aux_flc_led": [0x1E],
    "aux_approach": [0x1F],
}
assert "static let auxiliary: [LightFunction]" in models
assert "LightCatalog.auxiliary" in home
assert "LightCatalog.individualChannels" in home
for function_id, expected_channels in expected_frm87.items():
    line = next(line for line in models.splitlines() if f'id: "{function_id}"' in line)
    match = re.search(r"frm87LampReferenceIDs: \[(.*?)\]", line)
    assert match, f"Missing FRM_87 mapping for {function_id}"
    actual_channels = [int(value, 16) for value in re.findall(r"0x([0-9A-Fa-f]{2})", match.group(1))]
    assert actual_channels == expected_channels, (
        f"FRM_87 LampNrTexte mismatch for {function_id}: {actual_channels}"
    )
assert "frm87LampReferenceIDs" not in next(
    line for line in models.splitlines() if 'id: "front_daytime_running"' in line
)
assert "frm87LampReferenceIDs" not in next(
    line for line in models.splitlines() if 'id: "front_angel_eyes"' in line
)
assert "frm87LampReferenceIDs" not in next(
    line for line in models.splitlines() if 'id: "front_cornering"' in line
)

# Individual channel screen must expose every documented FRM_87 output ID
# except 0x0C, which is explicitly marked UNBELEGT_1 in the SGBD table.
expected_channel_ids = [value for value in range(0x20) if value != 0x0C]
for function_id, _ in individual_channels:
    channel_hex = function_id.removeprefix("frm87_channel_")
    channel_id = int(channel_hex, 16)
    assert channel_id in expected_channel_ids, f"Unexpected individual channel {function_id}"
    line = next(line for line in models.splitlines() if f'id: "{function_id}"' in line)
    match = re.search(r"frm87LampReferenceIDs: \[(.*?)\]", line)
    assert match, f"Missing channel reference for {function_id}"
    actual = [int(value, 16) for value in re.findall(r"0x([0-9A-Fa-f]{2})", match.group(1))]
    assert actual == [channel_id], f"Channel ID mismatch for {function_id}: {actual}"
assert {int(function_id.removeprefix("frm87_channel_"), 16) for function_id, _ in individual_channels} == set(expected_channel_ids)

print("PASS: 11 front + 10 rear + 5 auxiliary light functions")
print("PASS: all 26 function identifiers and titles are unique")
print("PASS: all 31 documented FRM_87 output channels are individually exposed")

print("PASS: real light controls require both FRM and command verification")
print("PASS: LampNrTexte identifiers are separated from live-status decoding")
print("PASS: command verification remains locked")

bluetooth = (ROOT / "BMWLightStudio/BluetoothManager.swift").read_text(encoding="utf-8")

# Reference IDs must never be presented as verified live FRM output states.
status_summary = bluetooth[bluetooth.index("func lampStatusSummary(for function: LightFunction)"):]
status_summary = status_summary[:status_summary.index("\n    // MARK: - Logging")]
assert "Справочные ID LampNrTexte:" in status_summary
assert "live-каналы не подтверждены" in status_summary
assert "frm87LampSnapshot.digitalState(for:" not in status_summary
assert "frm87LampSnapshot.shortCircuitFlag(for:" not in status_summary
assert "frm87LampSnapshot.shortCircuitCounter(for:" not in status_summary
assert "Показаны справочные ID LampNrTexte." in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
home_source = (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert 'title: "Диагностика FRM_87"' in home_source
assert 'detail: "Идентификация и сырые ответы"' in home_source
assert 'title: "Live Control"' not in home_source
print("PASS: FRM screen is labelled as diagnostics, not live control")
assert "E-СЕРИЯ · FRM / LM" in home_source
assert "Профили световых блоков E-серии" in home_source
assert "FRM_70 / FRM2 / FRM3" in (ROOT / "README.md").read_text(encoding="utf-8")
print("PASS: app and documentation limit verified coverage to FRM_87 / FRM1")


print("PASS: LampNrTexte IDs are not misreported as live output states")


transport = (ROOT / "BMWLightStudio/BMWLineTransport.swift").read_text(encoding="utf-8")

# Keep the vehicle diagnostic path read-only until real light commands are
# identified and verified against the exact FRM hardware.
probe_match = re.search(
    r"let identificationProbes:.*?= \[(.*?)\n\s*\]",
    bluetooth,
    re.DOTALL,
)
assert probe_match, "Read-only ECU identification probe list was not found"
probe_commands = re.findall(r'\("([0-9A-F]{4})",\s*0x[0-9A-F]{2}\)', probe_match.group(1))
assert probe_commands == ["1A87", "1A89", "1A91"], (
    f"Unexpected ECU identification requests: {probe_commands}"
)
assert 'static let identificationCommand = "1A80"' in bluetooth, (
    "Initial ECU identification request must remain 1A80"
)
assert "BMWKLineUnavailableTransport" in transport
assert "realTransportNotConfigured" in transport, (
    "Unverified generic K-Line transport must remain unavailable"
)
for forbidden_service in ("2E", "2F", "31", "34", "35", "36", "37"):
    assert not re.search(
        rf'"{forbidden_service}[0-9A-F]{{2}}"',
        bluetooth,
    ), f"Unverified write/programming service {forbidden_service} found"

print("PASS: ECU identification requests remain read-only")
print("PASS: generic unverified K-Line transport remains disabled")

assert re.search(
    r"let addressMode = format & 0xC0\\s*//?[^\n]*",
    transport,
) or "let addressMode = format & 0xC0" in transport, (
    "FRM response validation must inspect the KWP address mode"
)
assert "(addressMode == 0x80 || addressMode == 0xC0)" in transport, (
    "FRM response validation must reject unsupported KWP address modes"
)

print("PASS: FRM responses require a valid KWP address mode")
assert "shortPayloadLength = Int(format & 0x3F)" in bluetooth
assert "expectedLength = 5 + payloadLength" in bluetooth
assert "KWP EXTENDED-LENGTH TEST: PASSED" in bluetooth
assert "KWP EXTENDED STREAM EXTRACTION TEST: PASSED" in bluetooth
assert "KWP ADDRESS REJECTION TEST: PASSED" in bluetooth
assert "KWP TRUNCATED FRAME REJECTION TEST: PASSED" in bluetooth
assert "KWP ZERO-LENGTH EXTENDED REJECTION TEST: PASSED" in bluetooth
assert "expectedLength = 5 + Int(bytes[3])" in bluetooth
assert "KWP EXTENDED CHECKSUM REJECTION TEST: PASSED" in bluetooth
assert "VALID POSITIVE RESPONSE, CHANNEL LAYOUT NOT DECODED" in bluetooth
assert "Расшифровка каналов: ОТКЛЮЧЕНА (формат FRM_87 не подтверждён)" in report
assert "KWP frame HEX:" in report
assert "Output testing is limited to the documented" not in (ROOT / "README.md").read_text(encoding="utf-8")
assert "uses mapped IDs only inside" not in (ROOT / "README.md").read_text(encoding="utf-8")
assert "These IDs are display/reference data only in this build. They are not sent to the vehicle." in (ROOT / "README.md").read_text(encoding="utf-8")
assert "BMWKWPCodec.parseFrame(frame)" in transport
analyzer = (ROOT / "BMWLightStudio/BMWDiagnosticResponseAnalyzer.swift").read_text(encoding="utf-8")
assert "BMWKWPCodec.parseFrame(bytes)" in analyzer, (
    "The diagnostic analyzer must use the shared KWP frame validator"
)
assert "$0.isWhitespace" in analyzer, (
    "The diagnostic analyzer must normalize all whitespace"
)
assert "let tabSeparated = BMWDiagnosticResponseAnalyzer.analyze(" in (ROOT / "BMWLightStudio/BMWDiagnosticAnalyzerView.swift").read_text(encoding="utf-8"), (
    "The analyzer must include a tab-separated HEX regression fixture"
)
assert "catch BMWKWPCodecError.invalidChecksum" in analyzer
assert "catch {" in analyzer, (
    "Malformed and truncated KWP frames must fail closed"
)
assert "payload.count >= 2, payload[0] == 0x7F" in analyzer, (
    "Wrapped KWP negative responses must be decoded from the validated payload"
)
assert "BMWECUIdentificationPayload.parse" in analyzer, (
    "Positive ECU identification responses must use the conservative shared decoder"
)
assert "case .identification" not in analyzer, (
    "The analyzer result must not claim FRM identity from payload alone"
)
print("PASS: extended-length KWP frames validate exact length, checksum, and ECU addresses")
print("PASS: diagnostic analyzer uses shared KWP validation and decodes wrapped negative/identification responses")
assert "BMWDiagnosticResponseAnalyzer.analyze(candidate)" in bluetooth
assert "BMWKWPCodec.hex(frameBytes)" in bluetooth
print("PASS: live diagnostic log and analyzer screen share the same KWP response parser")
analyzer_view = (ROOT / "BMWLightStudio/BMWDiagnosticAnalyzerView.swift").read_text(encoding="utf-8")
for fixture in ("C0F172035A800000", "83F1727F1A1190", "C0F172035A800001"):
    assert fixture in analyzer_view, f"Missing KWP analyzer regression fixture: {fixture}"
print("PASS: analyzer includes extended-frame, wrapped-negative, and bad-checksum regression fixtures")
diagnostic_manager = (ROOT / "BMWLightStudio/BMWDiagnosticManager.swift").read_text(encoding="utf-8")
home_view = (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "case frmAddressResponded" in diagnostic_manager
assert "func updateFRMIdentification(" in diagnostic_manager
assert "addressResponded: records.contains" in home_view
assert "identityConfirmed: frmIdentityConfirmed" in home_view
assert "diagnostic.updateFRMIdentification(" in home_view
print("PASS: connection status follows validated ECU address and FRM hardware identity")

# All positive identification responses must pass the shared frame/address/
# checksum validator and echo the exact requested identification option.
assert "guard isFRMAddressResponse(frame) else" in transport, (
    "Positive identification must validate frame length, checksum, and ECU addresses"
)
assert "payload.starts(with: [0x5A, option])" in transport, (
    "Positive identification must echo the exact requested option"
)
assert "BMWFRM1Diagnostic.isPositiveIdentificationResponse(frame.raw)" in bluetooth, (
    "The initial 1A80 response must use the shared positive-response validator"
)
assert "option: probe.expected" in bluetooth, (
    "Additional identification probes must validate their exact response option"
)
assert "frame.payload.starts(with: [0x5A, 0x80])" not in bluetooth
assert "probeFrame.payload.starts(with: [0x5A, probe.expected])" not in bluetooth

print("PASS: positive ECU identification validates exact echoed option and frame integrity")

# ECU address response and BMW FRM hardware identity are separate evidence levels.
transport = (ROOT / "BMWLightStudio/BMWLineTransport.swift").read_text(encoding="utf-8")
assert "struct BMWECUIdentificationPayload" in transport
assert "option == 0x91, data.count == 18" in transport
assert "groups.allSatisfy({ $0 == first })" in transport
assert 'decodedBMWManufacturerPartNumber == "9128184"' in transport
assert "decodedECUHardwareNumber" in transport
assert "decodedSupplierSerial" in transport
assert "identificationRecords: [BMWECUIdentificationRecord] = []" in assessment
assert "hasConfirmedFRMPartNumber" in assessment
assert "var hasValidAddressedKWPFrame: Bool" in bluetooth
assert "var confirmsECUAddressResponse: Bool" in bluetooth
assert "$0.confirmsECUAddressResponse" in assessment
assert "hasAddressedECUFrame" in assessment
assert "addressesOK" not in assessment
assert "confirmsKnownBMWFRMPartNumber" in assessment
assert "identificationRecords: ecuIdentificationRecords" in report
assert "Аппаратная идентификация FRM: \\(frmIdentityStatus)" in report
assert "record.decodedBMWManufacturerPartNumber" in report
assert "record.decodedECUHardwareNumber" in report
assert "record.decodedSupplierSerial" in report

def decode_repeated_bcd_part_number(hex_payload):
    data = bytes.fromhex(hex_payload)
    if len(data) != 18:
        return None
    groups = [data[i:i + 6] for i in range(0, 18, 6)]
    if not groups or any(group != groups[0] for group in groups):
        return None
    field = groups[0]
    if field[:2] != b"\x00\x00" or any(
        (byte >> 4) > 9 or (byte & 0x0F) > 9 for byte in field[2:]
    ):
        return None
    number = "".join(f"{byte:02X}" for byte in field[2:]).lstrip("0")
    return number or None

assert decode_repeated_bcd_part_number("000009128184" * 3) == "9128184"
assert decode_repeated_bcd_part_number("000006945342" * 3) == "6945342"
assert decode_repeated_bcd_part_number("000009128184000009128184000009128185") is None
assert decode_repeated_bcd_part_number("00000912818A" * 3) is None

print("PASS: FRM hardware number requires three identical valid BCD groups in 1A 91")

# FRM_87 status queries are ReportCurrentState reads only.
assert "struct BMWFRM87LampSnapshot" in transport
assert "static func parse(payload: [UInt8], localIdentifier: UInt8) -> [UInt8]?" in transport
status_parser = re.search(
    r"static func parse\(payload: \[UInt8\], localIdentifier: UInt8\) -> \[UInt8\]\? \{(.*?)\n    \}",
    transport,
    re.DOTALL,
)
assert status_parser and "return nil" in status_parser.group(1), (
    "Unverified FRM status payloads must remain raw and must not be decoded"
)
assert "mutating func clear(localIdentifier: UInt8)" in transport
assert "enum BMWFRM87RawStatusDecoder" in transport
assert "tail.count == 32 * 3" in transport
assert "tail.count == 35 * 2" in transport
assert "index == 0x0D ? [0x11, 0xE4]" in transport
assert "capturedFixtureSelfTest()" in bluetooth
assert "BMWFRM87RawStatusDecoder.decode(" in bluetooth
assert "let rawStatusEvidence: BMWFRM87RawStatusEvidence?" in bluetooth
assert "rawStatusEvidence: status == .positive ? frame.flatMap" in bluetooth
assert "guard [0x02, 0x14, 0x16].contains(localIdentifier)" in transport
assert "BMWFRM87RawStatusDecoder.capturedFixtureSelfTest()" in bluetooth
assert "Ответ адаптера: \\(record.rawResponse.isEmpty ? \"нет\" : record.rawResponse)" in report
assert "record.rawStatusEvidence?.indexedRecordsSummary" in report
assert "record.rawStatusEvidence" in (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
assert "private func statusSummary(for record: BMWFRM87ServiceRecord)" in (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
assert "индексированных записей выделено · значения RAW" in (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
assert "clearedSnapshot.clear(localIdentifier: localIdentifier)" in bluetooth
assert "Verified permanent control remains disabled" in bluetooth
assert "guard frm87OutputControlVerified else { return false }" in bluetooth
assert "private let frm87OutputControlVerified = false" in bluetooth
assert 'guard frm87ExperimentalOutputControlEnabled else {' in bluetooth
assert 'ЗАБЛОКИРОВАНО: экспериментальное управление FRM_87 выключено.' in bluetooth
assert 'requestHex: ""' in bluetooth
assert 'status: .blocked' in bluetooth
assert 'case blocked = "ЗАБЛОКИРОВАНО · КОМАНДА НЕ ОТПРАВЛЕНА"' in bluetooth
assert 'Результат / примечание:' in report
assert "STATUS_LAMPEN_DIGITAL" in bluetooth
assert "STATUS_LAMPEN_KURZSCHLUSS" in bluetooth
assert "STATUS_LAMPEN_KURZSCHLUSS_COUNTER" in bluetooth
assert 'String(format: "30%02X01", localIdentifier)' in bluetooth
assert "Control option 0x01 means ReportCurrentState" in bluetooth
assert "0x07 is ShortTermAdjustment" in bluetooth
assert "private let frm87OutputControlVerified = false" in bluetooth
assert "await self.runFRM87StatusProbes()" in bluetooth
assert "self.frm87ServiceRecords.removeAll()" in bluetooth
assert "self.frm87LampSnapshot = .empty" in bluetooth
assert "BMWFRM1Diagnostic.isFRMAddressResponse(frame.raw)" in bluetooth
assert "frame.payload.starts(with: [0x7F, 0x30])" in bluetooth
assert "@ObservedObject var bluetooth: BluetoothManager" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "bluetooth: bluetooth" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
home = (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "Доступны статусы и краткие тесты каналов" not in home
assert "управление выходами заблокировано до декодирования исходного состояния" in home
assert "отправка управления заблокирована" in home
assert "Команда OFF могла бы выключить лампу, которая уже горела до теста" in home
assert ".disabled(!bluetooth.canRunFRM87ExperimentalOutput(for: item))" in home
assert "frm87ExperimentalOutputControlEnabled = false" in bluetooth
assert "frm87ExperimentalOutputControlEnabled &&" in bluetooth
assert "ShareLink(item: bluetooth.fullDiagnosticReport)" in home
assert "LightShowEditorView()" in home

light_elements = (ROOT / "BMWLightStudio/BMWLightCommand.swift").read_text(encoding="utf-8")
element_block = re.search(r"enum BMWLightElement:[\s\S]*?^}", light_elements, re.MULTILINE)
assert element_block, "Virtual light element catalog was not found"
element_cases = re.findall(r"^    case ([A-Za-z0-9_]+)$", element_block.group(0), re.MULTILINE)
assert len(element_cases) == 21, f"Expected 21 virtual light elements, found {len(element_cases)}"
assert len(element_cases) == len(set(element_cases)), "Virtual light element IDs must be unique"
assert "BMWLightPanelView()" in home
assert "21 элемент · без команд автомобилю" in home
panel = (ROOT / "BMWLightStudio/BMWLightPanelView.swift").read_text(encoding="utf-8")
assert "switch element" in panel
assert ".licensePlateLight" in panel
assert "case brakeForceDisplay" in light_elements
assert "case .brakeLights, .thirdBrakeLight, .brakeForceDisplay" in panel

editor = (ROOT / "BMWLightStudio/LightShowEditorView.swift").read_text(encoding="utf-8")
assert "private func toggleElement(" in editor
assert editor.count("case .brakeLights, .thirdBrakeLight, .brakeForceDisplay") == 2
assert "private func setDuration(" in editor
assert "setDuration(duration, for: step)" in editor
assert "100, 150, 200, 300, 500, 750, 1000, 1500, 2000" in editor
assert "steps[index].enabledLights.insert(element)" in editor
assert "steps[index].enabledLights.remove(element)" in editor
assert "nanoseconds: step.durationMilliseconds * 1_000_000" in editor
assert "let delay = speed.durationNanoseconds" not in editor

assert "PlaceholderView(\n                                title: \"Световые шоу\"" not in home
assert "Конструктор и предпросмотр · офлайн" in home
assert "Поделиться отчётом" in home
assert "updatedSnapshot.update(localIdentifier:" in bluetooth
assert "frm87LampSnapshot = updatedSnapshot" in bluetooth
assert "bluetooth.lampStatusSummary(for: item)" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "FRM_87 · STATUS READOUT" in report
assert "Экспериментальные импульсы ON/OFF отражаются отдельно ниже." in report
assert "Постоянное управление исполнительными выходами: ЗАБЛОКИРОВАНО" in report
assert "Блокировка безопасности:" in report
assert "30%02X01" in bluetooth
assert "300107" not in bluetooth
assert "30 01 07" not in bluetooth
assert "_RESET_KURZSCHLUSS_SPERRE" not in bluetooth
assert "commandsVerified = false" in manager

# Offline EDIABASX SGBD references document the FRM_87 / FRM_70 job schemas.
output_research = (ROOT / "docs/FRM_OUTPUT_CONTROL_RESEARCH.md").read_text(encoding="utf-8")
assert "ediabasx-docs-sgbd" in output_research
assert "FRM_87.prg reference" in output_research
assert "FRM_70.prg reference" in output_research
assert "30 01 07 <LAMPNR> <STATE>" in output_research
assert "30 03 07 <LAMPNR> <STATE>" in output_research
line_transport = (ROOT / "BMWLightStudio/BMWLineTransport.swift").read_text(encoding="utf-8")
assert "func requestFixtureSelfTest() -> Bool" in line_transport
assert "[0x30, 0x01, 0x07, 0x02, 0x01]" in line_transport
assert "[0x30, 0x01, 0x07, 0x02, 0x00]" in line_transport
assert "makeLowBeamRequest(enabled: true) == [0x30, 0x22, 0x07, 0x01]" in line_transport
assert "makeLowBeamRequest(enabled: false) == [0x30, 0x22, 0x07, 0x00]" in line_transport
assert "BMWFRM87OutputControl.requestFixtureSelfTest()" in bluetooth
assert "ein = 1" in output_research and "aus = 0" in output_research
assert "All live FRM output execution is disabled" in output_research
assert "Request schema documented by the EDIABASX SGBD reference" in transport
print("PASS: FRM_87 and FRM_70 lamp-control request schemas are documented offline")
print("PASS: documentation does not unlock live actuator execution")

# The only FRM_87 actuation path is an explicit, short, guarded pulse.
assert "enum BMWFRM87OutputControl" in transport
assert "[0x30, 0x01, 0x07, channelID, enabled ? 0x01 : 0x00]" in transport
assert "returnControlRequest: [UInt8] = [0x30, 0x01, 0x00]" in transport
assert "stopDiagnosticSessionRequest: [UInt8] = [0x20]" in transport
for documented_job in (
    'id: "frm87-digital-status"',
    'id: "frm87-short-status"',
    'id: "frm87-lamp-digital"',
    'id: "frm70-digital-status"',
    'id: "frm70-lamp-digital"',
):
    assert documented_job in transport, f"Missing documented FRM job reference: {documented_job}"
assert 'local identifier 0x03' in (ROOT / "BMWLightStudio/BMWFRMProfileCatalog.swift").read_text(encoding="utf-8")
vehicle_catalog = (ROOT / "BMWLightStudio/BMWLineTransport.swift").read_text(encoding="utf-8")
assert re.search(r'\.init\(id: "e9x-frm1".*?prgReference: "FRM_87\.prg"', vehicle_catalog)
assert re.search(r'\.init\(id: "e9x-frm23".*?prgReference: "FRM_70\.prg"', vehicle_catalog)

assert "func canRunFRM87Test(for function: LightFunction) -> Bool" in bluetooth
assert "private let frm87OutputControlVerified = false" in bluetooth
assert "Постоянное управление исполнительными выходами: ЗАБЛОКИРОВАНО" in report
assert "Управление исполнительными выходами FRM_87: ПОЛНОСТЬЮ ЗАБЛОКИРОВАНО" in report

assert "let requestHex: String" in bluetooth
assert "requestHex: command" in bluetooth
assert "Request HEX:" in report
assert 'Text("REQ: \\(record.requestHex.isEmpty ? "—" : record.requestHex)")' in (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
assert "func performFRM87LampPulse(for function: LightFunction) async" in bluetooth
assert "Тест лампы ещё выполняется; параллельная диагностика заблокирована" in bluetooth
assert "BLE disconnect blocked while FRM_87 output test is running" in bluetooth
assert "Task.sleep(nanoseconds: 2_000_000_000)" in bluetooth
assert "setFRM87OutputSafetyLockout(true)" in bluetooth
assert 'UserDefaults.standard.bool(forKey: "BMWLightStudio.FRM87OutputSafetyLockout")' in bluetooth
assert "clearFRM87OutputSafetyLockoutAfterPowerCycle" in bluetooth
assert "Подтверждаю: зажигание выключено, адаптер отключён" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "bluetooth.performFRM87ExperimentalLampPulse(for: function)" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "activeFRM87FunctionID" in bluetooth
assert '"Выполняется…"' in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert 'Button("Отправить ON → OFF", role: .destructive)' in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "отправка управления заблокирована" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "_RESET_KURZSCHLUSS_SPERRE" not in bluetooth




# Preserve each read-only ECU identification request as a structured result.
assert "struct BMWECUIdentificationRecord" in bluetooth
assert "identifierBytes: [UInt8]" in bluetooth
assert "identificationRecord.confirmsKnownBMWFRMPartNumber" in bluetooth
assert "guard status == .positive" in bluetooth
assert "enum BMWECUProbeStatus" in bluetooth
assert "ecuIdentificationRecords: [BMWECUIdentificationRecord]" in bluetooth
status_markers = {
    ".positive": "status: .positive",
    ".negative": "? .negative :",
    ".timeout": "status: .timeout",
    ".malformed": "status: .malformed",
    ".addressMismatch": "status: .addressMismatch",
    ".unexpectedResponse": ": .unexpectedResponse",
}
for status, marker in status_markers.items():
    assert marker in bluetooth, f"ECU identification status {status} is not recorded"
assert "recordECUProbe(" in bluetooth
assert "================ РЕЗУЛЬТАТЫ ECU IDENTIFICATION =================" in report
for field in ("record.status.rawValue", "record.rawFrameHex", "record.identifierHex",
              "record.targetAddress", "record.sourceAddress", "record.checksumValid"):
    assert field in report, f"Diagnostic report omits structured field {field}"
assert "Аппаратная идентификация FRM:" in report
assert "FRM_87 LAMPNRTEXTE" in report
assert "исходное состояние каждого выхода пока нельзя надёжно декодировать и восстановить" in report

print("PASS: ECU probes retain individual status, addresses, checksum, raw frame, and identifier bytes")

protocol_view = (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
assert "Последние запросы ECU" in protocol_view
assert "manager.ecuIdentificationRecords" in protocol_view
assert "record.status.rawValue" in protocol_view
assert "durationMilliseconds: Int?" in bluetooth
assert "let probeDuration = Int(" in bluetooth
assert "record.durationMilliseconds" in report
assert "record.durationMilliseconds" in protocol_view
assert "record.identifierHex" in protocol_view
assert "record.decodedBMWManufacturerPartNumber" in protocol_view
assert "record.decodedECUHardwareNumber" in protocol_view
assert "record.decodedSupplierSerial" in protocol_view
assert "Аппаратная идентификация FRM" in protocol_view
assert "identificationRecords: manager.ecuIdentificationRecords" in protocol_view
assert "FRM контролирует электрические выходы" in protocol_view

print("PASS: live protocol panel displays recent ECU identification results")

signed_workflow = (ROOT / ".github/workflows/build-signed-ipa.yml").read_text(encoding="utf-8")
for required_signing_setting in (
    "workflow_dispatch:",
    "APPLE_TEAM_ID",
    "IOS_CERTIFICATE_BASE64",
    "IOS_CERTIFICATE_PASSWORD",
    "IOS_PROVISIONING_PROFILE_BASE64",
    "IOS_KEYCHAIN_PASSWORD",
    "CODE_SIGNING_REQUIRED=YES",
    "PROVISIONING_PROFILE_SPECIFIER",
    "ad-hoc",
    "development",
    "BMWLightStudio-signed.ipa",
):
    assert required_signing_setting in signed_workflow, (
        f"Signed IPA workflow is missing {required_signing_setting}"
    )
assert "PROFILE_APP_ID" in signed_workflow and "Team ID does not match" in signed_workflow
assert "Signed installation without a local Mac" in (ROOT / "README.md").read_text(encoding="utf-8")
readme = (ROOT / "README.md").read_text(encoding="utf-8")
for sideload_requirement in (
    "Free iPhone installation from Windows",
    "BMWLightStudio-unsigned.ipa",
    "sideloadly.io",
    "Developer Mode",
    "valid for 7 days",
    "up to 3 sideloaded apps",
):
    assert sideload_requirement in readme, (
        f"Windows sideload instructions are missing {sideload_requirement}"
    )

print("PASS: signed IPA workflow validates Apple team, bundle ID, certificate, and profile")


assert "static var all: [LightFunction]" in models
assert "front + rear" in models
home = (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "func updateFRMVerification(_ verified: Bool)" in manager
assert "lightCommands.updateFRMVerification(" in home
assert "$0.confirmsKnownBMWFRMPartNumber" in home
assert "commandsVerified = false" in manager
assert "title: \"Диагностика FRM_87\"" in home
assert "items: LightCatalog.all" in home
assert "BMWDiagnosticAnalyzerView(manager: bluetooth)" in home
analyzer_view = (ROOT / "BMWLightStudio/BMWDiagnosticAnalyzerView.swift").read_text(encoding="utf-8")
assert "message.range(of: \"] \")" in analyzer_view
assert "message.hasPrefix(\"[\")" in analyzer_view
assert "return Array(results.suffix(30))" in analyzer_view
assert "BMWDiagnosticResponseAnalyzer.analyze($0)" in analyzer_view
assert "BMWFRM87RawStatusDecoder.capturedFixtureSelfTest()" in analyzer_view
assert "Структуры статусов FRM_87" in analyzer_view
assert "self.appendAnalyzedDiagnosticResponse(raw)" in bluetooth
assert "appendAnalyzedDiagnosticResponse(raw)" in bluetooth
assert bluetooth.count("appendAnalyzedDiagnosticResponse(raw)") >= 2
protocol_view = (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
for raw_evidence_field in (
    "record.rawResponse",
    "record.rawFrameHex",
    "record.payloadHex",
    "record.checksumValid",
    "record.targetAddress",
    "record.sourceAddress",
):
    assert raw_evidence_field in protocol_view, (
        f"FRM status evidence panel is missing {raw_evidence_field}"
    )
assert "manager: lightCommands" in home

print("PASS: FRM diagnostics lists all 21 front and rear functions behind both safety gates")









# The FRM_87 response bytes are retained as raw evidence only. A positive
# transport-level reply must never be reported as decoded lamp/channel status.
assert "let positiveStatusIdentifiers = Set(" in bluetooth
assert "получено ответов статусов:" in bluetooth
assert "формат каналов не декодирован" in bluetooth
for misleading_status in (
    "состояния, флаги КЗ и счётчики считаны",
    "состояния и флаги КЗ считаны",
    "статусы ламп доступны частично",
):
    assert misleading_status not in bluetooth, (
        f"Unverified FRM_87 payload was presented as decoded: {misleading_status}"
    )
assert "Статусы и краткие тесты" not in home
assert "Идентификация и сырые ответы" in home
assert "Профили световых блоков E-серии" in home

project = (ROOT / "BMWLightStudio.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
assert project.count('INFOPLIST_KEY_CFBundleDisplayName = "BMW Light Studio"') == 2
assert project.count("MARKETING_VERSION = 1.0") == 2
assert project.count("CURRENT_PROJECT_VERSION = 1") == 2
assert project.count("TARGETED_DEVICE_FAMILY = 1") == 2

editor = (ROOT / "BMWLightStudio/LightShowEditorView.swift").read_text(encoding="utf-8")
library = (ROOT / "BMWLightStudio/BMWLightShowLibrary.swift").read_text(encoding="utf-8")
assert "showDeleteScenarioConfirmation" in editor
assert "scenarioPendingDeletion = scenario.id" in editor
assert "library.delete(id: id)" in editor
assert "Button(\"Удалить\", role: .destructive)" in editor
assert "func delete(id: UUID)" in library

print("PASS: saved light-show scenarios can be deleted with explicit confirmation")

print("PASS: positive FRM_87 replies are not misreported as decoded lamp states")
print("PASS: app bundle has an iPhone-only display name and version metadata")


# Enforce the FRM actuator lockout by control-flow order, not just by
# checking that a lockout string exists somewhere in the source.
control_sender_start = bluetooth.index("private func sendFRM87ControlRequest(")
control_sender_end = bluetooth.index("\n    /// Reads only FRM_87", control_sender_start)
control_sender = bluetooth[control_sender_start:control_sender_end]
lock_position = control_sender.index("guard frm87ExperimentalOutputControlEnabled else {")
send_position = control_sender.index("await sendELMCommand(")
assert lock_position < send_position, (
    "FRM actuator lockout must execute before the first BLE/ELM write"
)
assert 'requestHex: ""' in control_sender
assert "status: .blocked" in control_sender

status_probe_start = bluetooth.index("private func readFRM87StatusProbe(")
status_probe_end = bluetooth.index("\n    private func sendFRM87ControlRequest(", status_probe_start)
status_probe = bluetooth[status_probe_start:status_probe_end]
assert 'String(format: "30%02X01", localIdentifier)' in status_probe, (
    "FRM status reads must use ReportCurrentState option 0x01"
)
assert not re.search(r'String\(format: "30%02X07"|let command = "3007', status_probe), (
    "ShortTermAdjustment option 0x07 must never appear in the read-only status path"
)

pulse_start = bluetooth.index("func performFRM87LampPulse(for function: LightFunction) async")
pulse_end = bluetooth.index("\n    private func ", pulse_start)
pulse = bluetooth[pulse_start:pulse_end]
pulse_guard = pulse.index("guard canRunFRM87Test(for: function) else {")
first_control_call = pulse.index("sendFRM87ControlRequest(")
assert pulse_guard < first_control_call, (
    "Lamp pulse must pass the hard verification gate before any control request"
)
assert "private let frm87OutputControlVerified = false" in bluetooth
assert "commandsVerified = false" in manager
assert "commandsVerified = true" not in manager

print("PASS: FRM actuator lockout is checked before BLE writes")
print("PASS: read-only FRM status probes cannot use ShortTermAdjustment")
print("PASS: lamp pulse requires the hard verification gate before control requests")

# Experimental FRM_87 output is a separate, explicitly confirmed one-second pulse.
experimental_start = bluetooth.index("func performFRM87ExperimentalLampPulse(for function: LightFunction) async")
experimental_end = bluetooth.index("\n    func lampStatusSummary", experimental_start)
experimental_pulse = bluetooth[experimental_start:experimental_end]
experimental_guard = experimental_pulse.index("guard canRunFRM87ExperimentalOutput(for: function) else {")
experimental_first_write = experimental_pulse.index("sendFRM87ControlRequest(")
assert experimental_guard < experimental_first_write
assert "enabled: true" in experimental_pulse and "enabled: false" in experimental_pulse
assert "returnControlRequest" in experimental_pulse
assert "stopDiagnosticSessionRequest" in experimental_pulse
assert "setFRM87OutputSafetyLockout(true)" in experimental_pulse
assert "Task.sleep(nanoseconds: 1_000_000_000)" in experimental_pulse
assert "wait interrupted; continuing with OFF recovery" in experimental_pulse
assert "task cancelled; OFF recovery will still be attempted" in experimental_pulse
assert "requiresSafetyLockout(" in experimental_pulse
assert "recoveryFixtureSelfTest()" in line_transport
assert "offConfirmed: false" in line_transport
assert "returnControlConfirmed: false" in line_transport
assert "usedSessionFallback: true" in line_transport
assert "Принудительное завершение приложения, сбой iOS или потеря питания адаптера могут прервать OFF-команду" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert "func canRunFRM87ExperimentalOutput(for function: LightFunction) -> Bool" in bluetooth
assert "channels.allSatisfy { $0 <= 0x1F }" in bluetooth
assert "bluetooth.performFRM87ExperimentalLampPulse(for: function)" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
assert ".disabled(!bluetooth.canRunFRM87ExperimentalOutput(for: item))" in (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
print("PASS: experimental FRM_87 pulse is identity-gated, time-limited, sends OFF and releases ECU control")


# The transport screen must show live evidence instead of stale hard-coded
# adapter firmware, generic OBD, or FRM-disconnected claims.
transport_view = (ROOT / "BMWLightStudio/BMWDiagnosticTransportView.swift").read_text(encoding="utf-8")
for live_binding in (
    "manager.isConnected",
    "manager.adapterName",
    "manager.obdReady",
    "manager.bmwGT1ProfileReady",
    "manager.ecuIdentificationRecords",
    "manager.gattDetails",
    "manager.frm87ServiceRecords",
):
    assert live_binding in transport_view, (
        f"Live diagnostic transport screen is missing {live_binding}"
    )
for stale_claim in (
    "ELM327 v2.2",
    "Hardware 1.2",
    "Прошивка 5.4.3",
    "FRM1",
    "29.11.2026",
):
    assert stale_claim not in transport_view, (
        f"Stale hard-coded transport claim remains: {stale_claim}"
    )
assert "BMWDiagnosticTransportView(manager: bluetooth)" in home
print("PASS: transport screen uses current adapter, ECU, GATT, and FRM evidence")


# BLE lifecycle regression checks: stale callbacks must not erase a newer
# connection, and every failed/disconnected path must clear transport readiness.
connecting_id = bluetooth.index("private var connectingPeripheralID: UUID?")
connect_method = bluetooth[bluetooth.index("func connectFirstVLinker()"):bluetooth.index("func disconnect()")]
assert "connectingPeripheralID = match.identifier" in connect_method
connect_callback = bluetooth[bluetooth.index("didConnect peripheral: CBPeripheral"):bluetooth.index("didFailToConnect peripheral: CBPeripheral")]
assert "guard connectingPeripheralID == peripheral.identifier else" in connect_callback
assert connect_callback.index("guard connectingPeripheralID") < connect_callback.index("connectedPeripheral = peripheral")
fail_callback = bluetooth[bluetooth.index("didFailToConnect peripheral: CBPeripheral"):bluetooth.index("didDisconnectPeripheral peripheral: CBPeripheral")]
assert "guard connectingPeripheralID == peripheral.identifier else" in fail_callback
assert "resetTransportState(message:" in fail_callback
disconnect_callback = bluetooth[bluetooth.index("didDisconnectPeripheral peripheral: CBPeripheral"):bluetooth.index("// MARK: - CBPeripheralDelegate")]
assert "guard connectedPeripheral?.identifier == peripheral.identifier" in disconnect_callback
assert "resetTransportState(message:" in disconnect_callback
reset_start = bluetooth.index("private func resetTransportState(message: String)")
reset_end = bluetooth.index("// MARK: - CBPeripheralDelegate", reset_start)
reset_helper = bluetooth[reset_start:reset_end]
for cleared_state in (
    "isConnected = false",
    "obdReady = false",
    "bmwGT1ProfileReady = false",
    "bmwProtocolInitialized = false",
    "selectedProfile = nil",
    "connectedPeripheral = nil",
    "obdWriteCharacteristic = nil",
    "obdNotifyCharacteristic = nil",
    "bmwNativeCharacteristic = nil",
    "responseBuffer = \"\"",
):
    assert cleared_state in reset_helper, f"Disconnect cleanup omits {cleared_state}"
assert "Отменено ожидающее BLE-подключение" in bluetooth
assert '@State private var response = ""' in (ROOT / "BMWLightStudio/BMWDiagnosticAnalyzerView.swift").read_text(encoding="utf-8")
assert "Вставь HEX-ответ диагностического адаптера" in (ROOT / "BMWLightStudio/BMWDiagnosticAnalyzerView.swift").read_text(encoding="utf-8")
print("PASS: BLE pending/connected callbacks are identity-guarded and transport state is reset")
print("PASS: manual analyzer starts empty and never preloads synthetic adapter responses")

for delegate_name in (
    "didDiscoverServices error:",
    "didDiscoverCharacteristicsFor service:",
    "didUpdateNotificationStateFor characteristic:",
    "didUpdateValueFor characteristic:",
    "didWriteValueFor characteristic:",
    "didReadRSSI RSSI:",
):
    delegate_start = bluetooth.index(delegate_name)
    body_start = bluetooth.index("{", delegate_start)
    body = bluetooth[body_start:body_start + 350]
    assert "guard connectedPeripheral?.identifier == peripheral.identifier else" in body, (
        f"Stale GATT callback is not identity-guarded: {delegate_name}"
    )
print("PASS: GATT discovery, notifications, RX/TX, and RSSI callbacks ignore inactive peripherals")


capture_comparison = (ROOT / "BMWLightStudio/BMWFRMCaptureComparisonView.swift").read_text(encoding="utf-8")
assert "compareShortCircuitCounters" in capture_comparison
assert "payload.count == 73" in capture_comparison
assert "UInt8(0)...UInt8(0x22)" in capture_comparison
assert "let offset = 3 + Int(recordID) * 2" in capture_comparison
assert 'Запись %02X: %02X → %02X' in capture_comparison
assert "counterBaseline.count == 73" in capture_comparison
assert 'counterComparison[0].changedBytes == ["Запись 00: 00 → 11", "Запись 0D: 00 → 32", "Запись 22: 00 → 7F"]' in capture_comparison
assert 'malformedCounterComparison[0].changedBytes == ["Байт 29: 0D → 0C"]' in capture_comparison
for required_capture_behavior in (
    "static func parse(_ report: String)",
    "status.localizedCaseInsensitiveContains(\"ПОЛОЖИТЕЛЬНЫЙ\")",
    "checksumValid",
    "static func compare(",
    "Payload HEX:",
    "RAW payload не изменился",
    "Для 300201 отображаются только изменившиеся индексированные каналы",
    "Номера каналов не расшифрованы в названия ламп",
    "Изменено каналов: \\(changes.count)",
):
    assert required_capture_behavior in capture_comparison, (
        f"FRM capture comparison is missing safe behavior: {required_capture_behavior}"
    )
assert "BMWFRMCaptureComparisonView(manager: bluetooth)" in home
for required_live_capture in (
    "@ObservedObject var manager: BluetoothManager",
    "private var hasLiveFRMStatus: Bool",
    "$0.command.hasPrefix(\"STATUS_\") &&",
    "$0.status == .positive",
    "$0.checksumValid",
    "$0.targetAddress == 0xF1",
    "$0.sourceAddress == 0x72",
    "!$0.payloadHex.isEmpty",
    "baselineReport = manager.fullDiagnosticReport",
    "captureReport = manager.fullDiagnosticReport",
    ".disabled(!manager.isConnected || manager.obdTestRunning || !hasLiveFRMStatus)",
):
    assert required_live_capture in capture_comparison, (
        f"FRM comparison is missing live capture behavior: {required_live_capture}"
    )
assert capture_comparison.count(
    ".disabled(!manager.isConnected || manager.obdTestRunning || !hasLiveFRMStatus)"
) == 2, "Both baseline and changed-state capture buttons must require fresh positive FRM status"
print("PASS: both FRM snapshot buttons require a live positive status response")
print("PASS: FRM report comparison is read-only and compares only positive checksum-valid RAW payloads")
assert "static func capturedFixtureSelfTest() -> Bool" in capture_comparison
assert 'deltas[0].changedBytes == ["Байт 3: 00 → 01"]' in capture_comparison
assert "invalid.isEmpty" in capture_comparison
assert "private static func parseRawKWPLog(_ report: String)" in capture_comparison
assert "BMWKWPCodec.parseFrame(bytes)" in capture_comparison
assert "frame.target == 0xF1" in capture_comparison
assert "frame.source == 0x72" in capture_comparison
assert "rawRecords[0].payload == capturedPayload" in capture_comparison
assert "uniquingKeysWith: { _, latest in latest }" in capture_comparison
assert "latestSampleComparison[0].changedBytes == [\"Канал 0D: 11E4 → 1122\"]" in capture_comparison
assert "malformedIndexComparison[0].changedBytes == [\"Байт 42: 0D → 0C\"]" in capture_comparison
assert "malformedIndexedPayload[3 + 0x0D * 3] = 0x0C" in capture_comparison
assert "compareDigitalChannels(" in capture_comparison
assert "Канал %02X: %04X → %04X" in capture_comparison
assert "no lamp names or" in capture_comparison
assert "rawRecords.count == 2" in capture_comparison
assert "parse(invalidRawLog).isEmpty" in capture_comparison
print("PASS: FRM comparator imports raw ELM/KWP logs, validates ECU addresses/checksum, rejects corruption, and uses the latest repeated sample")

bluetooth_state_handler = bluetooth[bluetooth.index("func centralManagerDidUpdateState"):bluetooth.index("func centralManager(")]
for unavailable_state in (".poweredOff:", ".unauthorized:", ".unsupported:", ".resetting:", ".unknown:", "@unknown default:"):
    branch_start = bluetooth_state_handler.index(unavailable_state)
    branch_end = bluetooth_state_handler.find("\n        case ", branch_start + len(unavailable_state))
    if branch_end < 0:
        branch_end = bluetooth_state_handler.find("\n        @unknown default:", branch_start + len(unavailable_state))
    if branch_end < 0:
        branch_end = len(bluetooth_state_handler)
    assert "resetTransportState(message:" in bluetooth_state_handler[branch_start:branch_end], (
        f"Bluetooth unavailable state does not reset stale transport state: {unavailable_state}"
    )
print("PASS: Bluetooth radio/permission/reset states clear stale adapter readiness")

project_file = (ROOT / "BMWLightStudio.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
assert "BMWFRMCaptureComparisonView.swift" in project_file
assert "A1000000000000000000001A" in project_file
assert "A2000000000000000000001A" in project_file
print("PASS: FRM capture comparison source is registered in the Xcode app target")


# The vehicle-independent FRM registry must fail closed for unknown variants.
assert "enum BMWFRMProfileCatalog" in transport
assert 'manufacturerPartNumbers: ["9128184"]' in transport
assert 'sgbdIdentifiers: ["FRM_87"]' in transport
assert 'id: "frm70-reference"' in transport
assert 'id: "frm2-pending"' in transport
assert 'id: "frm3-pending"' in transport
assert "return matches.count == 1 ? matches[0] : nil" in transport
assert "outputControlVerified: false" in transport
assert "var canReadLiveStatus: Bool" in transport
assert "model year, chassis, ECU address" in transport.lower() or "model year" in transport.lower()
assert "Vehicle-independent FRM profile architecture" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "The user vehicle is no longer a development dependency." in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
print("PASS: vehicle-independent FRM registry has explicit FRM1/FRM2/FRM3 entries and exact-match resolution")
print("PASS: every registered profile keeps actuator control disabled")


profile_view = (ROOT / "BMWLightStudio/BMWProtocolAssessmentView.swift").read_text(encoding="utf-8")
assert "BMWFRMProfileCatalog.profiles" in profile_view
assert "РЕЕСТР ПРОФИЛЕЙ FRM E-СЕРИИ" in profile_view
print("PASS: diagnostic screen exposes the vehicle-independent FRM profile registry")


assert "enum BMWFRMVehicleProfileCatalog" in transport
for vehicle_profile_id in ("e8x-frm1", "e8x-frm23", "e9x-frm1", "e9x-frm23"):
    assert f'id: "{vehicle_profile_id}"' in transport
assert 'diagnosticBus: "BMW K-Line"' in transport
assert 'diagnosticBus: "D-CAN"' in transport
assert "liveControlVerified: false" in transport
assert "BMWLightingModuleVehicleCatalog.profiles" in profile_view
assert "МАТРИЦА АВТОМОБИЛЕЙ И СВЕТОВЫХ БЛОКОВ" in profile_view
assert "E81 / E82 / E87 / E88" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "E90 / E91 / E92 / E93" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
print("PASS: E8x/E9x FRM1 and FRM2/FRM3 vehicle-bus matrix is catalogued as reference-only")


# Full public E-series lighting-module reference matrix. All rows remain non-actuating.
lighting_transport = transport
for profile_id in (
    "e60-e61-vfl-lm1", "e60-e61-lci-lm2",
    "e63-e64-vfl-lm1", "e63-e64-lci-lm2", "e65-e66-lme65",
    "e8x-frm1", "e8x-frm23", "e9x-frm1", "e9x-frm23",
):
    assert f'id: "{profile_id}"' in lighting_transport, f"Missing lighting profile {profile_id}"
assert "let sgbd: String?" in lighting_transport
assert 'sgbd: nil' in lighting_transport, "LM profiles must not invent unpublished SGBD identifiers"
assert "outputControlEnabled: false" in lighting_transport
assert "BMWLightingModuleVehicleCatalog.profiles" in profile_view
for chassis in ("E60 / E61", "E63 / E64", "E65 / E66", "E81 / E82 / E87 / E88", "E90 / E91 / E92 / E93"):
    assert chassis in profile_view or chassis in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "E60 / E61 · VFL" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "E65 / E66" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "not every vehicle/adapter combination has been tested" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
print("PASS: E-series lighting matrix includes LM and FRM families, exact source rows, and no guessed SGBD values")


# Published Tool32 LampNrTexte references are separate for FRM1 and FRM2/3.
assert "struct BMWFRMLampReferenceEntry" in transport
assert "enum BMWFRMLampReferenceCatalog" in transport
assert "BMWFRMLampReferenceCatalog.frm87" in profile_view
assert "BMWFRMLampReferenceCatalog.frm70" in profile_view
assert "selectedLampReferenceProfile" in profile_view
assert "Это не команды включения ламп." in profile_view
frm87_refs = transport.split("static let frm87:", 1)[1].split("static let frm70:", 1)[0]
frm70_refs = transport.split("static let frm70:", 1)[1].split("// MARK: - BMW K-Line transport", 1)[0]
assert len(re.findall(r"\.init\(id: 0x[0-9A-F]{2},", frm87_refs)) == 32
assert len(re.findall(r"\.init\(id: 0x[0-9A-F]{2},", frm70_refs)) == 38
assert "Tool32 lamp-output/counter/reset argument references" in transport
assert "_RESET_KURZSCHLUSS_SPERRE" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "not their meaning in the raw" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8")
assert "the app does not execute reset jobs" in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8").lower()
print("PASS: FRM1 and FRM2/3 LampNrTexte tables include 32 and 38 job-argument entries; status decoding remains separate")

assert 'prgReference: "LM60.prg"' in transport
assert 'prgReference: "LM_e65.prg"' in transport
assert "PRG: " in profile_view
print("PASS: published LM60.prg and LM_e65.prg references are displayed without inventing SGBD names")


# Tool32 job names are kept as non-executable references by ECU family.
assert "enum BMWTool32JobCatalog" in transport
assert "BMWTool32JobCatalog.jobs" in profile_view
assert 'jobName: "steuern_lampen_digital"' in transport
assert 'jobName: "_RESET_KURZSCHLUSS_SPERRE"' in transport
assert 'jobName: "STEUERN_RESET_KURZSCHLUSSABSCHALTUNG"' in transport
assert "reportedExecuted" in transport
assert "здесь они не запускаются" in profile_view.lower()
assert "the app does not execute them." in (ROOT / "docs/FRM_PROFILE_ARCHITECTURE.md").read_text(encoding="utf-8").lower()
print("PASS: Tool32 job references are catalogued by ECU family and remain non-executable")


# Native EDIABASX embedded engine is pinned and compiled into the iOS app.
project_text = (ROOT / "BMWLightStudio.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
bridge_header = (ROOT / "BMWLightStudio/BMWLightStudio-Bridging-Header.h").read_text(encoding="utf-8")
bridge_c = (ROOT / "BMWLightStudio/BMWEDIABASCoreBridge.c").read_text(encoding="utf-8")
bridge_h = (ROOT / "BMWLightStudio/BMWEDIABASCoreBridge.h").read_text(encoding="utf-8")
prg_view = (ROOT / "BMWLightStudio/BMWPRGInspectorView.swift").read_text(encoding="utf-8")
home_view = (ROOT / "BMWLightStudio/HomeView.swift").read_text(encoding="utf-8")
gitmodules = (ROOT / ".gitmodules").read_text(encoding="utf-8")
build_workflow = (ROOT / ".github/workflows/build-ipa.yml").read_text(encoding="utf-8")
safety_workflow = (ROOT / ".github/workflows/catalog-safety.yml").read_text(encoding="utf-8")
engine_doc = (ROOT / "docs/EDIABAS_ENGINE_RESEARCH.md").read_text(encoding="utf-8")
assert "vendor/ediabasx-embedded" in gitmodules
assert "submodules: true" in build_workflow and "submodules: true" in safety_workflow
assert "BMWLightStudio/BMWLightStudio-Bridging-Header.h" in project_text
assert "vendor/ediabasx-embedded/include" in project_text
for c_file in (
    "prg.c", "registers.c", "flags.c", "stack.c", "vm.c", "ediabas.c",
    "opcodes_arith.c", "opcodes_flow.c", "opcodes_string.c", "opcodes_result.c",
    "opcodes_table.c", "opcodes_comm.c", "opcodes_misc.c", "result.c", "table.c",
    "decode.c", "probe.c",
):
    assert f"vendor/ediabasx-embedded/src/{c_file}" in project_text, f"EDIABASX source not in iOS target: {c_file}"
assert '#import "BMWEDIABASCoreBridge.h"' in bridge_header
assert "host.async = 1" in bridge_c
assert "probe_ediabas_reply_file" in bridge_c and "probe_ediabas_resume" in bridge_c
assert "bmw_probe_job_arg_count" in bridge_c and "bmw_probe_job_result_count" in bridge_c
assert ".fileImporter(" in prg_view and "bmw_probe_load_sgbd" in prg_view
assert "bmw_probe_job_count" in prg_view and "bmw_probe_job_name" in prg_view
assert prg_view.count("bmw_probe_exec(") == 1, "Only the guarded offline dry-run may execute a PRG job"
assert "BMWPRGInspectorView()" in home_view
assert "E90 · 2006" not in home_view
assert "Based on PROBE by Michał Jaskólski" in prg_view
assert "AGPL-3.0-only" in engine_doc and "No arbitrary Tool32 job" in engine_doc
print("PASS: native EDIABASX C core, async PROBE bridge, and offline PRG inspector are integrated")


# Preserve AGPL source and required PROBE attribution in the distributed app.
assert (ROOT / "LICENSE").read_text(encoding="utf-8").startswith("                    GNU AFFERO GENERAL PUBLIC LICENSE")
assert "Based on PROBE by Michał Jaskólski" in (ROOT / "NOTICE.md").read_text(encoding="utf-8")
assert "Based on PROBE by Michał Jaskólski" in home_view
assert "AGPL-3.0" in home_view
assert "cmake --build build-ediabasx" in (ROOT / ".github/workflows/catalog-safety.yml").read_text(encoding="utf-8")
print("PASS: AGPL-3.0 license, required attribution, and embedded engine C tests are wired into the project")


assert "edxn_prg_describe" in bridge_c
assert "bmw_probe_description_count" in bridge_c
assert "bmw_probe_description_key" in bridge_c
assert "bmw_probe_description_value" in bridge_c
assert "bmw_probe_description_count(session)" in prg_view
assert "Пояснение аргумента" in prg_view
assert "selectedJobName" in prg_view
print("PASS: PRG inspector exposes per-job argument and result descriptions without executing jobs")

assert "BMWPRGInspectorView.swift in Sources" in project_text
assert "BMWPRGInspectorView.swift" in project_text
print("PASS: PRG Inspector is registered as a compiled Swift source in the Xcode target")

assert "LICENSE in Resources" in project_text
assert "NOTICE.md in Resources" in project_text
assert "A10000000000000000000043, A10000000000000000000044" in project_text
assert "Лицензия AGPL-3.0" in home_view
print("PASS: AGPL license and upstream NOTICE are bundled and linked from the app")

ipa_workflow = (ROOT / ".github/workflows/build-ipa.yml").read_text(encoding="utf-8")
assert "runs-on: macos-15" in ipa_workflow
assert "cancel-in-progress: false" in ipa_workflow
print("PASS: IPA workflow queues unsigned builds on the macOS 15 hosted runner")


# Offline PRG dry-run stops before the first wire operation.
assert "func runOfflineDryRun(arguments: String)" in prg_view
assert "bmw_probe_exec(session, jobName, arguments)" in prg_view
assert "case 5, 17:" in prg_view
assert "ПЕРЕДАЧА НЕ ВЫПОЛНЯЛАСЬ" in prg_view
dry_run_source = prg_view.split("func runOfflineDryRun", 1)[1].split("private func serviceFileRequests", 1)[0]
assert "BluetoothManager" not in dry_run_source
assert "never writes to the adapter" in engine_doc
print("PASS: offline PRG job analysis stops before SEND/RAW and never accesses Bluetooth transport")

assert "BMWFRMProfileCatalog.profile(" in prg_view
assert "sgbdIdentifier: model.ecuName" in prg_view
assert "Нет точного совпадения · raw only" in prg_view
print("PASS: imported SGBD is matched only by exact FRM identifier; unknown PRG remains raw-only")

assert "BMWLightingModulePRGReferenceCatalog.profiles.first(where:" in prg_view
assert "$0.prgReference?.lowercased() == selectedFileName.lowercased()" in prg_view
assert "Справочные кузова" in prg_view
print("PASS: LM60/LM_e65 PRG files map by exact published filename without invented SGBD identifiers")

# FRM2 and FRM3 are explicit pending profiles, never inherited FRM_87 support.
profile_catalog = (ROOT / "BMWLightStudio/BMWFRMProfileCatalog.swift").read_text(encoding="utf-8")
for identifier in ("FRM_87", "FRM_70", "FRM2", "FRM3"):
    assert f'identifier: "{identifier}"' in profile_catalog, (
        f"Missing explicit FRM profile registry entry: {identifier}"
    )
for pending_identifier in ("FRM_70", "FRM2", "FRM3"):
    block = profile_catalog.split(f'identifier: "{pending_identifier}"', 1)[1].split("BMWFRMProfile(", 1)[0]
    assert "readiness: .researchOnly" in block, (
        f"{pending_identifier} must remain research-only"
    )
assert "return profiles.first { $0.identifier == normalized }" in profile_catalog
assert "manufacturerPartNumber == 9_128_184" in profile_catalog
print("PASS: FRM_87, FRM_70, FRM2, and FRM3 are separate exact-match profiles; only FRM_87 is read-only verified")


# The read-only FRM_87 status inspector exposes indexed payloads without assigning semantics.
assert "BMWFRM87RawStatusView(bluetooth: bluetooth)" in home_view
assert "refreshFRM87StatusForDisplay()" in home_view
assert "STATUS_LAMPEN_DIGITAL · 0x02" in home_view
assert "STATUS_LAMPEN_KURZSCHLUSS · 0x14" in home_view
assert "STATUS_LAMPEN_KURZSCHLUSS_COUNTER · 0x16" in home_view
assert "Индекс записи не считается номером LampNrTexte" in home_view
assert "func refreshFRM87StatusForDisplay() async" in bluetooth
assert "await runFRM87StatusProbes()" in bluetooth
assert "ReportCurrentState only" in bluetooth
print("PASS: FRM_87 status inspector refreshes documented read-only jobs and presents raw indexed records without guessing ON/OFF semantics")


# Status refresh must remain read-only and the research note must match the shipped UI.
status_refresh = bluetooth[bluetooth.index("func refreshFRM87StatusForDisplay() async"):]
status_refresh = status_refresh[:status_refresh.index("private func setFRM87OutputSafetyLockout")]
assert "identityConfirmed" in status_refresh
assert "obdTestRunning = true" in status_refresh
assert "await runFRM87StatusProbes()" in status_refresh
assert "makeLampDigitalRequest" not in status_refresh
assert "sendFRM87ControlRequest" not in status_refresh
research_doc = (ROOT / "docs/FRM_OUTPUT_CONTROL_RESEARCH.md").read_text(encoding="utf-8")
assert "read-only **FRM_87 status inspector**" in research_doc
assert "original `FRM_87.prg` binary is not present" in research_doc
print("PASS: status refresh is identity-gated and read-only; documentation records the PRG extraction limitation")
