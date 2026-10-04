# Readora

A Flutter app for iPhone that reads books and documents aloud and remembers your place.

## Features

Readora now includes:

- Import PDF and EPUB books from Files (up to 50 MB), with a text preview before saving.
- Import Markdown and UTF-8 text (`.md`, `.markdown`, `.txt`, up to 10 MB), or paste text.
- A local SQLite library that keeps its own copy of each document.
- English and Russian sentence segmentation, including long-segment limits.
- Apple system speech with automatic Premium / Enhanced voice selection, voice previews,
  per-document voice and pace, and highlighted reading text.
- Play, pause, stop, previous/next part, and jump-to-part navigation.
- Stable reading view: highlighting keeps visible sentences in place and scrolls
  only to reveal the next sentence when needed.
- Saved progress, named bookmarks, listening history, and recoverable trash.
- Background audio and system media controls through `audio_service`.
- Handling for interruptions and disconnected headphones without automatic resume.
- A Cupertino interface with saved **System / Light / Dark** appearance in Settings.
- An app icon and installed version/build shown in Settings.

Pause and resume restart the current segment. Progress is checkpointed every five
seconds, at segment transitions, and at app lifecycle events. A force kill can
lose the last in-flight write; Readora does not promise exact audio-timestamp
recovery. Reading state and bookmarks do not depend on the original file remaining
available.

System voice availability varies by device. Download the desired voices in iPhone
Accessibility settings before using airplane mode. This app does not send document
text to a remote speech service and does not bundle Kokoro or Silero models.

The original product brief is preserved in [docs/PRODUCT_BRIEF.md](docs/PRODUCT_BRIEF.md).
Cloud sync, audio export, and a share extension remain future work.
The first version streams system speech; it does not create a persistent audio cache.

## More natural voices

Open a book and tap **Voice → Voice & pace**. **Automatic · best available**
prefers Premium voices, then Enhanced voices for the book's language. Within the
same quality tier it prefers the matching dialect. If only Standard voices are
installed, it keeps the iOS default. Existing documents using the old System
default automatically use this improved selection; explicitly saved voices are
preserved.

The picker groups installed voices by quality and shows their dialect. Select a
voice, tap **Preview voice**, and tap **Apply** when you like it. Preview pauses
book playback without advancing its position, counting preview time, or saving
the trial voice. Stop the preview with its button or system media controls. It
also stops when you leave the picker or put the app in the background.

To install more voices, open **iPhone Settings → Accessibility → Read & Speak →
Voices** (called **Spoken Content** on older iOS), choose English or Russian, and
download an Enhanced or Premium variant if offered. Wait for the download to
finish on Wi-Fi, then return to Readora. The picker refreshes on return; a manual
**Refresh voices** button is also available. See [Apple's voice-download guide](https://support.apple.com/en-ie/111798)
and [Read & Speak settings](https://support.apple.com/guide/iphone/iph96b214f0/ios).

Apple controls which voices are available on each device and language. Readora
cannot install Apple voices directly or bundle them in its IPA. This update uses
higher-quality installed Apple voices; it does not add a cloud voice service or a
new bundled neural model. Voice quality must be auditioned on the actual iPhone.

## Importing books and choosing a theme

Tap **Add a document → Import from Files** and choose a PDF or EPUB. Review its
extracted text, edit the title, choose a language if needed, and tap **Save**.
The full extracted text is stored locally and uses the same speech, progress,
bookmarks, and trash features as other documents. Original page layouts, images,
and binary book files are not stored or rendered.

PDF text is extracted on-device using Apple's PDFKit, in page order. Scanned or
image-only PDFs need OCR before importing; no OCR is included. Password-protected
or copy-restricted PDFs need an unlocked, copyable version. Complex multi-column
PDF layouts may produce imperfect reading order. PDF imports allow up to 5,000 pages.

EPUB 2/3 content is read in package spine order, with book-title metadata and
Unicode text. Navigation documents, scripts, styles, and non-linear supplemental
items are skipped. Standard font obfuscation is accepted; DRM-protected books are
rejected with an explanation. The text limit is 10 MB per import. EPUB expansion
is bounded to 200 MB with a 20 MB limit per text entry. Very large books should be
split before importing.

Use the library's **gear icon → Appearance → Dark** to enable the dark theme.
**System** follows the iPhone setting. The choice survives app restarts; upgrading
an existing library adds the setting without replacing reading data.

## Stack and target

- Flutter **3.44.8** / Dart **3.12.2**, pinned in CI.
- iPhone, **iOS 15+**, portrait layout.
- Bundle identifier: `app.vestitsky.readora`.
- SQLite (`sqflite`), Apple speech via `flutter_tts`, and `audio_service` /
  `audio_session` for background controls.
- Native Files picker via `file_selector`, PDFKit text extraction, and EPUB parsing
  with `archive`, `xml`, and `html`.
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
the create/play/bookmark UI flow, EPUB spine order and protection handling, book-import
previews/errors/cancellation, theme changes and persistence, quality-ranked voice selection,
voice preview cancellation and state isolation, reader scrolling at sentence boundaries
and during rapid navigation, and IPA version/packaging checks.
CI also compiles and runs `tool/test_pdf.swift` against the same PDFKit extractor used
on iPhone, covering real Unicode/page-order fixtures, blank and corrupt PDFs, size
limits, and encrypted PDFs.

Real-device acceptance remains necessary for the Files picker, representative books,
iOS PDFKit behavior, voice quality, downloaded voices in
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
also appear in the app's Settings, artifact name, and IPA filename. Preserve
this numbering for future deliveries and use the latest source for new versions.
See [action/README.md](action/README.md) for the full rules. Keep the same bundle ID
and signing identity when upgrading to preserve the installed app and its library.

## Project layout

```text
lib/domain/           Documents, parsing, speech and storage interfaces
lib/application/      Import, appearance, and serialized playback session
lib/infrastructure/   SQLite, book decoding, Files picker, speech, and media controls
lib/presentation/     Cupertino library, reader, import, settings, bookmarks, and trash
ios/                  iPhone application and audio background configuration
test/                 Behavioral and widget tests
tool/                 Tested version resolution and IPA packaging
.github/workflows/    macOS validation and build pipeline
action/               Downloaded IPA output and checksum files
```

Keep user documents, databases, credentials, signing profiles, and generated audio
out of Git. This is a private project; no public license has been selected.
