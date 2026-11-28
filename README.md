# BMW Light Studio — Vgate OBD transport test

This version uses the GATT profile observed on the user's vLinker BM-IOS adapter:

- Service `18F0`
- Notify / receive characteristic `2AF0`
- Write / transmit characteristic `2AF1`

Once notifications are enabled, the app offers one safe ELM identification request: `ATI\r`.
It does not send ECU diagnostic, coding, or FRM control commands. A successful ATI response confirms the BLE-to-ELM transport only, not access to the BMW FRM module.
