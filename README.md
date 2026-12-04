# BMW Light Studio

iOS companion app for BMW E-series lighting diagnostics, currently configured around the user's BMW E90 (2006) and vLinker BM+ / BM-IOS BLE adapter.

## Current implementation

- BLE discovery and connection to the observed vLinker GATT profile:
  - Service `18F0`
  - Receive / notify characteristic `2AF0`
  - Transmit characteristic `2AF1`
- ELM327 setup for BMW K-Line / KWP Fast Init (`ATSP5`, `ATST40`).
- Read-only diagnostic probes to ECU address `0x72`: `1A80`, `1A87`, `1A89`, and `1A91`.
- KWP frame validation, address checks, checksum checks, and raw response logging.
- Lighting catalog: 11 front functions and 9 rear functions.
- Live light control and light-show execution remain locked until the ECU identity and each control command are independently verified on the vehicle.

## Safety boundary

A positive KWP response from address `0x72` confirms that an ECU at that address responded. It does not, by itself, prove the ECU model or prove that a lighting-control command is safe. The app must not send unverified output-control or coding commands.

## Build

The GitHub Actions workflow builds an unsigned ARM64 iOS IPA with a minimum deployment target of iOS 16.0. The unsigned IPA is not directly installable until it is signed for a device.
