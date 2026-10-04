import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/playback_controller.dart';
import 'package:readora/domain/document.dart';
import 'package:readora/presentation/reader.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'app_test.dart';

void main() {
  late PlaybackController player;
  late SilentSpeech speech;
  late List<SpeechSegment> segments;

  Future<void> open(WidgetTester tester, {List<SpeechSegment>? content}) async {
    tester.view.physicalSize = const Size(393, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final library = MemoryLibrary();
    speech = SilentSpeech();
    player = PlaybackController(library: library, speech: speech);
    segments = content ?? List.generate(40, (i) => SpeechSegment('Line $i.'));
    final book = ReadDocument(
      id: 'book',
      title: 'Book',
      source: '',
      language: 'en-US',
      segments: segments,
      createdAt: DateTime.utc(2026),
    );
    await library.insert(book);
    await player.open(book);
    addTearDown(player.dispose);
    await tester.pumpWidget(
      CupertinoApp(
        home: ReaderPage(player: player, library: library),
      ),
    );
    await tester.pumpAndSettle();
  }

  Rect viewport(WidgetTester tester) =>
      tester.getRect(find.byType(ScrollablePositionedList));
  Rect sentence(WidgetTester tester, int index) => tester.getRect(
    find.ancestor(
      of: find.text(segments[index].text),
      matching: find.byType(CupertinoButton),
    ),
  );

  Future<void> finishSentence(WidgetTester tester) async {
    final pending = speech.pending!;
    speech.pending = null;
    pending.complete();
    await tester.pumpAndSettle();
  }

  testWidgets('spoken sentences already visible do not move the page', (
    tester,
  ) async {
    await open(tester);
    await player.play();
    await tester.pumpAndSettle();
    final original = sentence(tester, 0).top;
    for (var i = 1; i <= 3; i++) {
      expect(sentence(tester, i).bottom, lessThan(viewport(tester).bottom));
      await finishSentence(tester);
      expect(player.document!.currentIndex, i);
      expect(
        sentence(tester, 0).top,
        closeTo(original, .5),
        reason: 'Moving the highlight to visible sentence $i must not scroll.',
      );
    }
    await player.pause();
  });

  testWidgets(
    'playback reveals clipped sentences then stays still until the next edge',
    (tester) async {
      await open(tester);
      await player.play();
      await tester.pumpAndSettle();
      var scrolls = 0;
      var stationary = 0;
      for (var i = 1; i <= 18; i++) {
        final before = sentence(tester, i);
        final bounds = viewport(tester);
        final visible =
            before.top >= bounds.top && before.bottom <= bounds.bottom;
        await finishSentence(tester);
        final after = sentence(tester, i);
        expect(after.top, greaterThanOrEqualTo(bounds.top));
        expect(after.bottom, lessThanOrEqualTo(bounds.bottom));
        if (visible) {
          stationary++;
          expect(after.top, closeTo(before.top, .5));
        } else {
          scrolls++;
          expect(after.top, lessThan(before.top));
        }
      }
      expect(scrolls, greaterThan(1));
      expect(stationary, greaterThan(scrolls));
      await player.pause();
    },
  );

  testWidgets(
    'manual next, previous and distant jumps keep the chosen sentence visible',
    (tester) async {
      await open(tester);
      final original = sentence(tester, 0).top;
      await tester.tap(find.byIcon(CupertinoIcons.forward_end_fill));
      await tester.pumpAndSettle();
      expect(player.document!.currentIndex, 1);
      expect(sentence(tester, 0).top, closeTo(original, .5));
      await tester.tap(find.byIcon(CupertinoIcons.backward_end_fill));
      await tester.pumpAndSettle();
      expect(player.document!.currentIndex, 0);
      expect(sentence(tester, 0).top, closeTo(original, .5));
      for (final index in [30, 2]) {
        await player.seek(index);
        await tester.pumpAndSettle();
        final bounds = viewport(tester);
        expect(sentence(tester, index).top, greaterThanOrEqualTo(bounds.top));
        expect(
          sentence(tester, index).bottom,
          lessThanOrEqualTo(bounds.bottom),
        );
      }
    },
  );

  testWidgets(
    'rapid jumps settle on the latest sentence without stale scrolling',
    (tester) async {
      await open(tester);
      await player.seek(30);
      await player.seek(20);
      await player.seek(1);
      await tester.pumpAndSettle();
      final bounds = viewport(tester);
      expect(player.document!.currentIndex, 1);
      expect(sentence(tester, 1).top, greaterThanOrEqualTo(bounds.top));
      expect(sentence(tester, 1).bottom, lessThanOrEqualTo(bounds.bottom));
      await player.seek(30);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await player.seek(10);
      await tester.pumpAndSettle();
      expect(sentence(tester, 10).top, greaterThanOrEqualTo(bounds.top));
      expect(sentence(tester, 10).bottom, lessThanOrEqualTo(bounds.bottom));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a sentence that nearly fills the viewport remains fully readable',
    (tester) async {
      await open(
        tester,
        content: [
          const SpeechSegment('First.'),
          SpeechSegment(List.generate(11, (i) => 'Row $i.').join('\n')),
          const SpeechSegment('Last.'),
        ],
      );
      final bounds = viewport(tester);
      expect(sentence(tester, 1).height, lessThan(bounds.height));
      expect(sentence(tester, 1).height, greaterThan(bounds.height * .85));
      await player.play();
      await tester.pumpAndSettle();
      await finishSentence(tester);
      expect(sentence(tester, 1).top, greaterThanOrEqualTo(bounds.top));
      expect(sentence(tester, 1).bottom, lessThanOrEqualTo(bounds.bottom));
      await player.pause();
    },
  );

  testWidgets(
    'a sentence taller than the viewport is revealed from its beginning',
    (tester) async {
      await open(
        tester,
        content: [
          const SpeechSegment('First.'),
          SpeechSegment(List.filled(45, 'long text').join(' ')),
          const SpeechSegment('Last.'),
        ],
      );
      await player.play();
      await tester.pumpAndSettle();
      await finishSentence(tester);
      final bounds = viewport(tester);
      expect(sentence(tester, 1).height, greaterThan(bounds.height));
      expect(sentence(tester, 1).top, greaterThanOrEqualTo(bounds.top));
      expect(
        sentence(tester, 1).top,
        lessThan(bounds.top + bounds.height * .25),
      );
      await finishSentence(tester);
      expect(sentence(tester, 2).top, greaterThanOrEqualTo(bounds.top));
      expect(sentence(tester, 2).bottom, lessThanOrEqualTo(bounds.bottom));
      await player.pause();
    },
  );
}
