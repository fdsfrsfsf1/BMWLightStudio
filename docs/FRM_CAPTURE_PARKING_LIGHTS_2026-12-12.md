# FRM_87 capture: parking lights on

Date: 2026-12-12
Vehicle: BMW E90, 2006
Profile: KWP Fast Init / ISO 14230-4
Adapter: vLinker BM+
ECU: target 0x72, tester 0xF1
Mode: read-only

## ECU identification

All listed responses passed KWP checksum validation and came from source 0x72 for tester 0xF1.

| Request | Result |
|---|---|
| 1A 80 | Candidate BMW part number 9128184 |
| 1A 87 | Hardware number 6945342 (00 00 06 94 53 42 repeated) |
| 1A 89 | Supplier serial number 000033547 |
| 1A 91 | Manufacturer hardware number 9128184 repeated; app log confirms BMW OEM 61359128184 |

The repeated 1A 91 value is the strongest part-number confirmation in this capture.

## STATUS_LAMPEN_DIGITAL (30 02 01)

Positive response KWP frame:

`80 F1 72 63 70 02 01 00 00 00 01 00 00 02 00 00 03 00 00 04 D2 4E 05 D2 20 06 00 00 07 00 00 08 00 00 09 00 00 0A 00 00 0B 00 00 0C 00 00 0D 11 E4 0E 00 00 0F 00 00 10 00 00 11 9A D9 12 9A D9 13 80 5E 14 80 5E 15 D1 1E 16 00 00 17 00 00 18 00 00 19 00 00 1A 00 00 1B 00 00 1C 00 00 1D F4 24 1E 00 00 1F 00 00 59`

Raw payload:

`70 02 01 00 00 00 01 00 00 02 00 00 03 00 00 04 D2 4E 05 D2 20 06 00 00 07 00 00 08 00 00 09 00 00 0A 00 00 0B 00 00 0C 00 00 0D 11 E4 0E 00 00 0F 00 00 10 00 00 11 9A D9 12 9A D9 13 80 5E 14 80 5E 15 D1 1E 16 00 00 17 00 00 18 00 00 19 00 00 1A 00 00 1B 00 00 1C 00 00 1D F4 24 1E 00 00 1F 00 00`

Non-zero two-byte channel values with parking lights on:

| Channel ID | Raw value |
|---|---|
| 04 | D2 4E |
| 05 | D2 20 |
| 0D | 11 E4 |
| 11 | 9A D9 |
| 12 | 9A D9 |
| 13 | 80 5E |
| 14 | 80 5E |
| 15 | D1 1E |
| 1D | F4 24 |

All other channel values shown are `00 00`.

This is a single-state observation with parking lights on. It does not establish channel-to-lamp names, left/right assignments, or whether values are booleans, counters, measurements, or encoded status words. Keep them opaque until compared with an otherwise identical lights-off baseline and one-at-a-time lamp changes.

## STATUS_LAMPEN_KURZSCHLUSS (30 14 01)

Positive response frame: `88 F1 72 70 14 01 00 00 00 00 00 70`

Raw payload: `70 14 01 00 00 00 00 00`

No interpretation beyond the positive response and returned bytes is asserted.

## STATUS_LAMPEN_KURZSCHLUSS_COUNTER (30 16 01)

Positive response frame:

`80 F1 72 49 70 16 01 00 00 01 00 02 00 03 00 04 00 05 00 06 00 07 00 08 00 09 00 0A 00 0B 00 0C 00 0D 00 0E 00 0F 00 10 00 11 00 12 00 13 00 14 00 15 00 16 00 17 00 18 00 19 00 1A 00 1B 00 1C 00 1D 00 1E 00 1F 00 20 00 21 00 22 00 06`

Reported counter entries for IDs 01 through 22 are all `00` in this snapshot. This is a raw observation, not a diagnosis of the vehicle's complete fault state.

## Development notes

- Store this as a reference capture, not as a decoded lamp map.
- Compare raw two-byte values by channel ID.
- Attribution requires a lights-off baseline followed by separate captures for each individual lighting function, changing only one switch at a time.
- Do not use observed status values as output-control IDs.
- No actuator/output-control command was sent in this capture.
