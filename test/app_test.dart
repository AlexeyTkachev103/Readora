import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/playback_controller.dart';
import 'package:readora/application/document_import.dart';
import 'package:readora/domain/document.dart';
import 'package:readora/domain/library_repository.dart';
import 'package:readora/domain/speech_engine.dart';
import 'package:readora/presentation/app.dart';

class MemoryLibrary implements LibraryRepository {
  final docs = <String, ReadDocument>{};
  final savedBookmarks = <Bookmark>[];
  @override
  Future<void> insert(ReadDocument d) async {
    docs[d.id] = d;
  }

  @override
  Future<ReadDocument?> get(String id) async => docs[id];
  @override
  Future<void> saveProgress(ReadDocument d) async {
    docs[d.id] = d;
  }

  @override
  Future<List<DocumentSummary>> list({bool deleted = false}) async => docs
      .values
      .where((d) => d.deleted == deleted)
      .map(
        (d) => DocumentSummary(
          id: d.id,
          title: d.title,
          language: d.language,
          segmentCount: d.segments.length,
          currentIndex: d.currentIndex,
          completed: d.completed,
          listenedMs: d.listenedMs,
        ),
      )
      .toList();
  @override
  Future<void> setDeleted(String id, bool deleted) async {
    docs[id] = docs[id]!.copyWith(deleted: deleted);
  }

  @override
  Future<void> purge(String id) async {
    docs.remove(id);
  }

  @override
  Future<List<Bookmark>> bookmarks(String id) async =>
      savedBookmarks.where((b) => b.documentId == id).toList();
  @override
  Future<void> addBookmark(String id, int segment, String label) async {
    savedBookmarks.add(Bookmark(savedBookmarks.length + 1, id, segment, label));
  }

  @override
  Future<void> removeBookmark(int id) async {
    savedBookmarks.removeWhere((b) => b.id == id);
  }

  @override
  Future<List<HistoryEntry>> history(String id) async => [];
  @override
  Future<void> addHistory(String id, String action) async {}
}

class SilentSpeech implements SpeechEngine {
  Completer<void>? pending;
  @override
  Future<List<SpeechVoice>> voices() async => [];
  @override
  Future<void> speak(
    String text, {
    required String language,
    required String voiceId,
    required double speed,
    required void Function() onStarted,
  }) {
    onStarted();
    pending = Completer<void>();
    return pending!.future;
  }

  @override
  Future<void> stop() async {
    final p = pending;
    pending = null;
    p?.complete();
  }
}

void main() {
  testWidgets(
    'paste a document, play, pause, and bookmark the reading position',
    (tester) async {
      final library = MemoryLibrary();
      final player = PlaybackController(
        library: library,
        speech: SilentSpeech(),
      );
      await tester.pumpWidget(
        ReadoraApp(
          library: library,
          player: player,
          versionLabel: '0.1.0 (101)',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('addDocument')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Paste text'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('documentTitle')),
        'My first book',
      );
      await tester.enterText(
        find.byKey(const Key('documentText')),
        'First sentence. Second sentence.',
      );
      await tester.tap(find.byKey(const Key('saveDocument')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(library.docs.length, 1);
      expect(find.text('My first book'), findsWidgets);
      await tester.tap(find.byKey(const Key('playPause')));
      await tester.pumpAndSettle();
      expect(player.playing, isTrue);
      await tester.tap(find.byKey(const Key('playPause')));
      await tester.pumpAndSettle();
      expect(player.playing, isFalse);
      await tester.tap(find.byKey(const Key('addBookmark')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('bookmarkLabel')),
        'Return here',
      );
      await tester.tap(find.text('Save bookmark'));
      await tester.pumpAndSettle();
      expect(library.savedBookmarks.single.label, 'Return here');
      await player.shutdown();
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    },
  );
  testWidgets(
    'book import shows progress, confirms a preview and opens the full saved text',
    (tester) async {
      final library = MemoryLibrary();
      final player = PlaybackController(
        library: library,
        speech: SilentSpeech(),
      );
      final picked = Completer<ImportedText?>();
      await tester.pumpWidget(
        ReadoraApp(
          library: library,
          player: player,
          versionLabel: 'test',
          pickFile: () => picked.future,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('addDocument')));
      await tester.pumpAndSettle();
      expect(find.text('PDF · EPUB · Markdown · text'), findsOneWidget);
      await tester.tap(find.text('Import from Files'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Importing book…'), findsOneWidget);
      expect(
        tester
            .widget<CupertinoButton>(find.byKey(const Key('addDocument')))
            .onPressed,
        isNull,
      );
      final text =
          'First page.\n\n${List.filled(100, 'A book sentence.').join(' ')}\n\nLast page.';
      picked.complete(
        ImportedText('My PDF book', text, plainText: true, formatLabel: 'PDF'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bookPreview')), findsOneWidget);
      expect(find.byKey(const Key('documentText')), findsNothing);
      await tester.tap(find.byKey(const Key('saveDocument')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(library.docs.values.single.source, text);
      expect(library.docs.values.single.segments.last.text, 'Last page.');
      expect(find.byKey(const Key('playPause')), findsOneWidget);
      await player.shutdown();
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    },
  );

  testWidgets('cancelled and failed file imports do not create a document', (
    tester,
  ) async {
    final library = MemoryLibrary();
    final player = PlaybackController(library: library, speech: SilentSpeech());
    var fail = false;
    await tester.pumpWidget(
      ReadoraApp(
        library: library,
        player: player,
        versionLabel: 'test',
        pickFile: () async {
          if (fail) throw const FormatException('Scanned pages need OCR.');
          return null;
        },
      ),
    );
    await tester.pumpAndSettle();
    for (final shouldFail in [false, true]) {
      fail = shouldFail;
      await tester.tap(find.byKey(const Key('addDocument')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import from Files'));
      await tester.pumpAndSettle();
      expect(library.docs, isEmpty);
      expect(find.byKey(const Key('bookPreview')), findsNothing);
      if (shouldFail) {
        expect(find.textContaining('Scanned pages need OCR.'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      expect(
        tester
            .widget<CupertinoButton>(find.byKey(const Key('addDocument')))
            .onPressed,
        isNotNull,
      );
    }
    await tester.pumpWidget(const SizedBox());
    player.dispose();
  });

  testWidgets(
    'small phone layout exposes import and version without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final library = MemoryLibrary();
      final player = PlaybackController(
        library: library,
        speech: SilentSpeech(),
      );
      await tester.pumpWidget(
        ReadoraApp(
          library: library,
          player: player,
          versionLabel: '0.1.0 (101)',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your next good listen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      player.dispose();
    },
  );
}
