import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/document_import.dart';

void main() {
  test(
    'import trims titles and detects Russian without modifying original text',
    () async {
      final d = await DocumentImport().prepare(
        title: '  Заметки  ',
        text: '# Привет\n\nПервое. Второе.',
      );
      expect(d.title, 'Заметки');
      expect(d.language, 'ru-RU');
      expect(d.source, '# Привет\n\nПервое. Второе.');
      expect(d.segments.length, 3);
    },
  );
  test(
    'explicit language overrides detection and imports receive unique IDs',
    () async {
      final importer = DocumentImport();
      final a = await importer.prepare(
        title: 'A',
        text: 'Привет.',
        language: 'en-US',
      );
      final b = await importer.prepare(
        title: 'A',
        text: 'Привет.',
        language: 'en-US',
      );
      expect(a.language, 'en-US');
      expect(a.id, isNot(b.id));
    },
  );
  test('rejects empty titles and unsupported languages', () async {
    await expectLater(
      DocumentImport().prepare(title: '', text: 'Hello.'),
      throwsFormatException,
    );
    await expectLater(
      DocumentImport().prepare(title: 'A', text: 'Hello.', language: 'xx'),
      throwsFormatException,
    );
  });
}
