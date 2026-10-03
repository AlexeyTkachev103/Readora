import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:path/path.dart' as path;
import '../application/document_import.dart';
import 'epub_text_decoder.dart';
import 'ios_pdf_text_extractor.dart';

class BookFileImporter {
  static const maxFileBytes = 50 * 1024 * 1024;
  static const extensions = ['pdf', 'epub', 'md', 'markdown', 'txt'];

  static void validateFile(String name, int length) {
    final extension = path.extension(name).toLowerCase().replaceFirst('.', '');
    if (!extensions.contains(extension)) {
      throw const FormatException(
        'Choose a PDF, EPUB, Markdown, or text file.',
      );
    }
    final limit = extension == 'pdf' || extension == 'epub'
        ? maxFileBytes
        : DocumentImport.maxBytes;
    if (length > limit) {
      throw FormatException(
        'Choose a file smaller than ${limit ~/ (1024 * 1024)} MB.',
      );
    }
  }

  Future<ImportedText> decode(String name, Uint8List bytes) async {
    validateFile(name, bytes.length);
    final extension = path.extension(name).toLowerCase();
    final title = String.fromCharCodes(
      path.basenameWithoutExtension(name).runes.take(200),
    );
    final ImportedText imported;
    if (extension == '.pdf') {
      imported = ImportedText(
        title,
        await IosPdfTextExtractor().extract(bytes),
        plainText: true,
        formatLabel: 'PDF',
      );
    } else if (extension == '.epub') {
      imported = await Isolate.run(
        () => EpubTextDecoder().decode(bytes, fallbackTitle: title),
      );
    } else {
      String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        throw const FormatException(
          'This file is not UTF-8 text. Save it as UTF-8 and try again.',
        );
      }
      imported = ImportedText(title, text, plainText: extension == '.txt');
    }
    if (imported.text.trim().isEmpty) {
      throw const FormatException(
        'This book has no readable text. Scanned books need OCR before importing.',
      );
    }
    if (utf8.encode(imported.text).length > DocumentImport.maxBytes) {
      throw const FormatException(
        'This book contains too much text. Split it into smaller books (10 MB of text per import).',
      );
    }
    return imported;
  }
}
