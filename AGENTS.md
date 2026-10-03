# Readora development

- Use Dart and Flutter. The app targets iPhone with iOS 15 or later.
- Keep source and Git operations in WSL.
- If using a Windows Flutter SDK, use a Windows temporary source mirror for SDK commands.
- Keep parsing and playback behavior out of UI widgets. Inject speech and persistence adapters.
- Add regression tests for every behavior change.
- Before pushing, run dart format, flutter analyze, flutter test, and the Python release-tool tests.
- Build iOS on macOS through .github/workflows/ios.yml.
- Every distributed IPA must have a distinct iOS version/build identity. Preserve the automatic run/attempt versioning and never reset the workflow numbering.
- Put downloaded IPAs and checksums in action/. Do not commit binary build artifacts.
- Report signing status clearly. Claim an IPA exists only after downloading it and verifying its SHA256 and embedded version.
- Never commit personal documents, database files, signing assets, credentials, or downloaded voices.
