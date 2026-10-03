# Readora

A Flutter app for iPhone that reads Markdown and text aloud and remembers your place.

## First version

Readora now includes:

- Import from Files (`.md`, `.markdown`, and UTF-8 `.txt`, up to 10 MB), or paste text.
- A local SQLite library that keeps its own copy of each document.
- English and Russian sentence segmentation, including long-segment limits.
- Apple system speech, per-document voice and pace, and highlighted reading text.
- Play, pause, stop, previous/next part, and jump-to-part navigation.
- Saved progress, named bookmarks, listening history, and recoverable trash.
- Background audio and system media controls through `audio_service`.
- Handling for interruptions and disconnected headphones without automatic resume.
- A Cupertino interface, an app icon, and an About dialog showing the installed version.

Pause and resume restart the current segment. Progress is checkpointed every five
seconds, at segment transitions, and at app lifecycle events. A force kill can
lose the last in-flight write; Readora does not promise exact audio-timestamp
recovery. Reading state and bookmarks do not depend on the original file remaining
available.

System voice availability varies by device. Download the desired voices in iPhone
Accessibility settings before using airplane mode. This app does not send document
text to a remote speech service and does not bundle Kokoro or Silero models.

The original product brief is preserved in [docs/PRODUCT_BRIEF.md](docs/PRODUCT_BRIEF.md).
PDF/EPUB import, cloud sync, audio export, and a share extension remain future work.
The first version streams system speech; it does not create a persistent audio cache.

## Stack and target

- Flutter **3.44.8** / Dart **3.12.2**, pinned in CI.
- iPhone, **iOS 15+**, portrait layout.
- Bundle identifier: `app.vestitsky.readora`.
- SQLite (`sqflite`), Apple speech via `flutter_tts`, and `audio_service` /
  `audio_session` for background controls.
- Native Files picker via `file_selector`.
- No account, backend, or FreeDictor service required.

Dependency setup uses Swift Package Manager plus Flutter's CocoaPods fallback for
plugins that still require it. The application source lives in WSL. When using a
Windows Flutter SDK, run SDK commands in a temporary Windows source mirror and
keep Git operations in WSL.

## Run and verify

With the pinned Flutter SDK:

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
python3 -B -m unittest discover -s tool -p 'test_*.py'
```

Use macOS/Xcode for `flutter run` on an iOS simulator or signed iPhone. This repository
contains only an iOS platform target.

Automated tests exercise sentence parsing, imports, SQLite transactions,
bookmarks/trash, playback state and cancellation, native speech callback mapping,
the create/play/bookmark UI flow, and IPA version/packaging checks.

Real-device acceptance remains necessary for voice quality, downloaded voices in
airplane mode, long-running lock-screen playback, phone calls, headphones, and
sideloaded upgrades. Automated checks and successful compilation do not substitute
for those device tests.

## GitHub Actions and IPA delivery

The [Readora iOS IPA workflow](.github/workflows/ios.yml) runs on relevant pushes to
`main`, pull requests, and manual dispatch. It formats/checks/tests the application,
builds on a macOS runner, verifies the embedded version, and uploads an IPA plus
its SHA256 and build metadata.

Outputs are generated in [action/](action/README.md). They are uploaded as a private
GitHub Actions artifact with 90-day retention. Downloaded binaries belong in
`action/` and are intentionally ignored by Git.

```sh
gh workflow run ios.yml --repo vestitsky/Readora
gh run list --repo vestitsky/Readora --workflow ios.yml
gh run download <run-id> --repo vestitsky/Readora --dir action
```

**The workflow produces an unsigned IPA for sideloading.** An ordinary iPhone needs
it signed by a suitable sideloading tool. Apple signing credentials are not in this
repository, and this workflow does not publish to TestFlight or the App Store.

### Version policy

The source starts at `0.1.0+1`. CI increases the visible patch version for each new
workflow run and includes both run number and attempt in the build number:

- First run: `0.1.0 (101)`.
- Next run: `0.1.1 (201)`.
- Retry of that run: `0.1.1 (202)`.

Both identifiers are passed to Flutter and verified inside the built app. They
also appear in the app's About dialog, artifact name, and IPA filename. Preserve
this numbering for future deliveries and use the latest source for new versions.
See [action/README.md](action/README.md) for the full rules. Keep the same bundle ID
and signing identity when upgrading to preserve the installed app and its library.

## Project layout

```text
lib/domain/           Documents, parsing, speech and storage interfaces
lib/application/      Import use case and serialized playback session
lib/infrastructure/   SQLite, Files picker, speech, and media-control adapters
lib/presentation/     Cupertino library, reader, import, bookmarks, and trash
ios/                  iPhone application and audio background configuration
test/                 Behavioral and widget tests
tool/                 Tested version resolution and IPA packaging
.github/workflows/    macOS validation and build pipeline
action/               Downloaded IPA output and checksum files
```

Keep user documents, databases, credentials, signing profiles, and generated audio
out of Git. This is a private project; no public license has been selected.
