# BMW Light Studio

iOS companion app for BMW E-series lighting diagnostics, currently configured around the user's BMW E90 (2006) and vLinker BM+ / BM-IOS BLE adapter.

## Current implementation

- BLE discovery and connection to the observed vLinker GATT profile:
  - Service `18F0`
  - Receive / notify characteristic `2AF0`
  - Transmit characteristic `2AF1`
- ELM327 setup for BMW K-Line / KWP Fast Init (`ATSP5`, `ATST40`).
- Read-only identification probes to ECU address `0x72`: `1A80`, `1A87`, `1A89`, and `1A91`.
- FRM_87 `ReportCurrentState` reads for digital lamp states, short-circuit flags, and counters.
- User-confirmed two-second output tests on mapped FRM_87 channels, with explicit OFF, `ReturnControlToECU`, and session-end fallback.
- KWP frame validation, address checks, checksum checks, and structured per-probe reporting.
- Conservative `1A 91` BMW hardware part-number decoding from three repeated valid BCD groups.
- Live Control displays all 20 front/rear functions; only mapped FRM_87 channels with clear short-circuit status get a guarded test button. Permanent toggles remain locked.
- Lighting catalog: 11 front functions and 9 rear functions.
- Permanent live toggles and light-show execution remain locked until ECU identity and each control command are independently verified on the vehicle.

> Active output tests are currently limited to the confirmed FRM_87 profile / hardware number `9128184`. Other BMW E-series FRM variants remain read-only until their own SGBD mappings and return-control behavior are verified.

## ECU hardware identification

The read-only identification path preserves each response independently, including request option, response status, addresses, checksum result, raw KWP frame, and raw identifier bytes.

The reference E90 identification sample used by this project includes a positive `1A 91` response whose 18 identifier bytes contain the same six-byte BCD group three times: `00 00 09 12 81 84`. The decoder accepts the BMW part number `9128184` only when all three groups are identical and every BCD nibble is valid. BMW OEM `61359128184` is catalogued as a Footwell Module / FRM for selected E90/E91 applications. The `1A 80` field is treated only as a candidate and cannot confirm the hardware identity by itself.

An E90 INPA report sample lists hardware number `9128184` as profile `FRM_87` dated 19.10.2006; the FRM_87 reference documentation identifies that profile as FRM1. This is a strong profile match for the reference number, but it does not prove the module software version, vehicle coding, or compatibility with any output-control command. Unknown payloads remain raw HEX and are not guessed.

## FRM_87 lamp-channel reference

The catalog includes channel IDs from the FRM_87 `LampNrTexte` table for the functions whose mapping is documented. Unmapped functions remain explicitly unmapped. A channel ID is only a selector argument; it is not a complete command by itself. The app uses mapped IDs only inside the documented, short-term test request described below.

Reference: https://www.bimmerguide.de/e-modelle-lampen-counters-kurzschluss-sperre-reset/
E90 INPA report sample: https://www.e90post.com/beta/attachment.php?attachmentid=2551425#page=1

### Read-only FRM_87 lamp status

After the hardware number confirms the FRM_87 profile, the app requests the SGBD `ReportCurrentState` records for:
- `0x02`: digital lamp output states
- `0x14`: short-circuit flags
- `0x16`: short-circuit counters

The parser accepts a status record only when the response is addressed correctly, checksum-valid, echoes the expected local identifier, and contains 31 or 32 channel values. The reserved `0x0C` channel may be omitted by the SGBD layout; the parser maps both forms without shifting the channel IDs. If the response differs, the raw payload is retained and no channel state is inferred.

### Guarded FRM_87 lamp test

The FRM_87 SGBD documents `STEUERN_LAMPEN_DIGITAL`: KWP service `0x30`, local identifier `0x01`, `ShortTermAdjustment` control type `0x07`, then the `LampNrTexte` channel and `DigitalArgument` state (`1=ein`, `0=aus`). The app exposes this only as a user-confirmed two-second pulse:

1. Require the exact FRM hardware number `9128184` and parsed 32-channel status records.
2. Re-read the selected channels' short-circuit flags and current digital states; refuse the test if any flag is non-zero or a value is unknown.
3. Send the documented short-term ON request for each mapped channel. Keep the app in the foreground and the adapter connected until OFF and return-control are complete.
4. Send explicit OFF requests, then `30 01 00` (`ReturnControlToECU`).
5. If return-control is not acknowledged, retry it and then try `0x20` (`StopDiagnosticSession`). If either return-control attempt fails, the app tries `0x20` (`StopDiagnosticSession`) as a fallback and immediately persists a safety lockout, even if the fallback is accepted. A failed release also persists the lockout. It can only be cleared after the user disconnects the adapter, switches the ignition off, and explicitly acknowledges the power cycle.
6. Re-read the digital states and compare them with the pre-test state.

Permanent toggles and long-term adjustment remain locked. The app does not reset short-circuit protection, code/program the FRM, or run tests on unmapped channels. A positive ECU response is not proof that the physical lamp illuminated; the user must observe the result on the stationary vehicle.

References:
- FRM_87 SGBD job definitions: https://github.com/emdzej/ediabasx-docs-sgbd/blob/b644de8fbfbb4b207f57794e3c7894dc1dc58627/docs/sgbd/FRM_87.md
- DigitalArgument table: https://github.com/emdzej/ediabasx-docs-sgbd/blob/b644de8fbfbb4b207f57794e3c7894dc1dc58627/docs/sgbd/ISMASK.md
- KWP2000 service definition: https://standards.iteh.ai/catalog/standards/iso/20c9a21d-a095-41d7-81fa-423494aa28e7/iso-14230-3-1999
- BMW ISTA User Guide, FRM component-actuation tab: https://www.motodok.com/Documentation/Files/BMW/ICOM/ISTA_User_Guide_US.pdf#page=47

## Safety boundary

A positive KWP response from address `0x72` confirms that an ECU at that address responded. Hardware identity is accepted only from the checksum-valid `1A 91` part-number structure. Output testing is limited to the documented FRM_87 short-term pulse with explicit user confirmation and a mandatory return-control sequence. Coding, programming, short-circuit reset, and long-term output control remain disabled.

## Build

The GitHub Actions workflow builds an unsigned ARM64 iOS IPA with a minimum deployment target of iOS 16.0. The unsigned IPA is not directly installable until it is signed for a device.
