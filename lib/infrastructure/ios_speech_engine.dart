import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import '../domain/speech_engine.dart';
import '../domain/voice_catalog.dart';

class IosSpeechEngine implements SpeechEngine {
  IosSpeechEngine(this._tts, {required this.activate});
  final FlutterTts _tts;
  final Future<bool> Function() activate;
  Completer<void>? _active;
  void Function()? _started;
  int _generation = 0;
  List<SpeechVoice>? _cachedVoices;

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
    final voices = (raw as List)
        .whereType<Map>()
        .map(
          (v) => SpeechVoice(
            id: v['identifier']?.toString() ?? '',
            name: v['name']?.toString() ?? 'System voice',
            language: v['locale']?.toString() ?? '',
            quality: switch (v['quality']?.toString().toLowerCase()) {
              'premium' => VoiceQuality.premium,
              'enhanced' => VoiceQuality.enhanced,
              _ => VoiceQuality.standard,
            },
          ),
        )
        .where(
          (v) =>
              v.id.isNotEmpty &&
              (VoiceCatalog.matchesLanguage(v, 'en') ||
                  VoiceCatalog.matchesLanguage(v, 'ru')),
        )
        .toList();
    _cachedVoices = voices;
    return voices;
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
    final available = _cachedVoices ?? await voices();
    if (generation != _generation) return;
    final selected = voiceId.isEmpty
        ? VoiceCatalog.automatic(available, language)
        : available
              .where(
                (voice) =>
                    voice.id == voiceId &&
                    VoiceCatalog.matchesLanguage(voice, language),
              )
              .firstOrNull;
    if (voiceId.isNotEmpty && selected == null) {
      throw StateError(
        'The selected voice is unavailable. Choose Automatic or download it again in iPhone Settings.',
      );
    }
    final spokenLanguage = selected?.language ?? language;
    if (!await _tts.isLanguageAvailable(spokenLanguage)) {
      throw StateError(
        'No voice for this language. Download a voice in iPhone Accessibility settings.',
      );
    }
    if (generation != _generation) return;
    if (!await activate()) {
      throw StateError('Audio is busy. Try again after the interruption.');
    }
    if (generation != _generation) return;
    await _tts.setLanguage(spokenLanguage);
    if (generation != _generation) return;
    if (selected != null) {
      final applied = await _tts.setVoice({'identifier': selected.id});
      if (generation != _generation) return;
      if (applied != 1) {
        _cachedVoices = null;
        if (voiceId.isNotEmpty) {
          throw StateError(
            'This voice could not be loaded. Download it again or choose Automatic.',
          );
        }
        await _tts.clearVoice();
      }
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
    _cachedVoices = null;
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
