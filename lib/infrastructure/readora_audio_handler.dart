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
              title: d.title,
              album: 'Readora',
              artist: 'Part ${d.currentIndex + 1} of ${d.segments.length}',
            ),
    );
    playbackState.add(
      PlaybackState(
        controls: d == null
            ? []
            : [
                MediaControl.skipToPrevious,
                player.playing ? MediaControl.pause : MediaControl.play,
                MediaControl.skipToNext,
                MediaControl.stop,
              ],
        processingState: d == null
            ? AudioProcessingState.idle
            : player.error != null
            ? AudioProcessingState.error
            : d.completed
            ? AudioProcessingState.completed
            : AudioProcessingState.ready,
        playing: player.playing,
        speed: d?.speed ?? 1,
        errorMessage: player.error,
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
