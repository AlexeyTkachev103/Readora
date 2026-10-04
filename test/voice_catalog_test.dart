import 'package:flutter_test/flutter_test.dart';
import 'package:readora/domain/speech_engine.dart';
import 'package:readora/domain/voice_catalog.dart';

void main() {
  const basic = SpeechVoice(id: 'basic', name: 'Basic', language: 'en-US');
  const enhanced = SpeechVoice(
    id: 'enhanced',
    name: 'Enhanced',
    language: 'en-US',
    quality: VoiceQuality.enhanced,
  );
  const premium = SpeechVoice(
    id: 'premium',
    name: 'Premium',
    language: 'en-GB',
    quality: VoiceQuality.premium,
  );
  const russian = SpeechVoice(
    id: 'ru',
    name: 'Russian',
    language: 'ru-RU',
    quality: VoiceQuality.premium,
  );
  test(
    'automatic prefers quality, then exact locale, with deterministic ties',
    () {
      final voices = [basic, enhanced, premium, russian];
      expect(VoiceCatalog.automatic(voices, 'en-US')!.id, 'premium');
      expect(VoiceCatalog.automatic(voices, 'ru-RU')!.id, 'ru');
      const local = SpeechVoice(
        id: 'local',
        name: 'Local',
        language: 'en_US',
        quality: VoiceQuality.premium,
      );
      expect(
        VoiceCatalog.ranked([...voices, local], 'en-US').map((v) => v.id),
        ['local', 'premium', 'enhanced', 'basic'],
      );
    },
  );
  test(
    'automatic leaves basic-only selection to iOS and does not cross languages',
    () {
      expect(VoiceCatalog.automatic([basic, russian], 'en-US'), isNull);
      expect(VoiceCatalog.ranked([basic, russian], 'en-US'), [basic]);
      expect(VoiceCatalog.ranked([basic, russian], 'de-DE'), isEmpty);
      expect(VoiceCatalog.automatic([], 'ru-RU'), isNull);
    },
  );
}
