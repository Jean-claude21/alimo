import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

bool get ticketOcrAvailable => Platform.isAndroid || Platform.isIOS;

/// Texte reconnu sur l'image, rangée par rangée. Sur un ticket, le libellé
/// et le prix sont souvent lus dans deux colonnes : on les remet sur la
/// même ligne d'après leur hauteur.
Future<String> recognizeText(String path) async {
  final recognizer = TextRecognizer();
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    final lines = [for (final block in result.blocks) ...block.lines]
      ..sort(
        (a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy),
      );
    final rows = <List<TextLine>>[];
    for (final l in lines) {
      final last = rows.isEmpty ? null : rows.last.first.boundingBox;
      if (last != null &&
          (l.boundingBox.center.dy - last.center.dy).abs() <
              last.height * 0.6) {
        rows.last.add(l);
      } else {
        rows.add([l]);
      }
    }
    return [
      for (final r in rows)
        (r..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left)))
            .map((l) => l.text)
            .join('   '),
    ].join('\n');
  } finally {
    await recognizer.close();
  }
}
