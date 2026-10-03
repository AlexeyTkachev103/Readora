enum SegmentKind { heading, paragraph, listItem, quote, code }

class SpeechSegment {
  const SpeechSegment(this.text, [this.kind = SegmentKind.paragraph]);
  final String text;
  final SegmentKind kind;
  Map<String, Object> toJson() => {'text': text, 'kind': kind.name};
  factory SpeechSegment.fromJson(Map<String, dynamic> json) => SpeechSegment(
    json['text'] as String,
    SegmentKind.values.byName(json['kind'] as String),
  );
}

class ReadDocument {
  ReadDocument({
    required this.id,
    required this.title,
    required this.source,
    required this.language,
    required List<SpeechSegment> segments,
    required this.createdAt,
    this.currentIndex = 0,
    this.completed = false,
    this.speed = 1,
    this.voiceId = '',
    this.listenedMs = 0,
    this.lastPlayedAt,
    this.deleted = false,
  }) : segments = List.unmodifiable(segments);
  final String id, title, source, language, voiceId;
  final List<SpeechSegment> segments;
  final int currentIndex, listenedMs;
  final bool completed, deleted;
  final double speed;
  final DateTime createdAt;
  final DateTime? lastPlayedAt;
  double get progress => completed ? 1 : currentIndex / segments.length;
  ReadDocument copyWith({
    String? id,
    String? title,
    int? currentIndex,
    bool? completed,
    double? speed,
    String? voiceId,
    int? listenedMs,
    DateTime? lastPlayedAt,
    bool? deleted,
  }) => ReadDocument(
    id: id ?? this.id,
    title: title ?? this.title,
    source: source,
    language: language,
    segments: segments,
    createdAt: createdAt,
    currentIndex: currentIndex ?? this.currentIndex,
    completed: completed ?? this.completed,
    speed: speed ?? this.speed,
    voiceId: voiceId ?? this.voiceId,
    listenedMs: listenedMs ?? this.listenedMs,
    lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
    deleted: deleted ?? this.deleted,
  );
}

class DocumentSummary {
  const DocumentSummary({
    required this.id,
    required this.title,
    required this.language,
    required this.segmentCount,
    required this.currentIndex,
    required this.completed,
    required this.listenedMs,
  });
  final String id, title, language;
  final int segmentCount, currentIndex, listenedMs;
  final bool completed;
  double get progress => completed ? 1 : currentIndex / segmentCount;
}

class Bookmark {
  const Bookmark(this.id, this.documentId, this.segmentIndex, this.label);
  final int id, segmentIndex;
  final String documentId, label;
}

class HistoryEntry {
  const HistoryEntry(this.action, this.createdAt);
  final String action;
  final DateTime createdAt;
}
