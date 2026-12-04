import 'package:alimo_capture/alimo_capture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ticket : garde les articles, retire prix et lignes de caisse', () {
    const ocr = '''
CARREFOUR MARKET
12 RUE DES LILAS
TOMATES GRAPPE        2,49
LAIT DEMI ECREME 1L   1,15
2 x 1,15
OEUFS PLEIN AIR X6    3,20 A
REMISE FIDELITE      -0,50
SOUS-TOTAL            8,49
TOTAL                 7,99
CB                    7,99
TVA 5,5%              0,42
MERCI DE VOTRE VISITE
''';
    expect(ticketLines(ocr).split('\n'), [
      'Tomates grappe 2,49',
      '2 Lait demi ecreme 1l 2,30',
      'Oeufs plein air x6 3,20',
    ]);
    // Le prix suit l'aliment jusqu'à la cuisine et au suivi des prix.
    final drafts = parseLines(ticketLines(ocr));
    expect(drafts.map((d) => (d.name, d.quantity, d.priceCents)), [
      ('Tomates grappe', 1.0, 249),
      ('Lait demi ecreme 1l', 2.0, 230),
      ('Oeufs plein air x6', 1.0, 320),
    ]);
  });

  test('dictée : nombres en lettres, « et », litres', () {
    final lines = speechLines(
      'Deux tomates, un litre de lait et une douzaine d’œufs',
    );
    expect(lines.split('\n'), ['2 tomates', '1 l lait', '12 d’œufs']);
    final drafts = parseLines(lines);
    expect(drafts.map((d) => (d.name, d.quantity, d.unit)), [
      ('Tomates', 2.0, 'pièces'),
      ('Lait', 1.0, 'L'),
      ('Œufs', 12.0, 'pièces'),
    ]);
  });
}
