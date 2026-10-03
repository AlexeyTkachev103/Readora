# Readora

An iPhone app for listening to your documents and continuing where you left off.

Readora turns Markdown and plain text into a personal listening library. Import
notes, articles, or long documents, choose a voice, and listen while following the
text or using your phone for something else. Your documents, bookmarks, and
reading progress stay on your device.

## Project status

This repository currently contains the product brief only. There is no iOS app,
application code, build pipeline, or installable release yet.

The requirements below describe the proposed first version, based on the existing
FreeDictor project and the decision to create a separate app for iPhone. They are
implementation targets, not claims about features already built. The framework,
minimum iOS version, and speech engine remain open decisions.

## Relationship to FreeDictor

FreeDictor is a local desktop service with a Python/FastAPI backend, SQLite
storage, a browser player, and Kokoro/Silero speech providers. Its useful core idea
is a document library that reads aloud and remembers progress.

Readora carries that idea into an independent iPhone application. The intended
app should work without a running FreeDictor server, WSL, or a desktop computer.
The original project remains a reference for behavior and lessons learned; this
repository starts fresh and does not copy its code, database, or model files.

## Product principles

- **Keep the library local.** Store an independent copy of every imported document.
  Removing the original file must not remove the imported copy.
- **Remember the reader's place.** Save progress during playback and at navigation
  and lifecycle events. Relaunching should restore the saved segment reliably.
- **Make listening practical on a phone.** Support background playback, lock-screen
  controls, interruptions, and comfortable controls on a small screen.
- **Work offline after setup.** Once any required voices or models are available,
  importing local files, reading, and listening should not require a network.
- **Keep the first version focused.** No account or subscription is required for
  the core document library and listening flow.

## First-version scope

### Add and manage documents

- Import UTF-8 `.md`, `.markdown`, and `.txt` files through the iOS Files picker.
- Create a document by pasting text and entering a title.
- Show a library with title, language, progress, and last-listened information.
- Let the user choose English or Russian for each document. Language detection
  may suggest a choice, but must allow correction.
- Store the original text and a normalized representation for playback.
- Move deleted documents to a recoverable trash. Permanent deletion is a separate,
  explicit action.
- Treat an imported file as a snapshot. Replacing its content must be deliberate;
  a changed or missing source file must not silently reset progress.

### Read and listen

- Convert document text into stable, ordered speech segments with correct English
  and Russian sentence boundaries.
- Present readable text with headings, paragraphs, lists, and quotations where
  practical. Avoid speaking Markdown punctuation as formatting instructions.
- Highlight the current segment and let the user tap text to jump to it.
- Provide play, pause, stop, previous-segment, and next-segment controls.
- Offer voice and speaking-speed choices supported by the selected engine, and
  remember those choices for each document.
- Continue listening with the screen locked or another app in the foreground.
- Handle audio interruptions and headphone disconnection without losing position
  or unexpectedly starting playback.
- Show useful loading and speech errors, with a way to retry.

### Save progress and bookmarks

- Persist the current segment, completion state, selected voice, speaking speed,
  and actual listening time for each document.
- Restore at least the current segment after closing or restarting the app.
  Resuming within a segment is a later refinement unless the chosen speech engine
  supports it reliably.
- Save named bookmarks and jump back to them.
- Keep a simple listening history and a visible continue-reading entry point.
- Allow completed documents to be restarted and tracked correctly.

### Handle long documents and storage

- Process and present long documents in chunks to keep the interface responsive.
- Produce speech incrementally; do not require generating an entire book first.
- If the engine produces audio files, cache them with keys that include text,
  voice, speed, and engine identity, and bound the cache size.
- Let cached audio be cleared without deleting documents, bookmarks, or progress.
- Explain required voice downloads and storage use before downloading large assets.

## Main user journey

1. Open Readora and import a file or paste text.
2. Confirm the document title and language.
3. Open the reader, choose a voice and speed, and press Play.
4. Follow the highlighted text, add a bookmark, or lock the phone and keep listening.
5. Pause or close the app.
6. Return to the library and continue from the saved position.

The initial screens are Library, Import / New Document, Reader / Player,
Bookmarks / History, Trash, and Settings. Some can be sheets or panels rather than
separate screens.

## Technical direction

The implementation should separate document parsing, library persistence,
playback state, and speech synthesis from the interface. These parts need clear
boundaries so they can be tested independently and the speech engine can change
without rewriting the library.

Proposed core records are Document, Segment, ReadingState, Bookmark,
ListeningSession, and VoiceSettings. Stable identifiers should connect stored
progress and bookmarks to the correct document and segment.

Local persistence should commit document and progress changes transactionally.
Audio caches should be disposable; they must never be the only copy of user data.
No document text should be sent to a remote speech service by default.

Before application scaffolding, decide:

- **Framework:** native Swift/SwiftUI or Flutter, based on iOS audio integration,
  development workflow, and maintenance needs.
- **Speech engine:** evaluate iOS system speech for the initial version, especially
  English/Russian quality, offline availability, voice selection, and background
  behavior. Evaluate bundled models only if their quality and device costs justify
  them. FreeDictor's Kokoro/Silero setup is not assumed to transfer directly to iOS.
- **Persistence:** choose a local database approach suitable for the selected stack.
- **Device support:** choose the minimum iOS version and test on a real iPhone.
- **Distribution:** establish a macOS/Xcode build and signing route for device
  testing and eventual TestFlight delivery. Development files can live in WSL;
  an iOS build still needs the appropriate Apple build environment.

## Acceptance criteria for the first usable build

- An English and a Russian document can each be imported, opened, and spoken.
- A long document remains responsive while navigating and listening.
- Playback continues while the screen is locked, with working playback controls.
- After an interruption or app relaunch, the correct document and saved segment
  are restored. The app does not claim to preserve unsaved in-flight progress.
- Bookmarks, voice choices, and speed settings survive relaunch.
- Documents remain readable after their source files are removed.
- Deleting and restoring a document preserves its content and saved state.
- Core reading and listening work in airplane mode after required voice setup.
- Clearing cached speech preserves the library and reading progress.
- Paused time is not counted as listening time, and replaying a completed document
  does not leave its completion status stuck.

## Development and validation

Build in small, testable steps:

1. Select the framework and validate English/Russian speech on an iPhone.
2. Implement text import, parsing, and persistent library storage.
3. Add the reader, speech controls, and saved playback position.
4. Add background playback, interruption handling, bookmarks, and trash.
5. Verify offline use, long documents, accessibility, and device delivery.

Use automated tests for parsing, content replacement, persistence, playback state,
and cache invalidation where applicable. Include regressions for FreeDictor's
observed stale content-hash updates and missed Cyrillic sentence boundaries.

Run the selected stack's formatting, static analysis, and tests before declaring
an implementation complete. Background audio, lock-screen controls, interruptions,
and voice quality also need real-device checks. An installable build is only
reported when an actual artifact exists and has been verified.

## Possible later additions

These are outside the initial scope:

- PDF and EPUB import, including a separate decision about scanned PDF/OCR support.
- Receiving text and files from other apps through a share extension.
- Web article import, full-library search, and a sleep timer.
- iCloud synchronization, backup/export, and an iPad layout.
- Additional languages, optional higher-quality local voices, and audiobook export.

## Privacy and repository hygiene

This is a private project repository. Keep personal documents, local databases,
generated audio, downloaded models, credentials, and signing assets out of Git.
Add stack-appropriate ignore rules when application development begins. No public
release or open-source license has been selected at this stage.
