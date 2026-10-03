import 'dart:async';
import 'package:flutter/cupertino.dart';
import '../application/document_import.dart';
import '../application/playback_controller.dart';
import '../domain/document.dart';
import '../domain/library_repository.dart';
import '../infrastructure/file_import.dart';
import 'reader.dart';
import 'shared.dart';

class ReadoraApp extends StatelessWidget {
  const ReadoraApp({
    super.key,
    required this.library,
    required this.player,
    required this.versionLabel,
    this.pickFile,
  });
  final LibraryRepository library;
  final PlaybackController player;
  final String versionLabel;
  final Future<ImportedText?> Function()? pickFile;
  @override
  Widget build(BuildContext context) => CupertinoApp(
    title: 'Readora',
    debugShowCheckedModeBanner: false,
    theme: const CupertinoThemeData(
      primaryColor: accent,
      scaffoldBackgroundColor: canvas,
      textTheme: CupertinoTextThemeData(
        textStyle: TextStyle(
          fontFamily: '.SF Pro Text',
          fontSize: 16,
          color: ink,
        ),
      ),
    ),
    home: LibraryPage(
      library: library,
      player: player,
      versionLabel: versionLabel,
      pickFile: pickFile ?? pickTextFile,
    ),
  );
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.library,
    required this.player,
    required this.versionLabel,
    required this.pickFile,
  });
  final LibraryRepository library;
  final PlaybackController player;
  final String versionLabel;
  final Future<ImportedText?> Function() pickFile;
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> with WidgetsBindingObserver {
  List<DocumentSummary> _docs = [];
  bool _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(widget.player.checkpoint().catchError((Object _) {}));
    } else {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    try {
      final docs = await widget.library.list();
      if (mounted) {
        setState(() {
          _docs = docs;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _open(String id) async {
    await guarded(context, () async {
      final document = await widget.library.get(id);
      if (document == null) {
        throw StateError('This document is no longer available.');
      }
      if (widget.player.document?.id != id) await widget.player.open(document);
      if (!mounted) return;
      await Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) =>
              ReaderPage(player: widget.player, library: widget.library),
        ),
      );
      await _refresh();
    });
  }

  Future<void> _new([ImportedText? input]) async {
    final id = await Navigator.of(context).push<String>(
      CupertinoPageRoute(
        builder: (_) => NewDocumentPage(library: widget.library, input: input),
      ),
    );
    await _refresh();
    if (id != null && mounted) await _open(id);
  }

  Future<void> _add() async {
    final choice = await showCupertinoModalPopup<String>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Add to your library'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, 'file'),
            child: const Text('Import from Files'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx, 'paste'),
            child: const Text('Paste text'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'paste') {
      await _new();
    }
    if (!mounted) return;
    if (choice == 'file') {
      await guarded(context, () async {
        final input = await widget.pickFile();
        if (input != null && mounted) await _new(input);
      });
    }
  }

  Future<void> _trash() async {
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => TrashPage(library: widget.library),
      ),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: CupertinoNavigationBar(
      backgroundColor: canvas,
      border: null,
      middle: const Text(
        'Readora',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      leading: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => showCupertinoDialog<void>(
          context: context,
          builder: (ctx) => CupertinoAlertDialog(
            title: const Text('Made for listening'),
            content: Text(
              'Readora ${widget.versionLabel}\n\n'
              'Your library stays on this iPhone. English and Russian use system voices. '
              'Download voices in iPhone Settings before listening offline.\n\n'
              'Pause and resume return to the beginning of the current text segment.',
            ),
            actions: [
              CupertinoDialogAction(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
        child: const Icon(
          CupertinoIcons.info_circle,
          semanticLabel: 'About Readora',
        ),
      ),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _trash,
        child: const Icon(CupertinoIcons.trash, semanticLabel: 'Trash'),
      ),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CupertinoActivityIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    children: [
                      const Text(
                        'YOUR PERSONAL LISTENING LIBRARY',
                        style: eyebrow,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Words,\nat your pace.',
                        style: TextStyle(
                          fontSize: 38,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -1.3,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'A little more room for the things you want to read.',
                        style: secondary,
                      ),
                      const SizedBox(height: 28),
                      if (_error != null) ...[
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: CupertinoColors.systemRed,
                          ),
                        ),
                        CupertinoButton(
                          onPressed: _refresh,
                          child: const Text('Retry'),
                        ),
                      ],
                      if (_docs.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: cardDecoration(context),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                CupertinoIcons.book,
                                size: 42,
                                color: accent,
                              ),
                              const SizedBox(height: 24),
                              const Text(
                                'Your next good listen',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Bring a Markdown file, a note, or a long article. Readora will keep your place.',
                                style: secondary,
                              ),
                              const SizedBox(height: 24),
                              CupertinoButton(
                                padding: EdgeInsets.zero,
                                onPressed: () => _new(
                                  const ImportedText(
                                    'Welcome to Readora',
                                    '# Welcome to Readora\n\nYour words deserve a little room. '
                                        'Press play to listen, or tap any sentence to start there.\n\n'
                                        'Readora keeps your place, even when you close the app. '
                                        'Add a bookmark whenever something is worth returning to.',
                                  ),
                                ),
                                child: const Text('Try a short read  →'),
                              ),
                            ],
                          ),
                        ),
                      if (_docs.isNotEmpty) ...[
                        Text(
                          '${_docs.length} ${_docs.length == 1 ? 'DOCUMENT' : 'DOCUMENTS'}',
                          style: eyebrow,
                        ),
                        const SizedBox(height: 12),
                        for (final doc in _docs)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => _open(doc.id),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(20),
                                decoration: cardDecoration(context),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: accent.withValues(alpha: .1),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: const Icon(
                                            CupertinoIcons.book_fill,
                                            color: accent,
                                            size: 24,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Text(
                                            doc.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: CupertinoColors.label
                                                  .resolveFrom(context),
                                              fontSize: 19,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Icon(
                                          CupertinoIcons.chevron_right,
                                          size: 16,
                                          color: muted,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    ProgressLine(value: doc.progress),
                                    const SizedBox(height: 10),
                                    Text(
                                      '${doc.language.startsWith('ru') ? 'Russian' : 'English'} · '
                                      '${doc.completed ? 'Finished' : '${(doc.progress * 100).round()}% read'} · '
                                      '${doc.segmentCount} parts',
                                      style: secondary.copyWith(fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          'ON YOUR IPHONE · AT YOUR PACE',
                          style: eyebrow.copyWith(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: SizedBox(
              width: double.infinity,
              child: CupertinoButton.filled(
                key: const Key('addDocument'),
                borderRadius: BorderRadius.circular(16),
                onPressed: _add,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(CupertinoIcons.add, size: 20),
                    SizedBox(width: 10),
                    Text('Add a document'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class NewDocumentPage extends StatefulWidget {
  const NewDocumentPage({super.key, required this.library, this.input});
  final LibraryRepository library;
  final ImportedText? input;
  @override
  State<NewDocumentPage> createState() => _NewDocumentPageState();
}

class _NewDocumentPageState extends State<NewDocumentPage> {
  late final TextEditingController _title;
  late final TextEditingController _text;
  String _language = 'auto';
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.input?.title);
    _text = TextEditingController(text: widget.input?.text);
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final d = await DocumentImport().prepare(
        title: _title.text,
        text: _text.text,
        language: _language == 'auto' ? null : _language,
        plainText: widget.input?.plainText ?? false,
      );
      await widget.library.insert(d);
      if (mounted) Navigator.pop(context, d.id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: CupertinoNavigationBar(
      middle: const Text('New document'),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        key: const Key('saveDocument'),
        onPressed: _saving ? null : _save,
        child: _saving
            ? const CupertinoActivityIndicator()
            : const Text('Save'),
      ),
    ),
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('GIVE IT A PLACE IN YOUR LIBRARY', style: eyebrow),
          const SizedBox(height: 20),
          CupertinoTextField(
            key: const Key('documentTitle'),
            controller: _title,
            placeholder: 'Document title',
            maxLength: 200,
            padding: const EdgeInsets.all(16),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 20),
          CupertinoSlidingSegmentedControl<String>(
            groupValue: _language,
            children: const {
              'auto': Text('Auto'),
              'en-US': Text('English'),
              'ru-RU': Text('Russian'),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _language = v);
            },
          ),
          const SizedBox(height: 20),
          CupertinoTextField(
            key: const Key('documentText'),
            controller: _text,
            placeholder: 'Paste Markdown or plain text here…',
            minLines: 14,
            maxLines: 24,
            textAlignVertical: TextAlignVertical.top,
            padding: const EdgeInsets.all(16),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 14),
          const Text(
            'A copy is saved on this iPhone. Your original file can stay exactly where it is.',
            style: secondary,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _error!,
                style: const TextStyle(color: CupertinoColors.systemRed),
              ),
            ),
        ],
      ),
    ),
  );
}

class TrashPage extends StatefulWidget {
  const TrashPage({super.key, required this.library});
  final LibraryRepository library;
  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  List<DocumentSummary>? _docs;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final docs = await widget.library.list(deleted: true);
      if (mounted) {
        setState(() {
          _docs = docs;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: const CupertinoNavigationBar(middle: Text('Trash')),
    child: SafeArea(
      child: _error != null
          ? Center(
              child: CupertinoButton(
                onPressed: _load,
                child: const Text('Retry loading trash'),
              ),
            )
          : _docs == null
          ? const Center(child: CupertinoActivityIndicator())
          : _docs!.isEmpty
          ? const Center(child: Text('No deleted documents.'))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Restore a document with its bookmarks and reading progress.',
                  style: secondary,
                ),
                const SizedBox(height: 20),
                for (final doc in _docs!)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: cardDecoration(context),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doc.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Wrap(
                          children: [
                            CupertinoButton(
                              onPressed: () => guarded(context, () async {
                                await widget.library.setDeleted(doc.id, false);
                                await _load();
                              }),
                              child: const Text('Restore'),
                            ),
                            CupertinoButton(
                              onPressed: () => guarded(context, () async {
                                if (await confirm(
                                  context,
                                  'Delete permanently?',
                                  'This removes the document, bookmarks, and history from this iPhone.',
                                )) {
                                  await widget.library.purge(doc.id);
                                  await _load();
                                }
                              }),
                              child: const Text(
                                'Delete forever',
                                style: TextStyle(
                                  color: CupertinoColors.systemRed,
                                ),
                              ),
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
