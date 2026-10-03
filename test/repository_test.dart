import 'package:flutter_test/flutter_test.dart';
import 'package:readora/domain/document.dart';
import 'package:readora/domain/document_parser.dart';
import 'package:readora/infrastructure/sqlite_library.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late SqliteLibrary library;
  setUp(() async {
    sqfliteFfiInit();
    library = await SqliteLibrary.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });
  tearDown(() => library.close());

  ReadDocument document() => ReadDocument(
    id: 'one',
    title: 'My notes',
    source: 'Original text.',
    language: 'en-US',
    segments: DocumentParser().parse('First. Second.'),
    createdAt: DateTime.utc(2026, 10, 3),
  );

  test(
    'persists original text, progress, voice and bookmarks independently',
    () async {
      await library.insert(document());
      await library.saveProgress(
        document().copyWith(
          currentIndex: 1,
          voiceId: 'voice',
          speed: 1.25,
          listenedMs: 5000,
        ),
      );
      await library.addBookmark('one', 1, 'Return here');
      final restored = (await library.get('one'))!;
      expect(restored.source, 'Original text.');
      expect(restored.currentIndex, 1);
      expect(restored.voiceId, 'voice');
      expect(restored.speed, 1.25);
      expect(restored.listenedMs, 5000);
      expect((await library.bookmarks('one')).single.segmentIndex, 1);
    },
  );
  test(
    'trash and restore preserve content and progress; purge removes bookmarks',
    () async {
      await library.insert(document());
      await library.saveProgress(document().copyWith(currentIndex: 1));
      await library.addBookmark('one', 1, 'Saved');
      await library.setDeleted('one', true);
      expect(await library.list(), isEmpty);
      expect((await library.list(deleted: true)).single.id, 'one');
      await library.setDeleted('one', false);
      expect((await library.get('one'))!.currentIndex, 1);
      expect((await library.bookmarks('one')).length, 1);
      await library.setDeleted('one', true);
      await library.purge('one');
      expect(await library.get('one'), isNull);
      expect(await library.bookmarks('one'), isEmpty);
    },
  );
  test('permanent deletion refuses an active document', () async {
    await library.insert(document());
    await expectLater(library.purge('one'), throwsStateError);
    expect(await library.get('one'), isNotNull);
  });
  test('documents imported from the same source stay independent', () async {
    await library.insert(document());
    await library.insert(document().copyWith(id: 'two', title: 'Another copy'));
    await library.saveProgress(document().copyWith(currentIndex: 1));
    expect((await library.get('two'))!.currentIndex, 0);
    expect((await library.list()).length, 2);
  });
  test(
    'history survives progress writes and is scoped to a document',
    () async {
      await library.insert(document());
      await library.addHistory('one', 'Played');
      await library.saveProgress(document().copyWith(currentIndex: 1));
      expect((await library.history('one')).single.action, 'Played');
    },
  );
}
