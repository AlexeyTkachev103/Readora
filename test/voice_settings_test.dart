import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/playback_controller.dart';
import 'package:readora/domain/document.dart';
import 'package:readora/domain/speech_engine.dart';
import 'package:readora/presentation/reader.dart';
import 'app_test.dart';

class VoiceTestSpeech extends SilentSpeech {
  List<SpeechVoice> available = [
    const SpeechVoice(id: 'basic', name: 'Basic voice', language: 'en-US'),
    const SpeechVoice(
      id: 'enhanced',
      name: 'Clear voice',
      language: 'en-US',
      quality: VoiceQuality.enhanced,
    ),
  ];
  String? lastVoice;
  @override
  Future<List<SpeechVoice>> voices() async => available;
  @override
  Future<void> speak(
    String text, {
    required String language,
    required String voiceId,
    required double speed,
    required void Function() onStarted,
  }) {
    lastVoice = voiceId;
    return super.speak(
      text,
      language: language,
      voiceId: voiceId,
      speed: speed,
      onStarted: onStarted,
    );
  }
}

void main() {
  late MemoryLibrary library;
  late VoiceTestSpeech speech;
  late PlaybackController player;
  Future<void> prepare() async {
    library = MemoryLibrary();
    speech = VoiceTestSpeech();
    player = PlaybackController(library: library, speech: speech);
    final d = ReadDocument(
      id: 'book',
      title: 'Book',
      source: 'First. Second.',
      language: 'en-US',
      segments: const [SpeechSegment('First.'), SpeechSegment('Second.')],
      createdAt: DateTime.utc(2026),
      currentIndex: 1,
    );
    await library.insert(d);
    await player.open(d);
  }

  Future<void> open(WidgetTester tester, {String voiceId = ''}) async {
    await prepare();
    if (voiceId.isNotEmpty) await player.setVoiceAndSpeed(voiceId, 1);
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(player.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: Builder(
          builder: (context) => CupertinoPageScaffold(
            child: Center(
              child: CupertinoButton(
                onPressed: () => Navigator.push(
                  context,
                  CupertinoPageRoute<void>(
                    builder: (_) => VoiceSettingsPage(player: player),
                  ),
                ),
                child: const Text('Open voices'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open voices'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'quality choice can be previewed, stopped and applied without losing the reading position',
    (tester) async {
      await open(tester);
      expect(find.text('Automatic · best available'), findsOneWidget);
      expect(find.textContaining('Enhanced'), findsWidgets);
      await tester.scrollUntilVisible(
        find.byKey(const Key('voiceOption_enhanced')),
        250,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voiceOption_enhanced')));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voicePreview')));
      await tester.pumpAndSettle();
      expect(speech.lastVoice, 'enhanced');
      expect(player.previewing, isTrue);
      expect(library.docs['book']!.voiceId, '');
      expect(library.docs['book']!.currentIndex, 1);
      await tester.tap(find.byKey(const Key('voicePreview')));
      await tester.pumpAndSettle();
      expect(player.previewing, isFalse);
      await tester.tap(find.byKey(const Key('voiceApply')));
      await tester.pumpAndSettle();
      expect(library.docs['book']!.voiceId, 'enhanced');
      expect(library.docs['book']!.currentIndex, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'download help and returning from Settings refresh the catalogue; leaving stops preview',
    (tester) async {
      await open(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('voiceDownloadHelp')),
        200,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voiceDownloadHelp')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Read & Speak'), findsWidgets);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      speech.available = [
        ...speech.available,
        const SpeechVoice(
          id: 'premium',
          name: 'New downloaded voice',
          language: 'en-US',
          quality: VoiceQuality.premium,
        ),
      ];
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('voiceOption_premium')),
        200,
      );
      expect(find.text('New downloaded voice'), findsWidgets);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voicePreview')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(player.previewing, isFalse);
      expect(library.docs['book']!.voiceId, '');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'an unavailable saved voice can be repaired by selecting Automatic',
    (tester) async {
      await open(tester, voiceId: 'removed');
      expect(
        tester
            .widget<CupertinoButton>(find.byKey(const Key('voiceApply')))
            .onPressed,
        isNull,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('voiceOption_')),
        150,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voiceOption_')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('voiceApply')));
      await tester.pumpAndSettle();
      expect(library.docs['book']!.voiceId, '');
      expect(library.docs['book']!.currentIndex, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
