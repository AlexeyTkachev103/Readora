import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:readora/infrastructure/readora_audio_handler.dart';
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
  test(
    'preview pauses reading without changing saved voice, position or listening time',
    () async {
      await player.seek(1);
      await player.play();
      await settle();
      clock = const Duration(seconds: 2);
      await player.previewVoice('sample', 1.25);
      await settle();
      expect(player.playing, isFalse);
      expect(player.previewing, isTrue);
      expect(player.audioActive, isTrue);
      expect(speech.spoken.last, contains('Readora'));
      clock = const Duration(seconds: 20);
      speech.finish();
      await settle();
      expect(player.previewing, isFalse);
      final saved = (await library.get('a'))!;
      expect(saved.currentIndex, 1);
      expect(saved.completed, isFalse);
      expect(saved.listenedMs, 2000);
      expect(saved.voiceId, '');
      expect(saved.speed, 1);
    },
  );

  test(
    'preview can be interrupted, replaced, and stopped without stale completions',
    () async {
      await player.previewVoice('one', 1);
      await settle();
      await player.previewVoice('two', 1);
      await settle();
      expect(player.previewing, isTrue);
      await player.pause();
      await settle();
      expect(player.audioActive, isFalse);
      await player.previewVoice('', 1);
      await settle();
      await player.play();
      await settle();
      expect(player.previewing, isFalse);
      expect(player.playing, isTrue);
      expect(speech.spoken.last, 'First.');
    },
  );

  test(
    'failed preview remains paused and does not become a book playback error',
    () async {
      speech.fail = true;
      await player.previewVoice('missing', 1);
      await settle();
      expect(player.previewError, contains('Voice unavailable'));
      expect(player.error, isNull);
      expect(player.previewing, isFalse);
      expect((await library.get('a'))!.completed, isFalse);
      speech.fail = false;
      await player.previewVoice('', 1);
      await settle();
      expect(player.previewError, isNull);
      await player.stopPreview();
      expect(player.previewing, isFalse);
    },
  );
  test(
    'media controls identify and stop preview without advancing the book',
    () async {
      final handler = ReadoraAudioHandler(player);
      await player.previewVoice('', 1);
      await settle();
      expect(handler.mediaItem.value!.title, 'Voice preview');
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.playbackState.value.controls, [MediaControl.stop]);
      await handler.stop();
      expect(player.audioActive, isFalse);
      expect(handler.mediaItem.value!.title, 'Title');
      expect((await library.get('a'))!.currentIndex, 0);
    },
  );
}
