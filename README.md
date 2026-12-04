# Readora

Listen to your own books and documents on iPhone, and pick up where you left off.
Readora is a Flutter app that uses on-device Apple voices and needs no account.

## Features

- Import PDF, EPUB, Markdown, or UTF-8 text from Files, or paste text.
- Listen in English or Russian using Apple system voices, with voice previews and per-document pace.
- Follow highlighted text that scrolls only when the next sentence needs to come into view.
- Listen in the background with lock-screen controls. Playback pauses for interruptions or headphone disconnects.
- Keep your progress, bookmarks, listening history, and recoverable trash in a local library.
- Choose **System**, **Light**, or **Dark** appearance in Settings.

Readora does not send document text to a remote speech service. It can read offline
with installed iOS voices. The local library keeps its own copy of imported text,
so reading progress and bookmarks do not depend on the original file.

Playback resumes at the start of the saved text segment, not at an exact audio
position. Force-quitting can lose the last in-flight progress update. Readora does
not include cloud sync, audio export, or a share extension.

## Voices and offline listening

In the reader, open **Voice → Voice & pace** to preview or choose a voice.
**Automatic · best available** prefers installed Premium voices, then Enhanced
voices, and otherwise uses the iOS default. Previewing does not advance reading
progress or save the trial voice.

Before going offline, download the voices you want in **iPhone Settings →
Accessibility → Read & Speak → Voices** (called **Spoken Content** on older iOS).
Voice availability varies by device and language. See
[Apple's voice-download guide](https://support.apple.com/en-ie/111798).

## Importing documents

On an empty library, tap **Try a short read** to start with the built-in sample.
To bring your own document, tap **Add a document → Import from Files**. For PDF
and EPUB books, review the text preview before saving. Readora keeps the extracted
text, not the original file, page layout, or images.

| Format | Limits |
| --- | --- |
| PDF | Up to 50 MB and 5,000 pages. Requires a selectable text layer and an unlocked, copyable file. No built-in OCR; multi-column text may be read out of order. |
| EPUB 2/3 | Up to 50 MB. Requires a DRM-free file. Expanded archive size is limited to 200 MB, with up to 20 MB per text entry. |
| Markdown or UTF-8 text | Up to 10 MB. Files can use `.md`, `.markdown`, or `.txt`. |

Every import, including pasted text, is limited to 10 MB of extracted or entered text.

## Stack and target

- Flutter **3.44.8** / Dart **3.12.2**, pinned in CI.
- iPhone, **iOS 15+**, portrait layout.
- Bundle identifier: `app.vestitsky.readora`.
- SQLite (`sqflite`), Apple speech via `flutter_tts`, and `audio_service` /
  `audio_session` for background controls.
- Native Files picker via `file_selector`, PDFKit text extraction, and EPUB parsing
  with `archive`, `xml`, and `html`.
- No account or backend required.

Dependency setup uses Swift Package Manager with Flutter's CocoaPods fallback for
plugins that still require it.

## Run and verify

With the pinned Flutter SDK:

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
python3 -B -m unittest discover -s .github/scripts -p 'test_*.py'
```

Use macOS/Xcode for `flutter run` on an iOS simulator or signed iPhone. This repository
contains only an iOS platform target.

Automated tests cover importing, parsing, storage, playback, reader behavior, and
IPA packaging. macOS CI also tests the native PDFKit extractor.

Before releasing, test the Files picker, representative books, downloaded voices
in airplane mode, extended lock-screen playback, calls, headphone disconnects,
and upgrades on a real iPhone.

## GitHub Actions and IPA delivery

The [iOS workflow](.github/workflows/ios.yml) runs checks and builds on macOS.
**Its IPA is unsigned and must be signed before installation on an iPhone.** The
workflow does not publish to TestFlight or the App Store.

From the repository checkout, find a successful run and download its artifact:

```sh
gh run list --workflow ios.yml
gh run download <run-id> --dir action
```

Artifacts are retained for 90 days. The local `action/` output contains
`Readora-<version>+<build>-unsigned.ipa`, its `.ipa.sha256` checksum, and
`build-info.json`. These generated files are ignored by Git.

CI adds `run_number - 1` to the patch version from `pubspec.yaml` and calculates
`build = run_number * 100 + run_attempt`. Packaging verifies both values against
the built app. Keep the workflow numbering, bundle ID, and signing identity
stable. Use a new run on current source for each release; retrying an older run
rebuilds that run's source.

## Project layout

```text
lib/domain/           Documents, parsing, speech and storage interfaces
lib/application/      Import, appearance, and serialized playback session
lib/infrastructure/   SQLite, book decoding, Files picker, speech, and media controls
lib/presentation/     Cupertino library, reader, import, settings, bookmarks, and trash
ios/                  iPhone application and audio background configuration
test/                 Behavioral and widget tests
.github/scripts/      CI helpers for PDFKit checks, versioning, and packaging
.github/workflows/    macOS validation and build pipeline
action/               Local IPA output (ignored by Git)
```

No open-source license has been selected.
