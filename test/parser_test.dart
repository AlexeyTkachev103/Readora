import 'package:flutter_test/flutter_test.dart';
import 'package:readora/domain/document_parser.dart';

void main() {
  final parser = DocumentParser();
  test('English and Cyrillic sentences have separate resumable segments', () {
    expect(
      parser.parse('First sentence. Second sentence!').map((s) => s.text),
      ['First sentence.', 'Second sentence!'],
    );
    expect(
      parser
          .parse('Первое предложение. Второе предложение!')
          .map((s) => s.text),
      ['Первое предложение.', 'Второе предложение!'],
    );
  });
  test('keeps readable Markdown structure and removes markup and scripts', () {
    final parts = parser.parse(
      '# Title\n\nHello **world** & friends.\n\n'
      '- [A link](https://example.com)\n\n'
      '> A quotation.\n\n<script>alert("bad")</script>',
    );
    expect(parts.first.kind, SegmentKind.heading);
    expect(
      parts.map((s) => s.text).join(' '),
      'Title Hello world & friends. A link A quotation.',
    );
    expect(parts.any((s) => s.kind == SegmentKind.quote), isTrue);
  });
  test(
    'every segment is bounded, including long headings and unbroken text',
    () {
      final text = '# ${'long ' * 200}\n\n${'я' * 1000}';
      final parts = parser.parse(text);
      expect(parts.length, greaterThan(3));
      expect(parts.every((s) => s.text.runes.length <= 350), isTrue);
    },
  );
  test('plain text preserves angle brackets and asterisks', () {
    expect(
      parser.parse('x < 5 and *literal*', plainText: true).single.text,
      'x < 5 and *literal*',
    );
  });
  test('does not split decimal numbers or common abbreviations', () {
    expect(
      parser.parse('Dr. Smith paid 3.14 dollars. Next sentence.').length,
      2,
    );
  });
  test('rejects empty readable input and detects Russian', () {
    expect(() => parser.parse('  \n\n'), throwsFormatException);
    expect(
      DocumentParser.detectLanguage('Добро пожаловать в Readora'),
      'ru-RU',
    );
    expect(DocumentParser.detectLanguage('Welcome to Readora'), 'en-US');
  });
}
