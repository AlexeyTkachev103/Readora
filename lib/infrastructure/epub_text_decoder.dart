import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:html/dom.dart' as html;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as path;
import 'package:xml/xml.dart';
import '../application/document_import.dart';

/// Reads text from the EPUB package spine; no archive files are written to disk.
class EpubTextDecoder {
  static const _maxExpandedBytes = 200 * 1024 * 1024;
  static const _maxEntryBytes = 20 * 1024 * 1024;
  static const _fontObfuscation = {
    'http://www.idpf.org/2008/embedding',
    'http://ns.adobe.com/pdf/enc#RC',
  };

  ImportedText decode(Uint8List bytes, {required String fallbackTitle}) {
    try {
      final zip = ZipDecoder().decodeBytes(bytes);
      if (zip.length > 20000 ||
          zip.fold<int>(0, (sum, file) => sum + file.size) >
              _maxExpandedBytes) {
        throw const FormatException(
          'This EPUB is too large when expanded. Try a smaller book.',
        );
      }
      final files = {for (final file in zip) file.name: file};
      var expandedTextBytes = 0;
      String read(String name) {
        final file = files[name];
        if (file == null || !file.isFile || file.isSymbolicLink) {
          throw const FormatException(
            'The EPUB is missing part of its content. Try another copy.',
          );
        }
        if (file.size > _maxEntryBytes ||
            expandedTextBytes + file.size > _maxExpandedBytes) {
          throw const FormatException(
            'This EPUB contains a chapter that is too large.',
          );
        }
        final content = file.readBytes()!;
        expandedTextBytes += content.length;
        if (content.length > _maxEntryBytes ||
            expandedTextBytes > _maxExpandedBytes) {
          throw const FormatException('This EPUB contains too much text.');
        }
        if (content.length >= 2 &&
            ((content[0] == 255 && content[1] == 254) ||
                (content[0] == 254 && content[1] == 255))) {
          final data = ByteData.sublistView(content);
          final endian = content[0] == 255 ? Endian.little : Endian.big;
          if (content.length.isOdd) {
            throw const FormatException('Invalid EPUB text encoding.');
          }
          return String.fromCharCodes([
            for (var i = 2; i < content.length; i += 2)
              data.getUint16(i, endian),
          ]);
        }
        return utf8.decode(content);
      }

      if (files.containsKey('META-INF/encryption.xml')) {
        final encryption = XmlDocument.parse(read('META-INF/encryption.xml'));
        for (final item in _elements(encryption, 'EncryptedData')) {
          final methods = _elements(item, 'EncryptionMethod');
          if (methods.isEmpty ||
              methods.any(
                (method) => !_fontObfuscation.contains(
                  method.getAttribute('Algorithm'),
                ),
              )) {
            throw const FormatException(
              'This EPUB is DRM protected. Import a DRM-free copy.',
            );
          }
        }
      }
      final container = XmlDocument.parse(read('META-INF/container.xml'));
      final roots = _elements(container, 'rootfile').where(
        (e) => e.getAttribute('media-type') == 'application/oebps-package+xml',
      );
      if (roots.isEmpty) {
        throw const FormatException('This EPUB has no book package.');
      }
      final packagePath = _resolve(
        '',
        roots.first.getAttribute('full-path') ?? '',
      );
      final package = XmlDocument.parse(read(packagePath));
      final titles = _elements(package, 'title');
      final metadataTitle = titles.isEmpty ? '' : titles.first.innerText.trim();
      final title = String.fromCharCodes(
        (metadataTitle.isEmpty ? fallbackTitle : metadataTitle).runes.take(200),
      );
      final manifest = {
        for (final item in _elements(package, 'item'))
          item.getAttribute('id'): item,
      };
      final chapters = <String>[];
      var totalText = 0;
      for (final ref in _elements(package, 'itemref')) {
        if (ref.getAttribute('linear') == 'no') continue;
        var item = manifest[ref.getAttribute('idref')];
        final visited = <String?>{};
        while (item != null &&
            !{
              'application/xhtml+xml',
              'text/html',
            }.contains(item.getAttribute('media-type'))) {
          if (!visited.add(item.getAttribute('id'))) break;
          item = manifest[item.getAttribute('fallback')];
        }
        if (item == null ||
            !{
              'application/xhtml+xml',
              'text/html',
            }.contains(item.getAttribute('media-type'))) {
          throw const FormatException(
            'This EPUB has a missing or unsupported chapter.',
          );
        }
        if ((item.getAttribute('properties') ?? '')
            .split(RegExp(r'\s+'))
            .contains('nav')) {
          continue;
        }
        final location = _resolve(
          path.posix.dirname(packagePath),
          item.getAttribute('href') ?? '',
        );
        final text = _bodyText(read(location));
        totalText += utf8.encode(text).length;
        if (totalText > DocumentImport.maxBytes) {
          throw const FormatException(
            'This EPUB contains too much text. Split it into smaller books.',
          );
        }
        if (text.isNotEmpty) chapters.add(text);
      }
      if (chapters.isEmpty) {
        throw const FormatException(
          'This EPUB has no readable text. Image-only books need OCR before importing.',
        );
      }
      return ImportedText(
        title,
        chapters.join('\n\n'),
        plainText: true,
        formatLabel: 'EPUB',
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'This EPUB could not be read. Try another copy of the file.',
      );
    }
  }

  Iterable<XmlElement> _elements(XmlNode node, String name) => node.descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == name);

  String _resolve(String base, String href) {
    final uri = Uri.parse(href);
    if (href.isEmpty ||
        uri.hasScheme ||
        uri.hasAuthority ||
        uri.path.startsWith('/')) {
      throw const FormatException(
        'This EPUB refers to content outside the book.',
      );
    }
    final resolved = path.posix.normalize(
      path.posix.join(base, Uri.decodeComponent(uri.path)),
    );
    if (resolved == '..' ||
        resolved.startsWith('../') ||
        resolved.startsWith('/')) {
      throw const FormatException('Invalid EPUB content path.');
    }
    return resolved;
  }

  String _bodyText(String source) {
    final document = html_parser.parse(source);
    for (final unwanted in document.querySelectorAll(
      'head,script,style,nav,svg,math,[hidden],[aria-hidden="true"]',
    )) {
      unwanted.remove();
    }
    final out = StringBuffer();
    const blocks = {
      'p',
      'div',
      'section',
      'article',
      'h1',
      'h2',
      'h3',
      'h4',
      'h5',
      'h6',
      'li',
      'blockquote',
      'pre',
      'tr',
    };
    void visit(html.Node node) {
      if (node is html.Text) {
        out.write(node.data.replaceAll(RegExp(r'\s+'), ' '));
        return;
      }
      final tag = node is html.Element ? node.localName : null;
      if (blocks.contains(tag)) out.write('\n\n');
      if (tag == 'br') out.write('\n');
      for (final child in node.nodes) {
        visit(child);
      }
      if (tag == 'td' || tag == 'th') out.write(' ');
      if (blocks.contains(tag)) out.write('\n\n');
    }

    if (document.body != null) visit(document.body!);
    return out
        .toString()
        .replaceAll(RegExp(r' *\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
