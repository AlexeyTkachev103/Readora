import 'package:flutter/services.dart';

class IosPdfTextExtractor {
  static const _channel = MethodChannel('app.vestitsky.readora/pdf');
  Future<String> extract(Uint8List bytes) async {
    try {
      return await _channel.invokeMethod<String>('extractText', bytes) ?? '';
    } on PlatformException catch (error) {
      throw FormatException(switch (error.code) {
        'locked' => 'This PDF is password protected. Import an unlocked copy.',
        'empty' =>
          'This PDF has no readable text. Scanned pages need OCR before importing.',
        'too_large' =>
          'This PDF contains too much text. Split it into smaller books.',
        _ => 'This PDF could not be read. Try another copy of the file.',
      });
    }
  }
}
