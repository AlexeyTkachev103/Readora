import 'dart:convert';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import '../domain/document.dart';
import '../domain/appearance_store.dart';
import '../domain/library_repository.dart';

class SqliteLibrary implements LibraryRepository, AppearanceStore {
  SqliteLibrary._(this._db);
  final Database _db;

  static Future<SqliteLibrary> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? await _defaultPath(dbFactory);
    final db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          await db.execute('PRAGMA synchronous = FULL');
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _createSettings(db);
        },
        onCreate: (db, version) async {
          await _createSettings(db);
          await db.execute('''CREATE TABLE documents (
          id TEXT PRIMARY KEY, title TEXT NOT NULL, source TEXT NOT NULL,
          language TEXT NOT NULL, segments TEXT NOT NULL, segment_count INTEGER NOT NULL,
          current_index INTEGER NOT NULL DEFAULT 0, completed INTEGER NOT NULL DEFAULT 0,
          speed REAL NOT NULL DEFAULT 1, voice_id TEXT NOT NULL DEFAULT '',
          listened_ms INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL,
          last_played_at INTEGER, deleted INTEGER NOT NULL DEFAULT 0)''');
          await db.execute('''CREATE TABLE bookmarks (
          id INTEGER PRIMARY KEY AUTOINCREMENT, document_id TEXT NOT NULL
          REFERENCES documents(id) ON DELETE CASCADE,
          segment_index INTEGER NOT NULL, label TEXT NOT NULL)''');
          await db.execute('''CREATE TABLE history (
          id INTEGER PRIMARY KEY AUTOINCREMENT, document_id TEXT NOT NULL
          REFERENCES documents(id) ON DELETE CASCADE,
          action TEXT NOT NULL, created_at INTEGER NOT NULL)''');
          await db.execute(
            'CREATE INDEX bookmark_document ON bookmarks(document_id)',
          );
          await db.execute(
            'CREATE INDEX history_document ON history(document_id, id)',
          );
        },
      ),
    );
    return SqliteLibrary._(db);
  }

  static Future<void> _createSettings(Database db) => db.execute(
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );

  @override
  Future<AppAppearance> readAppearance() async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['appearance'],
    );
    final value = rows.isEmpty ? null : rows.single['value'];
    return AppAppearance.values
            .where((mode) => mode.name == value)
            .firstOrNull ??
        AppAppearance.system;
  }

  @override
  Future<void> writeAppearance(AppAppearance appearance) async {
    await _db.insert('settings', {
      'key': 'appearance',
      'value': appearance.name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<String> _defaultPath(DatabaseFactory factory) async =>
      path.join(await factory.getDatabasesPath(), 'readora.sqlite');

  @override
  Future<void> insert(ReadDocument d) async {
    if (d.segments.isEmpty || d.title.trim().isEmpty) {
      throw ArgumentError('Empty document');
    }
    await _db.insert('documents', {
      'id': d.id,
      'title': d.title,
      'source': d.source,
      'language': d.language,
      'segments': jsonEncode(d.segments.map((s) => s.toJson()).toList()),
      'segment_count': d.segments.length,
      'created_at': d.createdAt.millisecondsSinceEpoch,
      ..._progress(d),
    });
  }

  Map<String, Object?> _progress(ReadDocument d) => {
    'current_index': d.currentIndex,
    'completed': d.completed ? 1 : 0,
    'speed': d.speed,
    'voice_id': d.voiceId,
    'listened_ms': d.listenedMs,
    'last_played_at': d.lastPlayedAt?.millisecondsSinceEpoch,
  };
  @override
  Future<void> saveProgress(ReadDocument d) async {
    if (d.currentIndex < 0 ||
        d.currentIndex >= d.segments.length ||
        !d.speed.isFinite ||
        d.speed < .5 ||
        d.speed > 2) {
      throw ArgumentError('Invalid reading state');
    }
    final count = await _db.update(
      'documents',
      _progress(d),
      where: 'id = ?',
      whereArgs: [d.id],
    );
    if (count != 1) throw StateError('Document no longer exists.');
  }

  @override
  Future<List<DocumentSummary>> list({bool deleted = false}) async {
    final rows = await _db.query(
      'documents',
      columns: [
        'id',
        'title',
        'language',
        'segment_count',
        'current_index',
        'completed',
        'listened_ms',
      ],
      where: 'deleted = ?',
      whereArgs: [deleted ? 1 : 0],
      orderBy: 'COALESCE(last_played_at, created_at) DESC, id DESC',
    );
    return rows
        .map(
          (r) => DocumentSummary(
            id: r['id'] as String,
            title: r['title'] as String,
            language: r['language'] as String,
            segmentCount: r['segment_count'] as int,
            currentIndex: r['current_index'] as int,
            completed: r['completed'] == 1,
            listenedMs: r['listened_ms'] as int,
          ),
        )
        .toList();
  }

  @override
  Future<ReadDocument?> get(String id) async {
    final rows = await _db.query('documents', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final r = rows.single;
    return ReadDocument(
      id: r['id'] as String,
      title: r['title'] as String,
      source: r['source'] as String,
      language: r['language'] as String,
      segments: (jsonDecode(r['segments'] as String) as List)
          .map(
            (s) => SpeechSegment.fromJson(Map<String, dynamic>.from(s as Map)),
          )
          .toList(),
      currentIndex: r['current_index'] as int,
      completed: r['completed'] == 1,
      speed: (r['speed'] as num).toDouble(),
      voiceId: r['voice_id'] as String,
      listenedMs: r['listened_ms'] as int,
      deleted: r['deleted'] == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        r['created_at'] as int,
        isUtc: true,
      ),
      lastPlayedAt: r['last_played_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              r['last_played_at'] as int,
              isUtc: true,
            ),
    );
  }

  @override
  Future<void> setDeleted(String id, bool deleted) async {
    await _db.update(
      'documents',
      {'deleted': deleted ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> purge(String id) async {
    await _db.transaction((tx) async {
      final rows = await tx.query(
        'documents',
        columns: ['deleted'],
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty && rows.single['deleted'] != 1) {
        throw StateError('Move the document to trash first.');
      }
      await tx.delete(
        'documents',
        where: 'id = ? AND deleted = 1',
        whereArgs: [id],
      );
    });
  }

  @override
  Future<List<Bookmark>> bookmarks(String id) async {
    final rows = await _db.query(
      'bookmarks',
      where: 'document_id = ?',
      whereArgs: [id],
      orderBy: 'id DESC',
    );
    return rows
        .map(
          (r) => Bookmark(
            r['id'] as int,
            r['document_id'] as String,
            r['segment_index'] as int,
            r['label'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<void> addBookmark(String id, int segment, String label) async {
    final d = await get(id);
    if (d == null || segment < 0 || segment >= d.segments.length) {
      throw ArgumentError('Invalid bookmark');
    }
    await _db.insert('bookmarks', {
      'document_id': id,
      'segment_index': segment,
      'label': label.trim(),
    });
  }

  @override
  Future<void> removeBookmark(int id) async {
    await _db.delete('bookmarks', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> addHistory(String id, String action) async {
    await _db.transaction((tx) async {
      await tx.insert('history', {
        'document_id': id,
        'action': action,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      await tx.rawDelete(
        '''DELETE FROM history WHERE document_id = ? AND id NOT IN
        (SELECT id FROM history WHERE document_id = ? ORDER BY id DESC LIMIT 100)''',
        [id, id],
      );
    });
  }

  @override
  Future<List<HistoryEntry>> history(String id) async {
    final rows = await _db.query(
      'history',
      where: 'document_id = ?',
      whereArgs: [id],
      orderBy: 'id DESC',
      limit: 30,
    );
    return rows
        .map(
          (r) => HistoryEntry(
            r['action'] as String,
            DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
          ),
        )
        .toList();
  }

  Future<void> close() => _db.close();
}
