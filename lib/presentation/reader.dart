import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../application/playback_controller.dart';
import '../domain/document.dart';
import '../domain/library_repository.dart';
import '../domain/speech_engine.dart';
import 'shared.dart';

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.player, required this.library});
  final PlaybackController player;
  final LibraryRepository library;
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  final _scroll = ItemScrollController();
  int _lastIndex = 0;
  @override
  void initState() {
    super.initState();
    _lastIndex = widget.player.document!.currentIndex;
    widget.player.addListener(_changed);
  }

  @override
  void dispose() {
    widget.player.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final d = widget.player.document;
    if (!mounted || d == null) return;
    setState(() {});
    if (d.currentIndex != _lastIndex) {
      _lastIndex = d.currentIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.isAttached) {
          _scroll.scrollTo(
            index: d.currentIndex,
            duration: const Duration(milliseconds: 250),
            alignment: .15,
          );
        }
      });
    }
  }

  Future<void> _bookmark() async {
    final d = widget.player.document!;
    final index = d.currentIndex;
    final label = TextEditingController(text: 'Part ${index + 1}');
    final value = await showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Keep this moment'),
        content: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: CupertinoTextField(
            key: const Key('bookmarkLabel'),
            controller: label,
            placeholder: 'Bookmark name',
            maxLength: 100,
            autofocus: true,
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, label.text.trim()),
            child: const Text('Save bookmark'),
          ),
        ],
      ),
    );
    // The dialog route retains its text field during the closing animation.
    if (value != null && mounted) {
      await guarded(
        context,
        () => widget.library.addBookmark(
          d.id,
          index,
          value.isEmpty ? 'Part ${index + 1}' : value,
        ),
      );
    }
  }

  Future<void> _menu() async {
    final choice = await showCupertinoModalPopup<String>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, 'saved'),
            child: const Text('Bookmarks & history'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: const Text('Move to trash'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'saved') {
      await Navigator.push(
        context,
        CupertinoPageRoute<void>(
          builder: (_) =>
              SavedPlacesPage(player: widget.player, library: widget.library),
        ),
      );
    }
    if (!mounted) return;
    if (choice == 'delete') {
      await guarded(context, () async {
        final id = widget.player.document!.id;
        await widget.player.closeDocument();
        await widget.library.setDeleted(id, true);
        if (mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> _jump() async {
    final d = widget.player.document!;
    final input = TextEditingController(text: '${d.currentIndex + 1}');
    final value = await showCupertinoDialog<int>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text('Go to part (1–${d.segments.length})'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: input,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofocus: true,
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, int.tryParse(input.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    if (value != null && mounted) {
      await guarded(context, () => widget.player.seek(value - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final d = p.document;
    if (d == null) return const CupertinoPageScaffold(child: SizedBox());
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        previousPageTitle: 'Library',
        middle: const Text('Now reading'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _menu,
          child: const Icon(
            CupertinoIcons.ellipsis_circle,
            semanticLabel: 'Document actions',
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.6,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${d.language.startsWith('ru') ? 'Russian' : 'English'} · '
                          '${d.completed ? 'Finished' : '${(d.progress * 100).round()}% read'}',
                          style: secondaryStyle(context).copyWith(fontSize: 13),
                        ),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: _jump,
                        child: Text(
                          '${d.currentIndex + 1} / ${d.segments.length}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  ProgressLine(value: d.progress),
                ],
              ),
            ),
            Expanded(
              child: ScrollablePositionedList.builder(
                itemScrollController: _scroll,
                initialScrollIndex: d.currentIndex,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: d.segments.length,
                itemBuilder: (ctx, i) {
                  final segment = d.segments[i];
                  final current = i == d.currentIndex;
                  return Semantics(
                    selected: current,
                    button: true,
                    label: 'Part ${i + 1}',
                    child: CupertinoButton(
                      padding: EdgeInsets.zero,
                      onPressed: () => guarded(context, () => p.seek(i)),
                      child: Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: current
                              ? accent
                                    .resolveFrom(context)
                                    .withValues(alpha: .11)
                              : null,
                          borderRadius: BorderRadius.circular(14),
                          border: Border(
                            left: BorderSide(
                              color: current
                                  ? accent.resolveFrom(context)
                                  : const Color(0x00000000),
                              width: 3,
                            ),
                          ),
                        ),
                        child: Text(
                          '${segment.kind == SegmentKind.listItem ? '• ' : ''}${segment.text}',
                          style: TextStyle(
                            color: CupertinoColors.label.resolveFrom(context),
                            fontSize: segment.kind == SegmentKind.heading
                                ? 23
                                : 18,
                            height: 1.6,
                            fontWeight: segment.kind == SegmentKind.heading
                                ? FontWeight.w600
                                : FontWeight.w400,
                            fontStyle: segment.kind == SegmentKind.quote
                                ? FontStyle.italic
                                : FontStyle.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
              decoration: BoxDecoration(
                color: CupertinoColors.secondarySystemGroupedBackground
                    .resolveFrom(context),
                border: Border(
                  top: BorderSide(
                    color: CupertinoColors.separator.resolveFrom(context),
                    width: .5,
                  ),
                ),
              ),
              child: Column(
                children: [
                  if (p.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        p.error!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: CupertinoColors.systemRed,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      CupertinoButton(
                        onPressed: d.currentIndex > 0
                            ? () => guarded(context, p.previous)
                            : null,
                        child: const Icon(
                          CupertinoIcons.backward_end_fill,
                          size: 24,
                          semanticLabel: 'Previous part',
                        ),
                      ),
                      CupertinoButton(
                        onPressed: () => guarded(context, p.stop),
                        child: const Icon(
                          CupertinoIcons.stop_fill,
                          size: 22,
                          semanticLabel: 'Stop',
                        ),
                      ),
                      CupertinoButton.filled(
                        key: const Key('playPause'),
                        padding: const EdgeInsets.all(17),
                        borderRadius: BorderRadius.circular(40),
                        onPressed: () =>
                            guarded(context, p.playing ? p.pause : p.play),
                        child: Icon(
                          p.playing
                              ? CupertinoIcons.pause_fill
                              : CupertinoIcons.play_fill,
                          size: 28,
                          semanticLabel: p.playing ? 'Pause' : 'Play',
                        ),
                      ),
                      CupertinoButton(
                        onPressed: d.currentIndex < d.segments.length - 1
                            ? () => guarded(context, p.next)
                            : null,
                        child: const Icon(
                          CupertinoIcons.forward_end_fill,
                          size: 24,
                          semanticLabel: 'Next part',
                        ),
                      ),
                      CupertinoButton(
                        key: const Key('addBookmark'),
                        onPressed: _bookmark,
                        child: const Icon(
                          CupertinoIcons.bookmark,
                          size: 24,
                          semanticLabel: 'Add bookmark',
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          CupertinoPageRoute<void>(
                            builder: (_) => VoiceSettingsPage(player: p),
                          ),
                        ),
                        child: Text(
                          'Voice · ${d.speed.toStringAsFixed(2)}×',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      Text(
                        '${Duration(milliseconds: d.listenedMs).inMinutes} min listened',
                        style: secondaryStyle(context).copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VoiceSettingsPage extends StatefulWidget {
  const VoiceSettingsPage({super.key, required this.player});
  final PlaybackController player;
  @override
  State<VoiceSettingsPage> createState() => _VoiceSettingsPageState();
}

class _VoiceSettingsPageState extends State<VoiceSettingsPage> {
  List<SpeechVoice>? _voices;
  String? _error;
  late String _voice;
  late double _speed;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    _voice = widget.player.document!.voiceId;
    _speed = widget.player.document!.speed;
    _load();
  }

  Future<void> _load() async {
    try {
      final language = widget.player.document!.language.substring(0, 2);
      final voices = (await widget.player.speech.voices())
          .where((v) => v.language.startsWith(language))
          .toList();
      if (mounted) setState(() => _voices = voices);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await guarded(context, () async {
      await widget.player.setVoiceAndSpeed(_voice, _speed);
      if (mounted) Navigator.pop(context);
    });
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: CupertinoNavigationBar(
      middle: const Text('Voice & pace'),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _saving ? null : _save,
        child: _saving
            ? const CupertinoActivityIndicator()
            : const Text('Apply'),
      ),
    ),
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('A PACE THAT FEELS LIKE YOU', style: eyebrowStyle(context)),
          const SizedBox(height: 16),
          Text(
            '${_speed.toStringAsFixed(2)}×',
            style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w600),
          ),
          CupertinoSlider(
            value: _speed,
            min: .5,
            max: 2,
            divisions: 30,
            onChanged: (v) => setState(() => _speed = v),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [Text('Slower'), Text('Faster')],
          ),
          const SizedBox(height: 28),
          Text('VOICE', style: eyebrowStyle(context)),
          const SizedBox(height: 12),
          _voiceRow('', 'System default'),
          if (_voices == null && _error == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: CupertinoActivityIndicator(),
            ),
          if (_error != null) Text(_error!, style: secondaryStyle(context)),
          for (final v in _voices ?? <SpeechVoice>[])
            _voiceRow(v.id, '${v.name} · ${v.language}'),
          const SizedBox(height: 20),
          Text(
            'Voices are provided by iOS. More voices can be downloaded in iPhone Accessibility settings. '
            'Changes apply to this document and restart its current part.',
            style: secondaryStyle(context),
          ),
        ],
      ),
    ),
  );
  Widget _voiceRow(String id, String title) => CupertinoButton(
    padding: EdgeInsets.zero,
    onPressed: () => setState(() => _voice = id),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: CupertinoColors.separator.resolveFrom(context),
            width: .5,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: CupertinoColors.label.resolveFrom(context),
              ),
            ),
          ),
          if (_voice == id) const Icon(CupertinoIcons.check_mark, size: 20),
        ],
      ),
    ),
  );
}

class SavedPlacesPage extends StatefulWidget {
  const SavedPlacesPage({
    super.key,
    required this.player,
    required this.library,
  });
  final PlaybackController player;
  final LibraryRepository library;
  @override
  State<SavedPlacesPage> createState() => _SavedPlacesPageState();
}

class _SavedPlacesPageState extends State<SavedPlacesPage> {
  List<Bookmark>? _bookmarks;
  List<HistoryEntry> _history = [];
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = widget.player.document!.id;
      final bookmarks = await widget.library.bookmarks(id);
      final history = await widget.library.history(id);
      if (mounted) {
        setState(() {
          _bookmarks = bookmarks;
          _history = history;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: const CupertinoNavigationBar(middle: Text('Saved places')),
    child: SafeArea(
      child: _error != null
          ? Center(child: Text(_error!))
          : _bookmarks == null
          ? const Center(child: CupertinoActivityIndicator())
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('BOOKMARKS', style: eyebrowStyle(context)),
                const SizedBox(height: 12),
                if (_bookmarks!.isEmpty)
                  Text(
                    'Tap the bookmark in the reader to keep a place.',
                    style: secondaryStyle(context),
                  ),
                for (final b in _bookmarks!)
                  Row(
                    children: [
                      Expanded(
                        child: CupertinoButton(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          onPressed: () => guarded(context, () async {
                            await widget.player.seek(b.segmentIndex);
                            if (context.mounted) Navigator.pop(context);
                          }),
                          child: Text(b.label),
                        ),
                      ),
                      CupertinoButton(
                        onPressed: () => guarded(context, () async {
                          await widget.library.removeBookmark(b.id);
                          await _load();
                        }),
                        child: const Icon(
                          CupertinoIcons.minus_circle,
                          size: 22,
                          semanticLabel: 'Remove bookmark',
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 32),
                Text('LISTENING HISTORY', style: eyebrowStyle(context)),
                const SizedBox(height: 12),
                if (_history.isEmpty)
                  Text(
                    'Your listening history will appear here.',
                    style: secondaryStyle(context),
                  ),
                for (final h in _history)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(h.action),
                        Text(
                          h.createdAt.toLocal().toString().substring(0, 16),
                          style: secondaryStyle(context).copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    ),
  );
}
