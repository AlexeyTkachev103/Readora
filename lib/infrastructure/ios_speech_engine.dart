import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import '../domain/speech_engine.dart';

class IosSpeechEngine implements SpeechEngine {
  IosSpeechEngine(this._tts, {required this.activate});
  final FlutterTts _tts;
  final Future<bool> Function() activate;
  Completer<void>? _active;
  void Function()? _started;
  int _generation = 0;

  Future<void> initialize() async {
    // Completion is tracked by callbacks because flutter_tts does not resolve
    // its awaitSpeakCompletion future when iOS cancels an utterance.
    await _tts.awaitSpeakCompletion(false);
    await _tts.autoStopSharedSession(false);
    _tts.setStartHandler(() => _started?.call());
    _tts.setCompletionHandler(_finish);
    _tts.setCancelHandler(_finish);
    _tts.setErrorHandler((message) => _finish(StateError(message.toString())));
  }

  void _finish([Object? error]) {
    final active = _active;
    _active = null;
    _started = null;
    if (active == null || active.isCompleted) return;
    if (error == null) {
      active.complete();
    } else {
      active.completeError(error);
    }
  }

  @override
  Future<List<SpeechVoice>> voices() async {
    final raw = await _tts.getVoices;
    return (raw as List)
        .whereType<Map>()
        .map(
          (v) => SpeechVoice(
            id: v['identifier']?.toString() ?? '',
            name: v['name']?.toString() ?? 'System voice',
            language: v['locale']?.toString() ?? '',
          ),
        )
        .where(
          (v) =>
              v.id.isNotEmpty &&
              (v.language.startsWith('en') || v.language.startsWith('ru')),
        )
        .toList();
  }

  @override
  Future<void> speak(
    String text, {
    required String language,
    required String voiceId,
    required double speed,
    required void Function() onStarted,
  }) async {
    final generation = ++_generation;
    if (!await _tts.isLanguageAvailable(language)) {
      throw StateError(
        'No voice for this language. Download a voice in iPhone Accessibility settings.',
      );
    }
    if (generation != _generation) return;
    if (!await activate()) {
      throw StateError('Audio is busy. Try again after the interruption.');
    }
    if (generation != _generation) return;
    await _tts.setLanguage(language);
    if (generation != _generation) return;
    if (voiceId.isNotEmpty) {
      final available = await voices();
      if (!available.any(
        (v) =>
            v.id == voiceId && v.language.startsWith(language.substring(0, 2)),
      )) {
        throw StateError(
          'The selected voice is unavailable. Choose System default.',
        );
      }
      await _tts.setVoice({'identifier': voiceId});
    }
    if (generation != _generation) return;
    await _tts.setSpeechRate((.5 * speed).clamp(.25, 1));
    if (generation != _generation) return;
    final completed = Completer<void>();
    _active = completed;
    _started = onStarted;
    // Listen to completion and the native request together. Native callbacks
    // can arrive before the request acknowledgement, including immediate errors.
    final request = _tts
        .speak(text)
        .then<void>(
          (result) {
            if (result != 1 && identical(_active, completed)) {
              _finish(StateError('The speech engine could not start.'));
            }
          },
          onError: (Object error, StackTrace stack) {
            if (identical(_active, completed)) _finish(error);
          },
        );
    await Future.wait<void>([completed.future, request]);
  }

  @override
  Future<void> stop() async {
    _generation++;
    _started = null;
    final pending = _active;
    await _tts.stop();
    if (pending != null) {
      // Consume the native cancel event before another utterance is installed.
      await pending.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          _finish();
          throw StateError('Speech did not stop. Please retry.');
        },
      );
    }
  }
}
