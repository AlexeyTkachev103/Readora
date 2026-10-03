import 'package:flutter/cupertino.dart';
import '../application/appearance_controller.dart';
import '../domain/appearance_store.dart';
import 'shared.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.appearance,
    required this.versionLabel,
  });
  final AppearanceController appearance;
  final String versionLabel;

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: const CupertinoNavigationBar(middle: Text('Settings')),
    child: SafeArea(
      child: ListenableBuilder(
        listenable: appearance,
        builder: (context, _) => ListView(
          children: [
            CupertinoListSection.insetGrouped(
              header: const Text('Appearance'),
              footer: const Text(
                'System follows your iPhone’s appearance. Your choice is saved on this device.',
              ),
              children: [
                for (final mode in AppAppearance.values)
                  CupertinoListTile(
                    title: Text(switch (mode) {
                      AppAppearance.system => 'System',
                      AppAppearance.light => 'Light',
                      AppAppearance.dark => 'Dark',
                    }),
                    leading: Icon(switch (mode) {
                      AppAppearance.system =>
                        CupertinoIcons.circle_lefthalf_fill,
                      AppAppearance.light => CupertinoIcons.sun_max,
                      AppAppearance.dark => CupertinoIcons.moon,
                    }),
                    trailing: appearance.value == mode
                        ? const Icon(
                            CupertinoIcons.check_mark,
                            semanticLabel: 'Selected',
                          )
                        : null,
                    onTap: appearance.saving
                        ? null
                        : () => guarded(
                            context,
                            () => appearance.setAppearance(mode),
                          ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('READORA $versionLabel', style: eyebrowStyle(context)),
                  const SizedBox(height: 16),
                  Text(
                    'Your library stays on this iPhone. English and Russian use system voices. Download voices in iPhone Settings before listening offline.',
                    style: secondaryStyle(context),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Pause and resume return to the beginning of the current text segment.',
                    style: secondaryStyle(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
