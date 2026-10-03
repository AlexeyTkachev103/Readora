import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:readora/infrastructure/ios_speech_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_tts');
  final calls = <MethodCall>[];
  Future<void> emit(String event) async {
    ServicesBinding.instance.channelBuffers.push(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(event)),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
  }

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'getVoices') {
            return [
              {'identifier': 'en', 'name': 'English voice', 'locale': 'en-US'},
              {'identifier': 'ru', 'name': 'Russian voice', 'locale': 'ru-RU'},
            ];
          }
          if (call.method == 'isLanguageAvailable') return true;
          if (call.method == 'speak') {
            scheduleMicrotask(() => emit('speak.onStart'));
          }
          if (call.method == 'stop') {
            scheduleMicrotask(() => emit('speak.onCancel'));
          }
          return 1;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test(
    'native callbacks complete speech and speed/voice are applied',
    () async {
      final engine = IosSpeechEngine(FlutterTts(), activate: () async => true);
      await engine.initialize();
      expect((await engine.voices()).length, 2);
      var started = false;
      final speaking = engine.speak(
        'Hello.',
        language: 'en-US',
        voiceId: 'en',
        speed: 1.5,
        onStarted: () => started = true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(started, isTrue);
      expect(
        calls.firstWhere((c) => c.method == 'setSpeechRate').arguments,
        .75,
      );
      await emit('speak.onComplete');
      await speaking;
    },
  );
  test(
    'stopping waits for cancellation and does not finish the next speech',
    () async {
      final engine = IosSpeechEngine(FlutterTts(), activate: () async => true);
      await engine.initialize();
      final first = engine.speak(
        'First.',
        language: 'en-US',
        voiceId: '',
        speed: 1,
        onStarted: () {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await engine.stop();
      await first;
      var finished = false;
      final second = engine
          .speak(
            'Second.',
            language: 'en-US',
            voiceId: '',
            speed: 1,
            onStarted: () {},
          )
          .then((_) => finished = true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(finished, isFalse);
      await emit('speak.onComplete');
      await second;
      expect(finished, isTrue);
    },
  );
  test(
    'an immediate native error reaches the caller without an unhandled error',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'isLanguageAvailable') return true;
            if (call.method == 'speak') {
              ServicesBinding.instance.channelBuffers.push(
                'flutter_tts',
                const StandardMethodCodec().encodeMethodCall(
                  const MethodCall('speak.onError', 'Native voice failed'),
                ),
                (_) {},
              );
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            return 1;
          });
      final engine = IosSpeechEngine(FlutterTts(), activate: () async => true);
      await engine.initialize();
      await expectLater(
        engine.speak(
          'Hello',
          language: 'en-US',
          voiceId: '',
          speed: 1,
          onStarted: () {},
        ),
        throwsStateError,
      );
    },
  );
}
