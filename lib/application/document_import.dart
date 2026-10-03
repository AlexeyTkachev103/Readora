import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import '../domain/document.dart';
import '../domain/document_parser.dart';

class DocumentImport {
  static const maxBytes = 10 * 1024 * 1024;
  Future<ReadDocument> prepare({
    required String title,
    required String text,
    String? language,
    bool plainText = false,
  }) async {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || cleanTitle.length > 200) {
      throw const FormatException('Use a title between 1 and 200 characters.');
    }
    if (language != null && !['en-US', 'ru-RU'].contains(language)) {
      throw const FormatException('Choose English or Russian.');
    }
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('Choose a text file smaller than 10 MB.');
    }
    final segments = await Isolate.run(
      () => DocumentParser().parse(text, plainText: plainText),
    );
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return ReadDocument(
      id: id,
      title: cleanTitle,
      source: text,
      language: language ?? DocumentParser.detectLanguage(text),
      segments: segments,
      createdAt: DateTime.now().toUtc(),
    );
  }
}

class ImportedText {
  const ImportedText(
    this.title,
    this.text, {
    this.plainText = false,
    this.formatLabel,
  });
  final String title, text;
  final bool plainText;
  final String? formatLabel;
  bool get isBook => formatLabel != null;
}
