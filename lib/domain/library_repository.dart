import 'document.dart';

abstract interface class LibraryRepository {
  Future<List<DocumentSummary>> list({bool deleted = false});
  Future<ReadDocument?> get(String id);
  Future<void> insert(ReadDocument document);
  Future<void> saveProgress(ReadDocument document);
  Future<void> setDeleted(String id, bool deleted);
  Future<void> purge(String id);
  Future<List<Bookmark>> bookmarks(String id);
  Future<void> addBookmark(String id, int segment, String label);
  Future<void> removeBookmark(int id);
  Future<List<HistoryEntry>> history(String id);
  Future<void> addHistory(String id, String action);
}
