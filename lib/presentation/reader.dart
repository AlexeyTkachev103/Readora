import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../application/playback_controller.dart';
import '../domain/document.dart';
import '../domain/library_repository.dart';
import '../domain/speech_engine.dart';
import '../domain/voice_catalog.dart';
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
  final _positions = ItemPositionsListener.create();
  bool _followScheduled = false;
  bool _scrolling = false;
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
      _scheduleFollow();
    }
  }

  void _scheduleFollow() {
    if (_followScheduled || _scrolling) return;
    _followScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _followScheduled = false;
      if (mounted) unawaited(_followCurrentSentence());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _followCurrentSentence() async {
    final d = widget.player.document;
    if (d == null || !_scroll.isAttached) return;
    final position = _positions.itemPositions.value
        .where((item) => item.index == d.currentIndex)
        .firstOrNull;
    if (position != null) {
      final top = position.itemLeadingEdge;
      final bottom = position.itemTrailingEdge;
      // Keep visible sentences still. For a sentence taller than the viewport,
      // reveal its beginning instead of trying to fit the entire item.
      final visible = top >= 0 && bottom <= 1;
      final tallStartVisible = bottom - top > 1 && top >= 0 && top <= .15;
      if (visible || tallStartVisible) return;
    }
    _scrolling = true;
    try {
      await _scroll.scrollTo(
        index: d.currentIndex,
        duration: const Duration(milliseconds: 250),
        alignment: 0,
        curve: Curves.easeInOut,
      );
    } finally {
      _scrolling = false;
      // An in-flight animation must finish before following a newer target.
      if (mounted && widget.player.document?.currentIndex != d.currentIndex) {
        _scheduleFollow();
      }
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
                itemPositionsListener: _positions,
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

class _VoiceSettingsPageState extends State<VoiceSettingsPage>
    with WidgetsBindingObserver {
  List<SpeechVoice>? _voices;
  String? _error;
  late String _voice;
  late double _speed;
  bool _saving = false;
  bool _loading = true;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _voice = widget.player.document!.voiceId;
    _speed = widget.player.document!.speed;
    WidgetsBinding.instance.addObserver(this);
    widget.player.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.player.removeListener(_changed);
    unawaited(widget.player.stopPreview().catchError((Object _) {}));
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
    } else {
      unawaited(widget.player.stopPreview().catchError((Object _) {}));
    }
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final voices = VoiceCatalog.ranked(
        await widget.player.speech.voices(),
        widget.player.document!.language,
      );
      if (mounted && generation == _loadGeneration) {
        setState(() => _voices = voices);
      }
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(
          () => _error = 'Could not load iPhone voices. Try Refresh voices.',
        );
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _choose(String id) async {
    await widget.player.stopPreview();
    if (mounted) setState(() => _voice = id);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await guarded(context, () async {
      await widget.player.setVoiceAndSpeed(_voice, _speed);
      if (mounted) Navigator.pop(context);
    });
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _downloadHelp() async {
    await widget.player.stopPreview();
    if (!mounted) return;
    await showCupertinoDialog<void>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Add more natural voices'),
        content: const Text(
          'Open iPhone Settings → Accessibility → Read & Speak → Voices. On older iOS versions, look for Spoken Content instead.\n\nChoose English or Russian, then download an Enhanced or Premium voice if offered. Use Wi-Fi and wait for the download to finish.\n\nReturn to Readora. Your new voices will appear automatically, or tap Refresh voices. Availability depends on your iPhone and language.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  String _qualityLabel(VoiceQuality quality) => switch (quality) {
    VoiceQuality.standard => 'Standard',
    VoiceQuality.enhanced => 'Enhanced',
    VoiceQuality.premium => 'Premium',
  };

  @override
  Widget build(BuildContext context) {
    final voices = _voices ?? <SpeechVoice>[];
    final automatic = VoiceCatalog.automatic(
      voices,
      widget.player.document!.language,
    );
    final selected = voices.where((voice) => voice.id == _voice).firstOrNull;
    final missing = !_loading && _voice.isNotEmpty && selected == null;
    final enabled = !_saving && !_loading && !missing;
    final previewing = widget.player.previewing;
    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text('Voice & pace'),
        trailing: CupertinoButton(
          key: const Key('voiceApply'),
          padding: EdgeInsets.zero,
          onPressed: enabled ? _save : null,
          child: _saving
              ? const CupertinoActivityIndicator()
              : const Text('Apply'),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                children: [
                  Text('FIND A VOICE YOU ENJOY', style: eyebrowStyle(context)),
                  const SizedBox(height: 14),
                  Text(
                    'A more natural listen.',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      color: ink.resolveFrom(context),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Automatic prefers Premium, then Enhanced voices downloaded on this iPhone.',
                    style: secondaryStyle(context),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text(
                        '${_speed.toStringAsFixed(2)}×',
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: CupertinoSlider(
                          value: _speed,
                          min: .5,
                          max: 2,
                          divisions: 30,
                          onChanged: _saving
                              ? null
                              : (value) {
                                  setState(() => _speed = value);
                                  unawaited(
                                    widget.player.stopPreview().catchError(
                                      (Object _) {},
                                    ),
                                  );
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _voiceRow(
                    '',
                    'Automatic · best available',
                    automatic == null
                        ? 'Uses the iOS voice until a higher-quality voice is downloaded.'
                        : '${automatic.name} · ${_qualityLabel(automatic.quality)} · ${automatic.language}',
                  ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: CupertinoActivityIndicator(),
                    ),
                  if (_error != null)
                    Text(_error!, style: secondaryStyle(context)),
                  if (missing)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Your saved voice is no longer available. Choose Automatic or download that voice again.',
                        style: secondaryStyle(context),
                      ),
                    ),
                  if (!_loading &&
                      !voices.any(
                        (voice) => voice.quality != VoiceQuality.standard,
                      ))
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        'No Enhanced or Premium voices found for this language yet. Add one in iPhone Settings for more natural speech.',
                        style: secondaryStyle(context),
                      ),
                    ),
                  const SizedBox(height: 12),
                  CupertinoButton(
                    key: const Key('voiceDownloadHelp'),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onPressed: () => guarded(context, _downloadHelp),
                    child: const Text('How to add more voices'),
                  ),
                  CupertinoButton(
                    key: const Key('voiceRefresh'),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    onPressed: _loading
                        ? null
                        : () => guarded(context, () async {
                            await widget.player.stopPreview();
                            await _load();
                          }),
                    child: const Text('Refresh voices'),
                  ),
                  const SizedBox(height: 12),
                  for (final quality in VoiceQuality.values.reversed)
                    if (voices.any((voice) => voice.quality == quality)) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          '${_qualityLabel(quality).toUpperCase()} VOICES',
                          style: eyebrowStyle(context),
                        ),
                      ),
                      for (final voice in voices.where(
                        (voice) => voice.quality == quality,
                      ))
                        _voiceRow(
                          voice.id,
                          voice.name,
                          '${_qualityLabel(voice.quality)} · ${voice.language}',
                        ),
                    ],
                  const SizedBox(height: 20),
                  Text(
                    'Apple provides these voices. Once downloaded, they work offline. Your book text stays on this iPhone.',
                    style: secondaryStyle(context),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              decoration: BoxDecoration(
                color: canvas.resolveFrom(context),
                border: Border(
                  top: BorderSide(
                    color: CupertinoColors.separator.resolveFrom(context),
                    width: .5,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    selected?.name ??
                        (_voice.isEmpty
                            ? automatic?.name ?? 'Automatic voice'
                            : 'Voice unavailable'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: secondaryStyle(context).copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  CupertinoButton.filled(
                    key: const Key('voicePreview'),
                    onPressed: previewing
                        ? () => guarded(context, widget.player.stopPreview)
                        : enabled
                        ? () => guarded(
                            context,
                            () => widget.player.previewVoice(_voice, _speed),
                          )
                        : null,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          previewing
                              ? CupertinoIcons.stop_fill
                              : CupertinoIcons.play_fill,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Text(previewing ? 'Stop preview' : 'Preview voice'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.player.previewError ??
                        'Preview pauses your book and keeps your place.',
                    style: secondaryStyle(context).copyWith(fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _voiceRow(String id, String title, String detail) => CupertinoButton(
    key: Key('voiceOption_$id'),
    padding: EdgeInsets.zero,
    onPressed: _saving ? null : () => guarded(context, () => _choose(id)),
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: CupertinoColors.label.resolveFrom(context),
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  detail,
                  style: secondaryStyle(context).copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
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
