# FRM output-control protocol research

Status: **FRM_87 manual ON/OFF output commands are exposed behind exact ECU identity and active KWP transport gates. The diagnostic output-control session remains active until ReturnControlToECU is acknowledged. FRM_70, reset jobs, coding/programming, and status-based automatic control remain disabled. Physical lamp operation is not field-verified.**

## Offline evidence

The project now uses the public EDIABASX SGBD reference repository:

- [FRM_87.prg reference](https://github.com/emdzej/ediabasx-docs-sgbd/blob/main/docs/sgbd/FRM_87.md), SGBD revision 3.09.
- [FRM_70.prg reference](https://github.com/emdzej/ediabasx-docs-sgbd/blob/main/docs/sgbd/FRM_70.md), SGBD revision 4.000.

These pages expose ECU metadata, job names, argument/result schemas, and tables extracted from the corresponding SGBD definitions. They are not the original PRG bytecode and do not provide a captured response trace for this exact vehicle/software revision. They are nevertheless substantially stronger than a forum post that merely names a Tool32 job.

## FRM_87 / FRM1

The SGBD reference documents:

- `STEUERN_LAMPEN_DIGITAL`: KWP service `0x30`, local identifier `0x01`, control parameter `0x07` (ShortTermAdjustment).
- Argument `ORT`: selected from `LampNrTexte`.
- Argument `AUSGANG_EIN`: selected from `DigitalArgument`; `ein = 1`, `aus = 0`.
- `LampNrTexte`: output identifiers `0x00...0x1F`; `0xFF` is the unknown entry.

The FRM_87 LampNrTexte table assigns the following output names. This is a generic FRM_87 table; equipment, market and chassis differences still matter (for example, IDs 0x00/0x01 have an E92/E93 cornering-light alternate meaning).

| ID | SGBD output | Meaning |
|---|---|---|
| 00 / 01 | AUSGANG_FL_LINKS / RECHTS | High beam left / right |
| 02 / 03 | AUSGANG_AL_LINKS / RECHTS | Low beam left / right |
| 04 / 05 | AUSGANG_BEGRL_LINKS / RECHTS | Position/parking light left / right |
| 06 / 07 | AUSGANG_NSW_LINKS / RECHTS | Front fog light left / right |
| 08 / 09 | AUSGANG_FRA_LINKS_VORN / RECHTS_VORN | Front turn signal left / right |
| 0A / 0B | AUSGANG_FRA_LINKS_HINTEN / RECHTS_HINTEN | Rear turn signal left / right |
| 0C | UNBELEGT_1 | Unassigned |
| 0D | AUSGANG_BEL_WBL_TASTE | WBL button illumination |
| 0E / 0F | AUSGANG_BREMSLICHT_LINKS / RECHTS | Brake light left / right |
| 10 | AUSGANG_BREMSLICHT_MITTE | Center brake light |
| 11–14 | AUSGANG_SL_BL_* | Tail/brake light circuits |
| 15 | AUSGANG_KZL | License-plate light |
| 16 | AUSGANG_INNENBELEUCHTUNG | Interior lighting |
| 17 / 18 | AUSGANG_NSL_LINKS / RECHTS | Rear fog light left / right |
| 19 / 1A | AUSGANG_RFL_LINKS / RECHTS | Reverse light left / right |
| 1B / 1C | AUSGANG_BFD_LINKS / RECHTS | Brake Force Display left / right |
| 1D | AUSGANG_KL_58G | Terminal 58g |
| 1E | AUSGANG_FLC_LED | Driving-light control LED |
| 1F | AUSGANG_VORFELD_BEL | Approach-area illumination |

The app catalog retains 23 mapped FRM_87 output references, including five auxiliary outputs: WBL button illumination (0x0D), interior lighting (0x16), terminal 58g (0x1D), FLC LED (0x1E), and approach-area illumination (0x1F). DRL, angel eyes and cornering-light labels remain without guessed FRM_87 IDs for this E90 profile. A separate individual-channel screen exposes all 31 documented output IDs from 0x00 through 0x1F except 0x0C (`UNBELEGT_1`), with a reference entry per channel. The entries are diagnostic references only; no actuator command is sent while pre-test output state remains undecoded.

The corresponding KWP request data layout is therefore:

```
30 01 07 <LAMPNR> <STATE>
```

where `STATE` is `01` for `ein` and `00` for `aus`. The app's request builder matches this documented job schema. This is a protocol-derived request layout, not a claim that the full live control sequence has been field-tested.

The same FRM_87 SGBD revision also documents a dedicated low-beam job, `STEUERN_AL_EINSCHALTEN`: local identifier `0x22`, ShortTermAdjustment `0x07`, argument `AL_EIN_AUS` from `DigitalArgument`. Its derived request layout is:

```
30 22 07 <STATE>
```

The app now has an offline byte fixture for this dedicated command, but it is not yet wired to live control. It must not be treated as a verified persistent toggle.

The SGBD also lists named `STAT_AUSGANG_*_EIN` results for `STATUS_LAMPEN_DIGITAL`, named dimming results for `STATUS_DIMMWERT`, and per-output `*_SHORT_CIRCUIT` results for `STATUS_LAMPEN_KURZSCHLUSS`. This is stronger semantic documentation than the raw capture alone. However, the current capture parser still sees indexed two-byte values, and the exact byte/bit extraction rules have not yet been validated against the SGBD result definitions or an offline PRG execution. Do not infer ON/OFF from a nonzero 16-bit value.

The iOS app now includes a read-only **FRM_87 status inspector** with a manual refresh action. It sends only the three documented ReportCurrentState probes (`30 02 01`, `30 14 01`, `30 16 01`) after exact FRM_87 identity and active KWP transport gates pass. The screen presents the digital-status response as 32 indexed records with two raw bytes each, the explicit short-circuit response as opaque bytes, and the counter response as 35 indexed one-byte records. It deliberately does not equate record indexes with `LampNrTexte`, does not translate raw values into ON/OFF or fault states, and does not unlock output controls.

The public SGBD result schema names the semantic fields (`STAT_AUSGANG_*_EIN` and `STAT_*_SHORT_CIRCUIT`), but the Markdown reference does not publish the byte/bit extraction expressions that map the captured wire payload to those named fields. The original `FRM_87.prg` binary is not present in the public reference repository; it contains only extracted documentation. Therefore the exact decoder still cannot be implemented honestly from the available files.

The same reference documents these read-only jobs:

| Tool32 job | KWP request data | Meaning |
|---|---|---|
| `STATUS_LAMPEN_DIGITAL` | `30 02 01` | Digital lamp output status |
| `STATUS_LAMPEN_KURZSCHLUSS` | `30 14 01` | Explicit short-circuit status |
| `STATUS_LAMPEN_KURZSCHLUSS_COUNTER` | `30 16 01` | Short-circuit counters |

The PRG reference lists named result fields for each job. The app now performs a deliberately limited structural decode of the captured `0x16` reply: it validates the `70 16 01` prefix and all 35 ordered record IDs `0x00...0x22` inclusive, then compares each following one-byte value by record ID. The expected 73-byte payload is the three-byte positive-response header plus 35 `[recordID, rawCounter]` pairs. It does **not** map those record IDs to `LampNrTexte`, assign lamp names, or infer what a counter value means. The `0x02` two-byte values and `0x14` status fields remain opaque.

The reference also documents `_RESET_KURZSCHLUSS_SPERRE` as a separate FRM_87 job using local identifier `0x18` with ShortTermAdjustment `0x07`. This is a short-circuit lockout reset, **not** a lamp activation command. The app must not run it as part of a lamp test or use it to bypass a detected electrical fault.

## FRM_70 / FRM2 and FRM3

The FRM_70 reference documents a separate `STEUERN_LAMPEN_DIGITAL` job with local identifier `0x03`, not `0x01`:

```
30 03 07 <LAMPNR> <STATE>
```

Its `LampNrTexte` table differs from FRM_87, including equipment-specific meanings for several IDs. FRM_70 therefore must not inherit FRM_87 channel mappings or profile capabilities. The separate short-circuit reset job is `STEUERN_RESET_KURZSCHLUSSABSCHALTUNG`.

## Manual output control and limitations

The app now exposes explicit ON and OFF actions for mapped FRM_87 outputs. Unlike the old one-second pulse, manual commands do not automatically send OFF after ON. This avoids silently turning off a lamp the user did not ask to switch off. The KWP control session remains active after an output command. The UI provides a separate ReturnControlToECU action (`30 01 00`); disconnect is deferred until that release receives a positive response. If the adapter link drops while control is active, the app records a safety lockout. A timeout is treated as an uncertain result because the ECU may have accepted the request even if its response was lost. Manual control is gated by exact known FRM_87 part-number identity, initialized KWP Fast Init, active adapter connection, and documented channel range. The UI requires confirmation for each ON/OFF action and warns that the vehicle must remain stationary. This implementation is protocol-derived, not field-verified. A positive KWP response confirms ECU acceptance of the diagnostic request, not that the physical bulb lit. The current controls operate only the documented FRM_87 `LampNrTexte` channels; they do not claim support for angel eyes, DRL, or other outputs without a documented channel mapping. The raw status decoder still does not expose trustworthy ON/OFF values. The user must explicitly release control back to the ECU after manual operation. FRM_70, reset/coding/programming operations, and status-based automatic control remain disabled. The references do **not** establish all runtime conditions needed for safe execution on a particular FRM:

1. Exact positive and negative response handling for the target software variant.
2. Reliable decoding of the original output state and short-circuit state from the captured status payloads.
3. Confirmation that the OFF request and ReturnControlToECU restore normal FRM ownership in the target variant.
4. Recovery behavior for timeout, adapter disconnect, or a negative response on every supported adapter/ECU variant.

All live FRM output execution is disabled, including the experimental one-shot path. The app keeps `frm87OutputControlVerified = false` and `frm87ExperimentalOutputControlEnabled = false`. The identity gate alone is not sufficient: the status decoder must first establish the original state, and the full activation/deactivation/return-control sequence must be verified. FRM_70 and all reset/coding/programming operations remain blocked.

## Implementation boundary

- Keep FRM_87 and FRM_70 command profiles separate.
- Keep all short-circuit reset jobs separate from lamp activation.
- Do not infer lamp state from opaque two-byte records.
- Do not mark a command verified merely because the request bytes can be reconstructed.
- Preserve the hard runtime lock on all actuator commands until the original output state and complete restore sequence are verified.
