import 'dart:async';
import 'package:flutter/foundation.dart';
import '../domain/document.dart';
import '../domain/library_repository.dart';
import '../domain/speech_engine.dart';

/// Owns the playback session. UI, lock-screen actions and interruptions use the
/// same serialized commands; obsolete utterances cannot advance a new session.
class PlaybackController extends ChangeNotifier {
  PlaybackController({
    required this.library,
    required this.speech,
    Duration Function()? monotonicNow,
  }) {
    final stopwatch = Stopwatch()..start();
    _now = monotonicNow ?? () => stopwatch.elapsed;
  }
  final LibraryRepository library;
  final SpeechEngine speech;
  late final Duration Function() _now;
  ReadDocument? document;
  bool playing = false;
  bool previewing = false;
  String? previewError;
  bool get audioActive => playing || previewing;
  String? error;
  Duration? _startedAt;
  int _generation = 0;
  Timer? _heartbeat;
  Future<void> _tail = Future.value();

  Future<void> _command(Future<void> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.catchError((Object e) {
      error = e.toString();
      notifyListeners();
    });
    return task;
  }

  Future<void> open(ReadDocument value) => _command(() async {
    await _halt();
    document = await library.get(value.id) ?? value;
    error = null;
    previewError = null;
    notifyListeners();
  });

  Future<void> play() => _command(() async {
    final d = document;
    if (d == null || playing) return;
    if (previewing) await _halt(notify: false);
    error = null;
    if (d.completed) document = d.copyWith(currentIndex: 0, completed: false);
    document = document!.copyWith(lastPlayedAt: DateTime.now());
    await _save();
    await library.addHistory(d.id, 'Played');
    _start();
  });

  void _start() {
    playing = true;
    final generation = ++_generation;
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(checkpoint().catchError((Object _) {}));
    });
    notifyListeners();
    unawaited(_speak(generation));
  }

  bool _current(int generation) =>
      generation == _generation && playing && document != null;

  Future<void> _speak(int generation) async {
    if (!_current(generation)) return;
    final d = document!;
    try {
      await speech.speak(
        d.segments[d.currentIndex].text,
        language: d.language,
        voiceId: d.voiceId,
        speed: d.speed,
        onStarted: () {
          if (_current(generation)) _startedAt = _now();
        },
      );
      await _command(() async {
        if (!_current(generation)) return;
        _captureTime();
        _startedAt = null;
        if (d.currentIndex + 1 >= d.segments.length) {
          playing = false;
          _heartbeat?.cancel();
          document = document!.copyWith(completed: true);
          await _save();
          await library.addHistory(d.id, 'Finished');
          notifyListeners();
        } else {
          document = document!.copyWith(currentIndex: d.currentIndex + 1);
          await _save();
          notifyListeners();
          unawaited(_speak(generation));
        }
      });
    } catch (e) {
      await _command(() async {
        if (!_current(generation)) return;
        _captureTime();
        _startedAt = null;
        playing = false;
        _generation++;
        _heartbeat?.cancel();
        error = 'Speech stopped: $e';
        try {
          await speech.stop();
          await _save();
        } catch (_) {}
        notifyListeners();
      });
    }
  }

  void _captureTime() {
    final start = _startedAt;
    if (start == null || document == null) return;
    final delta = (_now() - start).inMilliseconds;
    document = document!.copyWith(
      listenedMs: document!.listenedMs + (delta > 0 ? delta : 0),
    );
    _startedAt = playing ? _now() : null;
  }

  Future<void> _save() async {
    if (document != null) await library.saveProgress(document!);
  }

  Future<void> checkpoint() => _command(() async {
    _captureTime();
    await _save();
  });
  Future<void> _halt({bool notify = true}) async {
    _generation++;
    _captureTime();
    _startedAt = null;
    playing = false;
    previewing = false;
    _heartbeat?.cancel();
    try {
      await speech.stop();
    } finally {
      await _save();
    }
    if (notify) notifyListeners();
  }

  /// Pauses at a resumable sentence boundary; no paused wall time is counted.
  Future<void> pause() => _command(() async {
    final wasPlaying = playing;
    await _halt();
    if (wasPlaying && document != null) {
      await library.addHistory(document!.id, 'Paused');
    }
  });
  Future<void> stop() => pause();

  Future<void> seek(int index) => _command(() async {
    if (document == null) return;
    final resume = playing;
    await _halt();
    document = document!.copyWith(
      currentIndex: index.clamp(0, document!.segments.length - 1),
      completed: false,
    );
    await _save();
    await library.addHistory(
      document!.id,
      'Jumped to part ${document!.currentIndex + 1}',
    );
    notifyListeners();
    if (resume) _start();
  });
  Future<void> next() => seek((document?.currentIndex ?? 0) + 1);
  Future<void> previous() => seek((document?.currentIndex ?? 0) - 1);

  Future<void> setVoiceAndSpeed(String voiceId, double speed) =>
      _command(() async {
        if (document == null) return;
        if (!speed.isFinite || speed < .5 || speed > 2) {
          throw ArgumentError('Speed must be between 0.5 and 2');
        }
        final resume = playing;
        await _halt();
        document = document!.copyWith(voiceId: voiceId, speed: speed);
        await _save();
        notifyListeners();
        if (resume) _start();
      });

  Future<void> previewVoice(String voiceId, double speed) => _command(() async {
    final d = document;
    if (d == null) return;
    if (!speed.isFinite || speed < .5 || speed > 2) {
      throw ArgumentError('Speed must be between 0.5 and 2');
    }
    await _halt(notify: false);
    previewError = null;
    previewing = true;
    final generation = ++_generation;
    notifyListeners();
    unawaited(_preview(generation, d.language, voiceId, speed));
  });

  Future<void> _preview(
    int generation,
    String language,
    String voiceId,
    double speed,
  ) async {
    Object? failure;
    try {
      await speech.speak(
        language.startsWith('ru')
            ? 'Привет! Это Readora. Выберите голос, с которым приятно слушать любимую книгу.'
            : 'Welcome to Readora. Choose a voice you enjoy, and settle into your next good book.',
        language: language,
        voiceId: voiceId,
        speed: speed,
        onStarted: () {},
      );
    } catch (error) {
      failure = error;
    }
    await _command(() async {
      if (generation != _generation || !previewing) return;
      previewing = false;
      if (failure != null) {
        previewError = 'Could not preview this voice: $failure';
        try {
          await speech.stop();
        } catch (_) {}
      }
      notifyListeners();
    });
  }

  Future<void> stopPreview() => _command(() async {
    if (previewing) await _halt();
  });

  Future<void> closeDocument() => _command(() async {
    await _halt();
    document = null;
    error = null;
    previewError = null;
    notifyListeners();
  });
  Future<void> shutdown() => _command(_halt);
  @override
  void dispose() {
    _heartbeat?.cancel();
    super.dispose();
  }
}
