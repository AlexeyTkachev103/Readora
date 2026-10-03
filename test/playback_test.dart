import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/playback_controller.dart';
import 'package:readora/domain/document.dart';
import 'package:readora/domain/document_parser.dart';
import 'package:readora/domain/speech_engine.dart';
import 'package:readora/infrastructure/sqlite_library.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FakeSpeech implements SpeechEngine {
  final spoken = <String>[];
  Completer<void>? pending;
  bool fail = false;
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
    if (fail) return Future.error(StateError('Voice unavailable'));
    spoken.add(text);
    onStarted();
    pending = Completer<void>();
    return pending!.future;
  }

  void finish() {
    final p = pending;
    pending = null;
    p?.complete();
  }

  @override
  Future<void> stop() async {
    finish();
  }
}

void main() {
  late SqliteLibrary library;
  late FakeSpeech speech;
  late PlaybackController player;
  late ReadDocument doc;
  var clock = Duration.zero;
  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  setUp(() async {
    sqfliteFfiInit();
    library = await SqliteLibrary.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    speech = FakeSpeech();
    clock = Duration.zero;
    player = PlaybackController(
      library: library,
      speech: speech,
      monotonicNow: () => clock,
    );
    doc = ReadDocument(
      id: 'a',
      title: 'Title',
      source: 'First. Second.',
      language: 'en-US',
      segments: DocumentParser().parse('First. Second.'),
      createdAt: DateTime.utc(2026),
    );
    await library.insert(doc);
    await player.open(doc);
  });
  tearDown(() async {
    await player.shutdown();
    player.dispose();
    await library.close();
  });

  test(
    'play advances and persists completion; replay resets completed state',
    () async {
      await player.play();
      await settle();
      expect(speech.spoken, ['First.']);
      speech.finish();
      await settle();
      expect(speech.spoken, ['First.', 'Second.']);
      speech.finish();
      await settle();
      expect(player.document!.completed, isTrue);
      expect((await library.get('a'))!.completed, isTrue);
      await player.play();
      await settle();
      expect(player.document!.completed, isFalse);
      expect(speech.spoken.last, 'First.');
    },
  );
  test(
    'pause does not advance on stale completion or count paused time',
    () async {
      await player.play();
      await settle();
      clock = const Duration(seconds: 4);
      await player.pause();
      await settle();
      expect(player.document!.currentIndex, 0);
      expect(player.document!.listenedMs, 4000);
      clock = const Duration(hours: 1);
      await player.checkpoint();
      expect((await library.get('a'))!.listenedMs, 4000);
      expect(player.playing, isFalse);
    },
  );
  test('seek cancels old speech and saves the new segment', () async {
    await player.play();
    await settle();
    await player.seek(1);
    await settle();
    expect(player.document!.currentIndex, 1);
    expect(speech.spoken.last, 'Second.');
    await player.pause();
    expect((await library.get('a'))!.currentIndex, 1);
  });
  test(
    'switching documents cannot advance or overwrite the previous one',
    () async {
      await player.play();
      await settle();
      final second = doc.copyWith(id: 'b', title: 'Second document');
      await library.insert(second);
      await player.open(second);
      await settle();
      expect(player.document!.id, 'b');
      expect(player.playing, isFalse);
      expect((await library.get('a'))!.currentIndex, 0);
    },
  );
  test('speech failure is visible and does not mark text complete', () async {
    speech.fail = true;
    await player.play();
    await settle();
    expect(player.error, contains('Voice unavailable'));
    expect(player.playing, isFalse);
    expect(player.document!.completed, isFalse);
  });
  test(
    'settings changes persist together and rapid commands leave one speaker',
    () async {
      await player.play();
      await settle();
      await Future.wait([player.seek(1), player.pause()]);
      await settle();
      expect(player.playing, isFalse);
      await player.setVoiceAndSpeed('my-voice', 1.5);
      final restored = (await library.get('a'))!;
      expect(restored.voiceId, 'my-voice');
      expect(restored.speed, 1.5);
    },
  );
}
