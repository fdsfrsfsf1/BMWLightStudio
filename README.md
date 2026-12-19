# BMW Light Studio

iOS companion app for BMW E-series lighting diagnostics and FRM output-control research. The architecture is profile-based and is not tied to one vehicle. Live functions are enabled only for ECU variants with independently verified identification, status layouts, actuator requests, and safe control restoration.

## Current implementation

- BLE discovery and connection to the observed vLinker GATT profile:
  - Service `18F0`
  - Receive / notify characteristic `2AF0`
  - Transmit characteristic `2AF1`
- ELM327 setup for BMW K-Line / KWP Fast Init (`ATSP5`, `ATST40`).
- Read-only identification probes to ECU address `0x72`: `1A80`, `1A87`, `1A89`, and `1A91`.
- FRM_87 read-only status requests; raw positive responses are retained, but channel values are not decoded because the captured payload layouts are not yet verified. The connection panel now exposes the raw adapter response, validated KWP frame, payload, ECU addresses, and checksum status for each recent probe.
- The public EDIABASX SGBD references document the FRM_87 and FRM_70 `STEUERN_LAMPEN_DIGITAL` job schemas, argument tables, and KWP request layouts. FRM_87 now has a narrowly gated experimental one-second ON → OFF pulse after exact identity and KWP transport checks; it is not field-verified. Permanent toggles and FRM_70 live output remain disabled.
- KWP frame validation, address checks, checksum checks, and structured per-probe reporting. Offline regression fixtures also reject wrong ECU addresses, truncated extended frames, and zero-length extended payloads.
- A dedicated response analyzer is reachable from the home screen and displays normalized live ECU identification and FRM_87 status responses, alongside manual HEX-frame analysis.
- FRM capture comparison can take the before/after snapshots directly from the connected diagnostic session after a positive FRM_87 status response; it still compares only checksum-valid raw data and does not invent lamp names for unknown channels.
- Conservative `1A 91` BMW hardware part-number decoding from three repeated valid BCD groups.
- The FRM_87 diagnostics screen lists all 21 front/rear lighting functions and displays `LampNrTexte` IDs. These IDs are documented `ORT` arguments for the FRM_87 lamp-control job, but they are not verified indexes in the raw live-status payload. This build does not send them; output tests and permanent toggles remain locked.
- Lighting catalog: 11 front functions and 10 rear functions.
- Offline virtual panel and light-show editor cover all 21 light elements, support multiple lights per step, editable step durations, and saved scenarios with load/delete actions. These are visual simulations only and never send commands to the vehicle.
- Permanent live toggles and light-show execution remain locked until ECU identity and each control command are independently verified on the vehicle.

> Output tests are disabled for every vehicle, including the identified E90 FRM profile. ECU identity alone is not evidence that output commands or restore behavior are safe.

## ECU hardware identification

The read-only identification path preserves each response independently, including request option, response status, addresses, checksum result, raw KWP frame, and raw identifier bytes.

The reference E90 identification sample used by this project includes a positive `1A 91` response whose 18 identifier bytes contain the same six-byte BCD group three times: `00 00 09 12 81 84`. The decoder accepts the BMW part number `9128184` only when all three groups are identical and every BCD nibble is valid. BMW OEM `61359128184` is catalogued as a Footwell Module / FRM for selected E90/E91 applications. The `1A 80` field is treated only as a candidate and cannot confirm the hardware identity by itself.

An E90 INPA report sample lists hardware number `9128184` as profile `FRM_87` dated 19.10.2006; the FRM_87 reference documentation identifies that profile as FRM1. This is a strong profile match for the reference number, but it does not prove the module software version, vehicle coding, or compatibility with any output-control command. Unknown payloads remain raw HEX and are not guessed.

## ECU profile coverage

