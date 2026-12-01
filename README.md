# BMW Light Studio

iOS companion app for experimenting with read-only BMW E-series diagnostics through a vLinker BM+ BLE adapter.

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
- Read-only service: `1A 80`

These values are a hypothesis to test on the vehicle, not a guarantee for every E90 build. The app validates the KWP frame length, checksum, and response addressing. A reply from the candidate address is not by itself proof that the ECU is the FRM. The identity state is only raised when the returned identification data explicitly contains an FRM identifier.

## Safety boundary

- No coding, adaptation, EEPROM writes, actuator commands, or lighting-control commands are implemented in this diagnostic path.
- Light controls remain locked even after FRM identification until output commands have been separately implemented and verified.
- A successful BLE connection or ELM setup is not proof of communication with the FRM.

## Build

GitHub Actions builds an unsigned iOS IPA on macOS. An unsigned IPA is a build artifact and is not directly installable on a normal iPhone without signing.

## Captured vehicle evidence

A live read-only session was captured on a 2006 BMW E90 using a vLinker BM+ adapter:

- BLE UART service: `18F0`; RX `2AF0`; TX `2AF1`.
- ELM protocol selection: `ATSP5`; adapter reported `ISO 14230-4 (KWP FAST)`.
- Candidate ECU address `0x72` returned a valid positive response to `1A 80`, addressed to tester `0xF1`; KWP checksum validated.
- Additional positive responses were returned for options `1A 87` (18 data bytes), `1A 89` (9 data bytes; ASCII `000033547`), and `1A 91` (18 data bytes). Their BMW-specific field meanings are not asserted; the app retains the raw bytes and printable ASCII only.
- All four response options are retained as raw HEX and printable ASCII. The app does not infer a BMW part number or FRM generation from undocumented byte fields.
- The completed diagnostic report is saved locally on the iPhone when the probe finishes and again when the BLE session disconnects. The last report remains available after disconnect/relaunch for copying or sharing.

This proves that the candidate KWP address responds to these read-only identification requests. It does **not** by itself prove that the responding ECU is the FRM. Lighting output, coding, adaptation, and memory-write commands remain disabled.


## Automatic diagnostic report delivery

Every newly persisted diagnostic checkpoint is added to a persistent FIFO outbox and submitted with HTTPS POST. Reports are kept until the receiving server returns HTTP 2xx. Each report has a stable UUID in the `Idempotency-Key` header; retries continue with capped exponential backoff, and the outbox resumes after relaunch. Repeated identical snapshots are deduplicated. A later report never overwrites an earlier unacknowledged report.

Configure the receiving endpoint in the app's **ОТПРАВКА ДИАГНОСТИЧЕСКИХ ЛОГОВ** panel. The endpoint must be an HTTPS URL controlled by the app owner. The request body is JSON:

```json
{
  "reportID": "stable UUID",
  "generatedAt": "ISO-8601 timestamp",
  "application": "BMW Light Studio",
  "report": "complete diagnostic report text"
}
```

The server should treat `Idempotency-Key` as an idempotency key and return a 2xx response only after the report has been durably accepted. Until an endpoint is configured, reports remain in the on-device outbox and cannot leave the phone. No external recipient is assumed or hard-coded. The receiving service must store the complete request before returning HTTP 2xx; a 2xx response is treated as delivery confirmation.

## Deploying the authenticated log receiver

A ready-to-deploy Cloudflare Worker receiver is included in `server/cloudflare-worker/`. It validates the report and idempotency key, requires a bearer token, stores the full report in Cloudflare KV, and only then returns HTTP 201 (or HTTP 200 for a duplicate).

Follow `server/cloudflare-worker/README.md` to create the KV namespace, set the `LOG_TOKEN` Worker secret, and deploy. The iPhone app stores the token in iOS Keychain and sends it in the `Authorization: Bearer` header. The app requires a token of at least 32 characters.

**A receiver is not live merely because its source is in this repository.** The Cloudflare Worker must be deployed in an account and its generated HTTPS URL entered in the app. Until that is done, reports remain safely queued on the device and cannot be delivered to a recipient.