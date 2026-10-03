import 'package:flutter/cupertino.dart';

const accent = Color(0xFF28756C);
const ink = CupertinoDynamicColor.withBrightness(
  color: Color(0xFF203B3C),
  darkColor: Color(0xFFF2F1EB),
);
const canvas = CupertinoDynamicColor.withBrightness(
  color: Color(0xFFF6F4EF),
  darkColor: Color(0xFF151D1D),
);
const muted = CupertinoColors.systemGrey;
const secondary = TextStyle(
  fontSize: 15,
  height: 1.5,
  color: CupertinoColors.secondaryLabel,
);
const eyebrow = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w600,
  letterSpacing: 1.6,
  color: muted,
);
BoxDecoration cardDecoration(BuildContext context) => BoxDecoration(
  color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
  borderRadius: BorderRadius.circular(20),
);

class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, required this.value});
  final double value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Reading progress',
    value: '${(value * 100).round()} percent',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        height: 4,
        color: accent.withValues(alpha: .12),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0, 1),
          child: Container(color: accent),
        ),
      ),
    ),
  );
}

Future<void> guarded(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (e) {
    if (!context.mounted) return;
    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Something needs attention'),
        content: Text(e.toString()),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ??
    false;
