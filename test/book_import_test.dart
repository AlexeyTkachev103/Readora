import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readora/application/document_import.dart';
import 'package:readora/infrastructure/book_file_importer.dart';
import 'package:readora/infrastructure/ios_pdf_text_extractor.dart';

Uint8List epubFixture({String? encryption, String? spine, String? chapter}) {
  final files = <String, String>{
    'mimetype': 'application/epub+zip',
    'META-INF/container.xml':
        '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OPS/book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>',
    'OPS/book.opf':
        '''<package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title> A Russian book </dc:title></metadata><manifest>
    <item id="second" href="Text/second.xhtml" media-type="application/xhtml+xml"/>
    <item id="first" href="Text/first%20chapter.xhtml" media-type="application/xhtml+xml"/>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    </manifest><spine>${spine ?? '<itemref idref="first"/><itemref idref="second"/><itemref idref="nav" linear="no"/>'}</spine></package>''',
    'OPS/Text/second.xhtml': '<html><body><p>Second chapter.</p></body></html>',
    'OPS/Text/first chapter.xhtml':
        chapter ??
        '<html><head><title>Ignore title</title><style>ignore style</style></head><body><h1>Первая глава</h1><div>Привет <em>мир</em>.<br/>Ещё текст.</div><script>ignore script</script><p hidden="hidden">ignore hidden</p></body></html>',
    'OPS/nav.xhtml': '<html><body><nav>Ignore navigation</nav></body></html>',
    'META-INF/encryption.xml': ?encryption,
  };
  final archive = Archive();
  for (final entry in files.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.vestitsky.readora/pdf');
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test(
    'EPUB follows the spine, decodes paths and keeps Unicode block boundaries',
    () async {
      final imported = await BookFileImporter().decode(
        'my-book.EPUB',
        epubFixture(),
      );
      expect(imported.title, 'A Russian book');
      expect(imported.formatLabel, 'EPUB');
      expect(imported.plainText, isTrue);
      expect(imported.text, contains('Первая глава\n\nПривет мир.'));
      expect(
        imported.text.indexOf('Первая'),
        lessThan(imported.text.indexOf('Second')),
      );
      expect(imported.text, isNot(contains('ignore')));
      expect(imported.text, isNot(contains('Ignore')));
      final doc = await DocumentImport().prepare(
        title: imported.title,
        text: imported.text,
        plainText: imported.plainText,
      );
      expect(doc.segments.last.text, 'Second chapter.');
    },
  );

  test(
    'EPUB rejects DRM, broken spine, missing container, and image-only content',
    () async {
      const drm =
          '<encryption><EncryptedData><EncryptionMethod Algorithm="http://www.w3.org/2001/04/xmlenc#aes128-cbc"/><CipherData><CipherReference URI="OPS/Text/second.xhtml"/></CipherData></EncryptedData></encryption>';
      final importer = BookFileImporter();
      for (final bytes in [
        epubFixture(encryption: drm),
        epubFixture(spine: '<itemref idref="missing"/>'),
        Uint8List.fromList([1, 2, 3]),
        epubFixture(
          spine: '<itemref idref="first"/>',
          chapter: '<html><body><img src="cover.jpg"/></body></html>',
        ),
      ]) {
        await expectLater(
          importer.decode('book.epub', bytes),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'EPUB permits standard obfuscated fonts without treating them as DRM',
    () async {
      const font =
          '<encryption><EncryptedData><EncryptionMethod Algorithm="http://www.idpf.org/2008/embedding"/><CipherData><CipherReference URI="OPS/Fonts/font.otf"/></CipherData></EncryptedData></encryption>';
      expect(
        (await BookFileImporter().decode(
          'book.epub',
          epubFixture(encryption: font),
        )).text,
        contains('Second chapter.'),
      );
    },
  );

  test(
    'PDF adapter passes bytes and preserves literal text through the reader parser',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'extractText');
            expect(call.arguments, Uint8List.fromList([37, 80, 68, 70]));
            return 'First page.\n\n2 < 3 and *stars*.\n\nLast page.';
          });
      final imported = await BookFileImporter().decode(
        'A book.PDF',
        Uint8List.fromList([37, 80, 68, 70]),
      );
      expect(imported.title, 'A book');
      expect(imported.formatLabel, 'PDF');
      final doc = await DocumentImport().prepare(
        title: imported.title,
        text: imported.text,
        plainText: imported.plainText,
      );
      expect(doc.segments[1].text, '2 < 3 and *stars*.');
    },
  );

  test(
    'PDF errors are actionable and empty extraction cannot be imported',
    () async {
      for (final code in ['locked', 'empty', 'invalid', 'too_large']) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              channel,
              (_) async => throw PlatformException(code: code),
            );
        await expectLater(
          IosPdfTextExtractor().extract(Uint8List(1)),
          throwsFormatException,
        );
      }
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => '   ');
      await expectLater(
        BookFileImporter().decode('empty.pdf', Uint8List(1)),
        throwsFormatException,
      );
    },
  );

  test(
    'text and Markdown import still validate encoding, extension and size',
    () async {
      final importer = BookFileImporter();
      expect(
        (await importer.decode(
          'note.txt',
          Uint8List.fromList(utf8.encode('Hello')),
        )).plainText,
        isTrue,
      );
      expect(
        (await importer.decode(
          'note.md',
          Uint8List.fromList(utf8.encode('# Hello')),
        )).plainText,
        isFalse,
      );
      await expectLater(
        importer.decode('bad.txt', Uint8List.fromList([0xff])),
        throwsFormatException,
      );
      await expectLater(
        importer.decode('book.zip', Uint8List(0)),
        throwsFormatException,
      );
      expect(
        () => BookFileImporter.validateFile(
          'big.pdf',
          BookFileImporter.maxFileBytes + 1,
        ),
        throwsFormatException,
      );
    },
  );
}
