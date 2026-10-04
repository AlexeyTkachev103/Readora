import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'application/playback_controller.dart';
import 'application/appearance_controller.dart';
import 'infrastructure/ios_speech_engine.dart';
import 'infrastructure/readora_audio_handler.dart';
import 'infrastructure/sqlite_library.dart';
import 'presentation/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

class _Bootstrap extends StatefulWidget {
  const _Bootstrap();
  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  Widget? _app;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final library = await SqliteLibrary.open();
      final appearance = AppearanceController(
        store: library,
        initial: await library.readAppearance(),
      );
      final session = await AudioSession.instance;
      final speech = IosSpeechEngine(
        FlutterTts(),
        activate: () => session.setActive(true),
      );
      await speech.initialize();
      final player = PlaybackController(library: library, speech: speech);
      await AudioService.init(
        builder: () => ReadoraAudioHandler(player),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'app.vestitsky.readora.audio',
          androidNotificationChannelName: 'Readora',
        ),
      );
      await session.configure(const AudioSessionConfiguration.speech());
      session.interruptionEventStream.listen((event) {
        if (event.begin) unawaited(player.pause().catchError((Object _) {}));
      });
      session.becomingNoisyEventStream.listen((_) {
        unawaited(player.pause().catchError((Object _) {}));
      });
      var active = false;
      player.addListener(() {
        if (active && !player.audioActive) {
          unawaited(session.setActive(false).catchError((Object _) => false));
        }
        active = player.audioActive;
      });
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(
          () => _app = ReadoraApp(
            library: library,
            appearance: appearance,
            player: player,
            versionLabel: '${info.version} (${info.buildNumber})',
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Readora could not start.\n$e');
    }
  }

  @override
  Widget build(BuildContext context) =>
      _app ??
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: _error == null
                    ? const CupertinoActivityIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 20),
                          CupertinoButton.filled(
                            onPressed: _load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      );
}
