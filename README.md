# BMW Light Studio

iOS companion app for read-only BMW E-series diagnostics through a vLinker BM+ BLE adapter.

## Current transport path

- BLE service: `18F0`
- RX / notifications: `2AF0`
- TX / write: `2AF1`
- ELM327 setup profile: KWP Fast Init (`ATSP5`)
- Header handling: `ATH1`
- ELM timeout: `ATST40`

The app waits for the ELM prompt (`>`) before treating a response as complete and preserves fragmented BLE notifications in a bounded receive buffer.

## FRM probe

The diagnostic screen currently tests a candidate KWP profile:

- Candidate target: `0x72`
- Tester address: `0xF1`
- Read-only identification requests: `1A 80`, `1A 87`, `1A 89`, and `1A 91`

The candidate address and protocol are based on a captured session from one 2006 BMW E90. They are not guaranteed for every E-series vehicle or FRM version. The app validates KWP frame length, checksum, response addressing, and the expected service/option. Known payload layouts are decoded conservatively. Unknown positive payloads are retained as raw HEX and may be included in a completed diagnostic report, but they are never presented as recognized identifiers.

## Safety boundary

- No coding, adaptation, EEPROM writes, actuator commands, or lighting-control commands are implemented in the diagnostic path.
- Light-control screens are simulations; their switches do not operate the vehicle.
- Real output-control functions remain locked until the exact commands and their safe operating conditions have been independently verified.
- A successful BLE connection, ELM setup, or response from candidate address `0x72` alone is not proof of FRM identity.

## Diagnostic report handling

The completed report is saved locally on the iPhone. The app restores the last saved report after relaunch and provides a manual iOS Share Sheet export to Files, email, or another app selected by the user.

**There is no automatic HTTPS upload, remote outbox, or preconfigured recipient.** A report leaves the phone only when the user explicitly chooses a destination in the Share Sheet. The app does not claim that a recipient received the report; iOS only reports whether the selected share activity completed.

A new completed diagnostic report invalidates the previous export state. The app requires the latest report to be exported before starting another diagnostic connection, preventing an unexported report from being silently replaced.

## Build and installation

GitHub Actions builds an unsigned iOS IPA on macOS. An unsigned IPA is a build artifact and is not directly installable on a normal iPhone without signing. A signing and sideloading step is still required.

## Captured vehicle evidence

A live read-only session was captured on a 2006 BMW E90 using a vLinker BM+ adapter:

- BLE UART service: `18F0`; RX `2AF0`; TX `2AF1`.
- ELM protocol selection: `ATSP5`; adapter reported `ISO 14230-4 (KWP FAST)`.
- Candidate ECU address `0x72` returned a positive response to `1A 80`, addressed to tester `0xF1`; KWP checksum validated.
- Additional positive responses were captured for `1A 87`, `1A 89` (printable ASCII `000033547`), and `1A 91`.
- The `1A 91` payload contains the same six-byte BCD group three times: `00 00 09 12 81 84`. The app decodes this repeated field as BMW part number `9128184`; the leading field in `1A 80` independently matches it.
- BMW parts catalogues list OEM `61359128184` (`61 35 9 128 184`) as the footwell module / FRM and include E90 applications. References: [BMW Store parts catalogue](https://www.bmwstore.pl/pl/katalog/produkt/9128184-modul-przestrz-przypodlogowej) and [Genuine BMW FRM listing](https://ia-euro.com/products/genuine-bmw-footwell-module-frm-61359128184).
- This supports identification of the responding hardware part number as an FRM module. It does not establish the exact FRM generation, software version, coding, or support for any particular diagnostic/output function.

The captured exchange is useful regression-test evidence for this specific car and adapter. It must not be treated as a universal E-series diagnostic profile.
