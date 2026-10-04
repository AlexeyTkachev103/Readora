enum VoiceQuality { standard, enhanced, premium }

class SpeechVoice {
  const SpeechVoice({
    required this.id,
    required this.name,
    required this.language,
    this.quality = VoiceQuality.standard,
  });
  final String id, name, language;
  final VoiceQuality quality;
}

abstract interface class SpeechEngine {
  Future<List<SpeechVoice>> voices();
  Future<void> speak(
    String text, {
    required String language,
    required String voiceId,
    required double speed,
    required void Function() onStarted,
  });
  Future<void> stop();
}
