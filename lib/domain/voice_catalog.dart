import 'speech_engine.dart';

class VoiceCatalog {
  static String normalize(String locale) =>
      locale.replaceAll('_', '-').toLowerCase();
  static bool matchesLanguage(SpeechVoice voice, String language) =>
      normalize(voice.language).split('-').first ==
      normalize(language).split('-').first;

  static List<SpeechVoice> ranked(
    Iterable<SpeechVoice> voices,
    String language,
  ) {
    final result = voices
        .where((voice) => matchesLanguage(voice, language))
        .toList();
    result.sort((a, b) {
      final quality = b.quality.index.compareTo(a.quality.index);
      if (quality != 0) return quality;
      final aLocal = normalize(a.language) == normalize(language);
      final bLocal = normalize(b.language) == normalize(language);
      if (aLocal != bLocal) return aLocal ? -1 : 1;
      final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return name == 0 ? a.id.compareTo(b.id) : name;
    });
    return result;
  }

  /// With only basic voices, retain iOS's default instead of picking a novelty voice.
  static SpeechVoice? automatic(
    Iterable<SpeechVoice> voices,
    String language,
  ) => ranked(
    voices,
    language,
  ).where((voice) => voice.quality != VoiceQuality.standard).firstOrNull;
}
