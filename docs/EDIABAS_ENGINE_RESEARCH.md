# EDIABASX embedded engine integration

## What is integrated

BMW Light Studio pins the upstream repository as a Git submodule:

- Repository: https://github.com/emdzej/ediabasx-embedded
- Pinned revision: bad96d9a558cf877c7647d5dc6a2a460d3ce0fe3
- Engine: C11 BEST/2 VM + EDIABAS wrapper + PROBE asynchronous host ABI.
- Source files are compiled into the iOS app; the iOS host is not dependent on Node, Python, Windows, or macOS at runtime.

The first app feature is the offline PRG/GRP inspector. It imports user-supplied SGBD files, parses ECU metadata, job names, argument counts, result counts, and table counts. It does not include BMW proprietary PRG/DATEN data.

## Why PROBE async ABI

The upstream PROBE ABI supports an asynchronous host mode. The VM parks on a file or transport request, the host services it, and then resumes the VM. This is a suitable shape for CoreBluetooth because Bluetooth GATT operations are asynchronous and must not block the main thread.

The app's C bridge currently exposes:
- PRG/GRP loading and file requests;
- ECU metadata and job-list inspection;
- async transport request inspection and reply functions;
- job result export.

The UI currently uses only file loading and metadata inspection. Job execution is not exposed yet.

## Remaining transport work

The vLinker BM+ uses an ELM327-style BLE command channel. It is not a raw serial K+DCAN cable. The app still needs an ELM-specific transport adapter that maps PROBE requests and the selected SGBD's communication parameters to AT commands, KWP Fast Init, CAN mode, response parsing, and session cleanup.

The transport adapter must be verified separately for each protocol/profile. It must not treat a Tool32 job name as a raw KWP request. For FRM_70, the public Tool32 job steuern_lampen_digital is a lead for job execution; it does not by itself prove the ELM transport or every argument. FRM_87 direct output control remains unverified.

## Licensing and attribution

The upstream C engine is licensed under GNU AGPL-3.0-only. The upstream NOTICE requires the attribution:

> Based on PROBE by Michał Jaskólski (https://emdzej.pl)

The pinned source and its LICENSE / NOTICE.md are kept in the submodule. The app shows the attribution in the PRG inspector. Any distribution of this combined app must preserve the AGPL requirements and make the corresponding source available. A commercial/closed-source distribution requires a separate licence from the upstream author.

## Safety boundary

- No arbitrary Tool32 job can be run from the current UI.
- No FRM actuator request is enabled.
- Read-only PRG inspection does not establish that a job is safe.
- Before enabling a lamp job, validate the exact SGBD revision, argument schema, request/response transport, negative responses, stop behavior, and control-return sequence.


## Offline job dry-run

The PRG Inspector can now execute a selected BEST/2 job in a no-transport dry-run. It virtually acknowledges only connection setup, parameter setup, answer-length setup, and timer requests. It stops before the first SEND/RAW/frequent-I/O operation and displays the requested bytes. If the job asks for a real interface value (ignition, battery, port, or other state), the dry-run stops rather than inventing a value.

This exposes the first wire request encoded by a user-supplied PRG without connecting to a vehicle or adapter. The displayed bytes are the PRG's transport request before any profile-specific ELM framing; they are not automatically safe to transmit. The dry-run never calls BluetoothManager and never writes to the adapter.
