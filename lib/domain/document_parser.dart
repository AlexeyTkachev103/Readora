import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:markdown/markdown.dart' as markdown;
import 'document.dart';
export 'document.dart' show SegmentKind, SpeechSegment;

class DocumentParser {
  static const maxSegmentLength = 350;

  List<SpeechSegment> parse(String source, {bool plainText = false}) {
    final result = <SpeechSegment>[];
    void emit(String text, SegmentKind kind) {
      final clean = text
          .replaceAll(RegExp(r'[\u200B\uFEFF]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (clean.isEmpty) return;
      final boundary = RegExp(r'''[.!?…]+["»”’)]*\s+(?=[A-ZА-ЯЁ0-9"«“(])''');
      var start = 0;
      for (final match in boundary.allMatches(clean)) {
        final candidate = clean.substring(start, match.end).trim();
        if (RegExp(
          r'\b(?:Dr|Mr|Mrs|Ms|Prof|St|г|ул|т\.д)\.$',
          caseSensitive: false,
        ).hasMatch(candidate)) {
          continue;
        }
        _bounded(candidate, kind, result);
        start = match.end;
      }
      _bounded(clean.substring(start).trim(), kind, result);
    }

    if (plainText) {
      for (final block in source.split(RegExp(r'\n\s*\n'))) {
        emit(block, SegmentKind.paragraph);
      }
    } else {
      final fragment = html.parseFragment(
        markdown.markdownToHtml(
          source,
          extensionSet: markdown.ExtensionSet.gitHubFlavored,
        ),
      );
      for (final unwanted in fragment.querySelectorAll('script,style')) {
        unwanted.remove();
      }
      String textOf(Node node) {
        if (node is Text) return node.data;
        if (node is Element && node.localName == 'br') return ' ';
        if (node is Element && node.localName == 'img') {
          return node.attributes['alt'] ?? '';
        }
        return node.nodes.map(textOf).join();
      }

      void walk(Node node) {
        if (node is Element) {
          final tag = node.localName;
          if (RegExp(r'^h[1-6]$').hasMatch(tag ?? '')) {
            emit(textOf(node), SegmentKind.heading);
            return;
          }
          if (tag == 'blockquote') {
            emit(node.nodes.map(textOf).join(' '), SegmentKind.quote);
            return;
          }
          if (tag == 'li' || tag == 'p' || tag == 'pre' || tag == 'tr') {
            emit(
              tag == 'tr' ? node.nodes.map(textOf).join(' ') : textOf(node),
              tag == 'li'
                  ? SegmentKind.listItem
                  : tag == 'pre'
                  ? SegmentKind.code
                  : SegmentKind.paragraph,
            );
            return;
          }
        }
        for (final child in node.nodes) {
          walk(child);
        }
      }

      walk(fragment);
    }
    if (result.isEmpty) {
      throw const FormatException('Add some readable text first.');
    }
    return result;
  }

  void _bounded(String text, SegmentKind kind, List<SpeechSegment> out) {
    var remaining = text.runes.toList();
    while (remaining.length > maxSegmentLength) {
      var end = maxSegmentLength;
      final space = remaining.sublist(0, end).lastIndexOf(32);
      if (space > maxSegmentLength ~/ 2) end = space;
      out.add(
        SpeechSegment(String.fromCharCodes(remaining.take(end)).trim(), kind),
      );
      remaining = remaining.sublist(end);
      while (remaining.isNotEmpty && remaining.first == 32) {
        remaining.removeAt(0);
      }
    }
    if (remaining.isNotEmpty) {
      out.add(SpeechSegment(String.fromCharCodes(remaining), kind));
    }
  }

  static String detectLanguage(String text) {
    final cyrillic = RegExp(r'[А-Яа-яЁё]').allMatches(text).length;
    final latin = RegExp(r'[A-Za-z]').allMatches(text).length;
    return cyrillic > (cyrillic + latin) * .3 ? 'ru-RU' : 'en-US';
  }
}
