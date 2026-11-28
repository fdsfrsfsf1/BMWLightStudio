# BMW Light Studio

SwiftUI starter project for BMW E90 (2006) with a dark minimal interface and BLE discovery scaffold for vLinker BM+.

## Important
- The current app is a UI/BLE discovery prototype only.
- It does not send FRM coding or lighting-control commands.
- Do not use any control as a real vehicle function until FRM communication is implemented and tested safely.

## GitHub Actions
The workflow `.github/workflows/build-ipa.yml` builds an unsigned iOS app on a macOS GitHub Actions runner and packages it as an unsigned IPA artifact. Download the artifact from the completed workflow run, then sign it with Sideloadly using your own Apple ID.
