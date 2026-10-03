import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as path;
import '../application/document_import.dart';

Future<ImportedText?> pickTextFile() async {
  const group = XTypeGroup(
    label: 'Text and Markdown',
    extensions: ['md', 'markdown', 'txt'],
    uniformTypeIdentifiers: ['public.text', 'net.daringfireball.markdown'],
  );
  final file = await openFile(acceptedTypeGroups: [group]);
  if (file == null) return null;
  final extension = path.extension(file.name).toLowerCase();
  if (!['.md', '.markdown', '.txt'].contains(extension)) {
    throw const FormatException('Choose a .md, .markdown, or .txt file.');
  }
  if (await file.length() > DocumentImport.maxBytes) {
    throw const FormatException('Choose a text file smaller than 10 MB.');
  }
  String text;
  try {
    text = utf8.decode(await file.readAsBytes());
  } on FormatException {
    throw const FormatException(
      'This file is not UTF-8 text. Save it as UTF-8 and try again.',
    );
  }
  return ImportedText(
    path.basenameWithoutExtension(file.name),
    text,
    plainText: extension == '.txt',
  );
}
