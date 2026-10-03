import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/appearance_controller.dart';
import 'package:readora/application/playback_controller.dart';
import 'package:readora/domain/appearance_store.dart';
import 'package:readora/infrastructure/sqlite_library.dart';
import 'package:readora/presentation/app.dart';
import 'package:readora/presentation/shared.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'app_test.dart';

void main() {
  test(
    'appearance survives reopening and upgrading a version 1 database',
    () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp(
        'readora-settings-test',
      );
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/library.sqlite';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE preserved (id TEXT PRIMARY KEY)');
            await db.insert('preserved', {'id': 'existing reading data'});
          },
        ),
      );
      await old.close();
      var library = await SqliteLibrary.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      expect(await library.readAppearance(), AppAppearance.system);
      await library.writeAppearance(AppAppearance.dark);
      await library.close();
      library = await SqliteLibrary.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      expect(await library.readAppearance(), AppAppearance.dark);
      await library.close();
      final raw = await databaseFactoryFfi.openDatabase(path);
      expect(
        (await raw.query('preserved')).single['id'],
        'existing reading data',
      );
      await raw.close();
    },
  );

  testWidgets(
    'appearance switches the current route and follows system when selected',
    (tester) async {
      final library = MemoryLibrary();
      final player = PlaybackController(
        library: library,
        speech: SilentSpeech(),
      );
      final store = MemoryAppearanceStore();
      final appearance = AppearanceController(store: store);
      addTearDown(player.dispose);
      addTearDown(appearance.dispose);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(
        ReadoraApp(
          library: library,
          player: player,
          versionLabel: 'test',
          appearance: appearance,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      var context = tester.element(find.text('Appearance'));
      expect(CupertinoTheme.brightnessOf(context), Brightness.dark);
      expect(accent.resolveFrom(context).toARGB32(), 0xFF83D3C5);
      expect(
        secondaryStyle(context).color,
        CupertinoColors.secondaryLabel.resolveFrom(context),
      );
      expect(store.value, AppAppearance.dark);
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(CupertinoTheme.brightnessOf(context), Brightness.light);
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      context = tester.element(find.text('Appearance'));
      expect(CupertinoTheme.brightnessOf(context), Brightness.dark);
      expect(store.value, AppAppearance.system);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
