# Vehicle-independent FRM profile architecture

Status: profile registry added; only one profile has verified live read-only evidence. No actuator command is enabled.

## Goal

BMW Light Studio is developed as a vehicle-independent BMW E-series application. The connected car is a validation target, not the source of the app's architecture. Each ECU software/hardware variant must have its own profile and evidence set.

## Registry entries

| Registry ID | Display name | Identification | Live read-only | Output control |
|---|---|---|---|---|
| `frm1-frm87-9128184` | FRM1 / FRM_87 | Exact manufacturer part number 9128184 | Verified for captured reference profile | Not verified |
| `frm70-reference` | FRM_70 reference | SGBD reference only; no part-number mapping | Not enabled | Not verified |
| `frm2-pending` | FRM2 | No verified identifier set yet | Not enabled | Not verified |
| `frm3-pending` | FRM3 | No verified identifier set yet | Not enabled | Not verified |

The registry resolver accepts an exact manufacturer part number or exact SGBD identifier. It never infers an FRM generation from chassis, model year, ECU address, or a partial part-number match.

## E-series vehicle matrix

The following chassis/module/bus combinations are transcribed as reference metadata from the public BimGlow compatibility page (App 0.50). They are not yet independently validated by BMW Light Studio and do not enable output control.

| Chassis | Lighting module | SGBD in source | Bus |
|---|---|---|---|
| E60 / E61 · VFL | LM1 / LM_AHL | Not specified | BMW K-Line |
| E60 / E61 · LCI | LM2 | Not specified | D-CAN |
| E63 / E64 · VFL | LM1 / LM_AHL | Not specified | BMW K-Line |
| E63 / E64 · LCI | LM2 / LM_AHL_2 | Not specified | D-CAN |
| E65 / E66 | LM_E65_2 | Not specified | BMW K-Line |
| E81 / E82 / E87 / E88 | FRM1 / FRM_87 | FRM_87 | BMW K-Line |
| E81 / E82 / E87 / E88 | FRM2 / FRM3 / FRM_70 | FRM_70 | D-CAN |
| E90 / E91 / E92 / E93 | FRM1 / FRM_87 | FRM_87 | BMW K-Line |
| E90 / E91 / E92 / E93 | FRM2 / FRM3 / FRM_70 | FRM_70 | D-CAN |

Source: [BimGlow public compatibility table](https://bimglow.de/), App 0.50. The source says the installed lighting module determines compatibility and that not every vehicle/adapter combination has been tested. BMW Light Studio stores these as reference-only rows. For LM1, LM_AHL, LM2, LM_AHL_2, and LM_E65_2, the source does not publish an SGBD identifier; the app deliberately leaves that field blank instead of inventing one. All rows keep output control disabled until the ECU identity, bus transport, status layout, and complete activation/deactivation/restore sequence are independently verified.

## Evidence required for each profile

1. Exact ECU identity: manufacturer part number, hardware/software identifiers, SGBD/PRG name, diagnostic address, and protocol.
2. Read-only communication fixtures: positive and negative responses, KWP/CAN frame length, checksum, source/target addresses, and raw payload.
3. Status schema: record boundaries and field semantics established from documentation or repeated controlled captures.
4. Actuator control: exact activation and deactivation requests, positive/negative response handling, timeout behavior, pulse limits, and documented return-control/session-close procedure.
5. Regression fixtures from more than one ECU of the same software family, where available.

## Important protocol boundary

A Tool32 job name is not a wire-level KWP request. The public FRM_70 example for `STEUERN_LAMPEN_DIGITAL` is useful research evidence, but it does not provide the request bytes or prove that FRM_87, FRM2, or FRM3 use the same job and arguments.

A positive response to a read-only status service does not prove that the status payload is an ON/OFF bitfield. A lamp reference ID such as `LampNrTexte` is not automatically an actuator channel number.

## Implementation rules

- Keep protocol, identity, status decoding, and actuator control isolated by profile.
- Never fall back from an unknown profile to a guessed FRM1 command.
- Unknown identifiers remain unknown and raw bytes are preserved.
- Every output-control capability defaults to false.
- Enabling a profile's output control requires its own independently reviewed evidence and regression fixtures.
- A successful ECU response is not enough: after a test the app must prove that control was returned to the ECU and normal operation resumed.

## Current development direction

Build the common layers first: BLE adapter transport, KWP/diagnostic framing, ECU discovery, exact identity matching, profile selection, raw evidence capture, and per-profile regression fixtures. Populate FRM2/FRM3 and other variants from public diagnostic data, SGBD/PRG definitions, and bench/vehicle traces. Only then add their read-only and actuator capabilities.

The user vehicle is no longer a development dependency. No live actuator command is sent by the current application.


## LampNrTexte reference data and reset-job boundary

The public BimmerGuide reference publishes separate tables for FRM_87 and FRM_70. BMW Light Studio includes both tables in the diagnostic screen, with the original German symbol and a Russian description.

- FRM_87 / FRM1: IDs 0x00 through 0x1F.
- FRM_70 / FRM2/FRM3: IDs 0x00 through 0x25.
- The source associates these IDs with STATUS_LAMPEN_KURZSCHLUSS_COUNTER and the reset jobs _RESET_KURZSCHLUSS_SPERRE (FRM_87) / STEUERN_RESET_KURZSCHLUSSABSCHALTUNG (FRM_70).
- The same source mentions LM60.prg and LM_e65.prg as separate light-module program files for E60 and E65 families.

These IDs are Tool32 lamp/counter/reset references, not proof of direct output activation command IDs. The app does not execute those reset jobs or any output-control commands. The FRM_87 and FRM_70 tables also differ at some positions and contain equipment/market-dependent meanings, so the profile selector must remain explicit.

Source: https://www.bimmerguide.de/e-modelle-lampen-counters-kurzschluss-sperre-reset/ (LampNrTexte tables and Tool32 job names).


## Tool32 job references

The app's diagnostic screen also lists known job names separately from the LampNrTexte table:

- FRM_87: STATUS_LAMPEN_KURZSCHLUSS_COUNTER and _RESET_KURZSCHLUSS_SPERRE.
- FRM_70: STATUS_LAMPEN_KURZSCHLUSS_COUNTER, STEUERN_RESET_KURZSCHLUSSABSCHALTUNG, and steuern_lampen_digital.
- LM60: steuern_lampen_digital, status_dimmerwt, steuern_dimmwert, steuern_lampen_pwm, steuern_lamp_dimmwert, and steuern_lamp_dimmwert_lear.

A public E70/FRM_70 report shows steuern_lampen_digital being run with an output symbol and an ein/aus argument. A public LM60 Tool32 screenshot lists the corresponding digital-lamp and dimmer jobs. These are job-level references, not raw KWP request bytes. The app does not execute them. The FRM_70 example is not evidence that the same job exists in FRM_87 or that all FRM_70 software variants accept identical arguments.

Sources:
- https://www.motor-talk.de/forum/alc-codierung-funktioniert-nicht-codierexperte-gesucht-t7214979.html (FRM_70/E70 digital-lamp job report)
- https://www.bimmerguide.de/e-modelle-lampen-counters-kurzschluss-sperre-reset/
- https://blog.cnobi.jp/v1/blog/user/1558c1c7c0a5320811afc0ad841b7972/1384735892