The profile registry is now vehicle-independent and separates FRM1, FRM2, FRM3, and reference-only SGBD entries. FRM_70 / FRM2 / FRM3 remain separate profiles and are not assumed to share a command protocol. The only hardware identity currently backed by a complete checksum-valid sample is **FRM_87 / FRM1**, part number `9128184`, from the E90 reference capture. Public EDIABASX SGBD documentation now exposes the FRM_87 and FRM_70 lamp-control job schemas; this documents the command layout but does not validate live output behavior or make FRM_70 compatible with FRM_87. FRM2 and FRM3 remain pending profiles, not supported live implementations. Other ECU addresses, coding variants, and lamp-status layouts must be added from exact identification evidence and validated fixtures. The app must not treat a vehicle as supported merely because it belongs to the E-series.

## FRM_87 lamp-channel reference

The catalog includes reference channel IDs from the FRM_87 `LampNrTexte` table for functions whose mapping is documented. Unmapped functions remain explicitly unmapped. These IDs are display/reference data only in this build. They are not sent to the vehicle.

Reference: https://www.bimmerguide.de/e-modelle-lampen-counters-kurzschluss-sperre-reset/
E90 INPA report sample: https://www.e90post.com/beta/attachment.php?attachmentid=2551425#page=1

### Read-only FRM_87 lamp status

The app requests the observed status identifiers `0x02`, `0x14`, and `0x16`. The user's checksum-valid E90 captures show a repeatable structure: `0x02` has one leading byte followed by 32 indexed records containing two raw bytes each (the record at index `0x0D` contains `11 E4`); `0x14` has a five-byte opaque tail; `0x16` has one leading byte followed by 35 indexed records containing one raw byte each. The app now separates and displays these raw record boundaries, but does not assign meanings to the leading byte or record values, map the indices to `LampNrTexte`, or infer lamp state, short-circuit state, or counter values. Complete raw KWP frames and payloads remain available in the diagnostic report.

The latest combined front-and-rear fog-light capture is preserved as an offline raw-byte fixture. In that capture, indexed records `0x17` and `0x18` both contain `D5 83`; earlier front-fog-only captures had both records at `00 00`. This is retained as a candidate correlation only. The fixture verifies exact byte preservation and does not label either record as a rear-fog output.

### Output control

The FRM_87 SGBD reference documents `STEUERN_LAMPEN_DIGITAL`: local identifier `0x01`, ShortTermAdjustment `0x07`, lamp selection from `LampNrTexte`, and `ein/aus` values from `DigitalArgument`. The resulting request layout is `30 01 07 <LAMPNR> <STATE>`. FRM_70 has a separate local identifier `0x03` and a different lamp table. The app's request builder reflects the FRM_87 schema. A separate experimental path can send ON for one second, OFF for each attempted channel, then ReturnControlToECU with retry and StopDiagnosticSession fallback. It is gated by exact FRM_87 identity, KWP Fast Init and active BLE/OBD transport. The path is not field-verified; opaque status bytes are not interpreted and a positive KWP reply does not prove that the physical lamp illuminated. Permanent toggles, FRM_70 output, coding, programming and short-circuit reset remain disabled.

## Safety boundary

A positive KWP response from address `0x72` confirms that an ECU at that address responded. Hardware identity is accepted only from the checksum-valid `1A 91` part-number structure. The FRM_87 command schema is documented from the offline SGBD reference. Only the experimental one-second pulse path is enabled for a positively identified FRM_87; permanent output control retains a hard runtime lock. The app does not decode opaque status payloads, and the live sequence has not been field-tested. No coding, programming, or short-circuit-reset requests are sent.

## Build

The GitHub Actions workflow builds an unsigned ARM64 iOS IPA with a minimum deployment target of iOS 16.0. The unsigned IPA is not directly installable until it is signed for a device. A valid Apple signing certificate and a matching provisioning profile are required; building the IPA on GitHub Actions does not remove this requirement.


## Free iPhone installation from Windows

A paid Apple Developer membership and a Mac are not required for a temporary test install. The repository's **Build unsigned iOS IPA** workflow creates the IPA; Sideloadly can sign it with a free Apple ID on a Windows PC.

