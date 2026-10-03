import 'package:file_selector/file_selector.dart';
import '../application/document_import.dart';
import 'book_file_importer.dart';

Future<ImportedText?> pickTextFile() async {
  const group = XTypeGroup(
    label: 'Books and documents',
    extensions: BookFileImporter.extensions,
    uniformTypeIdentifiers: [
      'com.adobe.pdf',
      'org.idpf.epub-container',
      'public.text',
      'net.daringfireball.markdown',
    ],
  );
  final file = await openFile(acceptedTypeGroups: [group]);
  if (file == null) return null;
  BookFileImporter.validateFile(file.name, await file.length());
  return BookFileImporter().decode(file.name, await file.readAsBytes());
}
