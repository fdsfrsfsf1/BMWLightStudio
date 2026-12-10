# FRM output-control protocol research

Status: **not enabled; no actuator command is sent by the app**.

## Vehicle evidence already captured

The E90 session confirms KWP Fast Init to target address 0x72, tester 0xF1, and positive FRM responses for identification and read-only status services. The user's captures include:

- `1A 80` identification response;
- `1A 87` hardware-identification response;
- `1A 89` supplier serial response;
- `30 02 01` (`STATUS_LAMPEN_DIGITAL`) raw status response;
- `30 14 01` (`STATUS_LAMPEN_KURZSCHLUSS`) raw response;
- `30 16 01` (`STATUS_LAMPEN_KURZSCHLUSS_COUNTER`) raw response.

These confirm communication and read-only access. They do not prove the byte semantics of the status payload or the actuator-control protocol.

## Public Tool32 evidence

A publicly available BMW diagnostic discussion reports a successful call:

```
apiJob("FRM_70", "steuern_lampen_digital",
       "AUSGANG_FL_LINKS;ein", "")
JOB_STATUS = OKAY
```

The same discussion reports a right high-beam output example. This establishes that a Tool32 job named `STEUERN_LAMPEN_DIGITAL` exists for at least one FRM_70 diagnostic data set. It does **not** reveal the KWP request bytes, response semantics, pulse duration, off command, or return-control sequence. It is not proof that the same job exists in FRM_87 or that its arguments map identically on this E90.

A separate FRM_87 reference table documents `LampNrTexte` values 0x00–0x1F for short-circuit counter/reset references. These are diagnostic lamp identifiers, not a wire-level actuator protocol. FRM_87 and FRM_70 mappings are not interchangeable in all variants.

## Current implementation rule

- Keep `frm87OutputControlVerified = false`.
- Never send the speculative `30 01 07 <channel> <state>` sequence.
- Never treat `JOB_STATUS = OKAY` from a reset/counter job as proof of lamp activation.
- Do not use a short-circuit counter reset as a substitute for component activation.
- Do not infer lamp ON/OFF from the two-byte records in `STATUS_LAMPEN_DIGITAL`.

## Evidence required before enabling control

At minimum, obtain a trace for the exact ECU variant showing:

1. the selected SGBD/PRG and ECU identification;
2. one known-safe component activation request and its positive response;
3. the corresponding deactivation or return-control request and response;
4. the post-test read-only status and confirmation that normal ECU control resumed.

The trace must come from the same ECU family and relevant software variant. Until then, the app may identify the ECU, read and preserve raw status records, and prepare diagnostic reports, but must not claim to activate lamps.