1. Open **Actions → Build unsigned iOS IPA** and select the latest successful run on `main`.
2. Download the `BMWLightStudio-unsigned-ipa` artifact and extract the ZIP. Inside it, use `BMWLightStudio-unsigned.ipa`.
3. On Windows, install the web versions of iTunes and iCloud from Apple (not the Microsoft Store versions), then install Sideloadly from [sideloadly.io](https://sideloadly.io/).
4. On iOS 16 or later, enable **Settings → Privacy & Security → Developer Mode** before sideloading.
5. Connect the iPhone by USB, unlock it, and accept **Trust This Computer** if prompted.
6. Open Sideloadly, drag the IPA into the app, enter the Apple ID used for signing, and start the install.
7. If iOS asks you to trust the developer, use **Settings → General → VPN & Device Management**.

**Free Apple ID limits:** the installed app is valid for 7 days and the free developer profile allows up to 3 sideloaded apps at once. Sideloadly's automatic refresh requires its PC daemon to be running and the iPhone to be reachable by USB or configured Wi-Fi sync. If the computer is off or the phone is not detected, refresh the app manually before the 7-day period ends.

Official instructions: [Sideloadly FAQ](https://sideloadly.io/faq) · [AltStore Windows guide](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows).

## Signed installation without a local Mac

The repository includes a separate GitHub Actions workflow, `Build signed iOS IPA`. It builds and signs the app on a hosted macOS runner, so a Mac is not required on the user's side.

Before running it, add these values under GitHub repository **Settings → Secrets and variables → Actions**:

- `APPLE_TEAM_ID`: the 10-character Apple Developer Team ID.
- `IOS_CERTIFICATE_BASE64`: Base64 contents of the signing certificate exported as a `.p12` file.
- `IOS_CERTIFICATE_PASSWORD`: password used when exporting that `.p12`.
- `IOS_PROVISIONING_PROFILE_BASE64`: Base64 contents of the matching `.mobileprovision` profile.
- `IOS_KEYCHAIN_PASSWORD`: a temporary password chosen for the workflow keychain.

Then open **Actions → Build signed iOS IPA → Run workflow** and choose the matching export method:

- `ad-hoc`: requires an Apple Distribution certificate and an Ad Hoc provisioning profile that includes the target iPhone's registered UDID.
- `development`: requires an Apple Development certificate and a Development provisioning profile that includes the target iPhone.

The certificate, profile, Team ID, bundle ID, and export method must match. The workflow checks the profile's Team ID and application identifier before archiving. Signing assets belong in GitHub Actions secrets, never in the repository.

This workflow does not create an Apple signing identity or provisioning profile. Those must first be issued through an Apple Developer account. A successful unsigned build alone cannot be installed on an iPhone.

## Controlled FRM_87 status-capture procedure

Further semantic mapping would require paired physical-state captures from the same FRM_87 module. The current offline work does not depend on collecting new captures or visiting the vehicle: the app can inspect previously saved reports, validate KWP framing, and compare indexed raw records. Existing captures still do not prove which record belongs to which lamp or what a raw value means. Do not infer a lamp state from a non-zero byte.

The following procedure is retained as optional documentation for a future controlled evidence session, not as a required development step:

1. Keep the vehicle, ignition state, adapter, and app version unchanged for the whole capture set. Park safely and do not work near moving engine parts.
2. Open BMW Light Studio, connect the vLinker adapter, confirm the FRM_87 identification result, and run the read-only status check.
3. Save/export a diagnostic report with the exterior lights switched off using the normal vehicle light controls. Label this capture `baseline_all_off`.
4. Switch on exactly one lighting function using the normal cabin control or indicator stalk. Do not use any app output-test control. Wait a few seconds, run the same read-only status check, and export the report with a label that names the one changed function and side.
5. Return that function to its original state, confirm the baseline again, then repeat for the next function. For left/right indicators, capture each side separately. For brake lamps, use a helper and keep the vehicle stationary.
6. Repeat the baseline and selected one-function captures at least twice. A value is a candidate mapping only when the change follows the same physical lamp across repeated paired captures and returns to baseline when switched off.

For each capture, retain the complete report, not only the payload snippet. The report needs the timestamp, exact request identifier, request and response HEX, full KWP frame, payload, ECU addresses, checksum result, and adapter/transport details. Keep the physical-state label outside the raw HEX so the evidence cannot be confused with ECU-provided data.

To inspect a pair without assigning unverified meanings, open **Сравнение отчётов FRM** and paste the two complete captures. The screen accepts either exported app reports or the full diagnostic log containing `ELM TX:` and `KWP RX FRAME:` lines, so raw BLE/ELM logs can be pasted directly. For raw logs it validates the complete KWP frame, checksum, expected ECU addresses, and response identifier before comparing payloads. For the observed `300201` response shape, it displays changed indexed entries (`00`–`1F`) and their opaque two-byte values; these indexes are not mapped to lamp names and the values are not interpreted as ON/OFF. Other response types remain byte-offset comparisons. When a full log contains repeated samples for one request, the comparison uses the latest valid sample for that request.

Do not pull fuses, disconnect lamps, trigger short-circuit protection, clear counters, reset FRM faults, or run actuator tests to create a difference. Those procedures can change module state and are not needed for the initial read-only correlation.

A capture set is considered sufficient for a lamp mapping only after repeated ON/OFF comparisons isolate the same record or records without unexplained changes elsewhere. Until then, the app must continue to show raw values as unknown and keep permanent output controls disabled; only the separately gated experimental one-shot pulse is available for FRM_87.

## E-series lighting-module reference matrix

The app now includes the public BimGlow App 0.50 reference rows for E60/E61, E63/E64, E65/E66, E81/E82/E87/E88, and E90/E91/E92/E93. The catalog separates LM1/LM_AHL, LM2/LM_AHL_2, LM_E65_2, FRM1/FRM_87, and FRM2/FRM3/FRM_70, with the published K-Line or D-CAN bus selection. This is reference compatibility metadata only: it is not a claim that BMW Light Studio has implemented or verified those ECUs. SGBD is left unspecified where the source does not name one. Every profile keeps permanent live output control disabled; only the exact FRM_87 reference profile has the experimental one-shot pulse path.

Source: https://bimglow.de/ (public vehicle compatibility table, App 0.50).


## FRM lamp reference tables

The diagnostic screen contains separate LampNrTexte reference tables for FRM_87 (0x00-0x1F) and FRM_70 (0x00-0x25), including original Tool32 symbols and Russian labels. For FRM_87, LampNrTexte values are documented `ORT` arguments to `STEUERN_LAMPEN_DIGITAL` as well as references used by related diagnostic jobs. They are not indexes in the opaque live-status payload. The current build displays these IDs for reference only and sends no actuator or reset commands.

Source: https://www.bimmerguide.de/e-modelle-lampen-counters-kurzschluss-sperre-reset/


## Tool32 job references

The diagnostic screen lists public Tool32/EDIABAS job references by ECU family. For FRM_70 and LM60, public examples show a digital-lamp control job named steuern_lampen_digital; FRM_87 has separately documented counter and short-circuit-reset jobs. Job names and Tool32 arguments are not raw KWP frames. No job in this reference list is executable from the app, and the FRM_70 example is not generalized to FRM_87.



## Native EDIABASX engine and PRG inspector

The app now pins the C11 BEST/2 / EDIABASX embedded engine as a submodule and compiles it into the iOS target. The new PRG Inspector imports user-supplied .PRG/.GRP files and displays ECU metadata, job names, argument/result counts, table counts, and available argument/result descriptions offline. No BMW DATEN or SGBD files are bundled. The inspector can dry-run a selected job offline, record setup parameters, and stop before its first SEND/RAW operation to display the request bytes without contacting an adapter.

The asynchronous PROBE ABI is integrated through a C bridge, ready for a CoreBluetooth transport adapter. Job execution is not exposed yet: the vLinker BM+ ELM command channel still needs a profile-aware transport implementation and regression traces. No lamp actuator command is enabled.

Upstream attribution required by NOTICE.md: **Based on PROBE by Michał Jaskólski (https://emdzej.pl)**. The upstream engine is AGPL-3.0-only; preserve its LICENSE and NOTICE requirements when distributing this app. See [EDIABAS engine integration](docs/EDIABAS_ENGINE_RESEARCH.md).
