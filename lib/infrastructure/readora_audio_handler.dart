import 'package:audio_service/audio_service.dart';
import '../application/playback_controller.dart';

class ReadoraAudioHandler extends BaseAudioHandler {
  ReadoraAudioHandler(this.player) {
    player.addListener(_publish);
    _publish();
  }
  final PlaybackController player;
  void _publish() {
    final d = player.document;
    mediaItem.add(
      d == null
          ? null
          : MediaItem(
              id: d.id,
              title: player.previewing ? 'Voice preview' : d.title,
              album: 'Readora',
              artist: player.previewing
                  ? 'Voice & pace'
                  : 'Part ${d.currentIndex + 1} of ${d.segments.length}',
            ),
    );
    playbackState.add(
      PlaybackState(
        controls: d == null
            ? []
            : player.previewing
            ? [MediaControl.stop]
            : [
                MediaControl.skipToPrevious,
                player.playing ? MediaControl.pause : MediaControl.play,
                MediaControl.skipToNext,
                MediaControl.stop,
              ],
        processingState: d == null
            ? AudioProcessingState.idle
            : player.previewing
            ? AudioProcessingState.ready
            : player.error != null
            ? AudioProcessingState.error
            : d.completed
            ? AudioProcessingState.completed
            : AudioProcessingState.ready,
        playing: player.audioActive,
        speed: d?.speed ?? 1,
        errorMessage: player.previewing ? null : player.error,
      ),
    );
  }

  @override
  Future<void> play() => player.play();
  @override
  Future<void> pause() => player.pause();
  @override
  Future<void> stop() => player.stop();
  @override
  Future<void> skipToNext() => player.next();
  @override
  Future<void> skipToPrevious() => player.previous();
  @override
  Future<void> setSpeed(double speed) =>
      player.setVoiceAndSpeed(player.document?.voiceId ?? '', speed);
}
