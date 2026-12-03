import 'dart:io';

import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final table = FoodTable.parse(
    File('../../apps/alimo/assets/content/ciqual.json').readAsStringSync(),
  );

  test('la table Ciqual est chargée avec sa source', () {
    expect(table.foods.length, greaterThan(3000));
    expect(table.source, contains('Ciqual'));
  });

  test('un nom de lot trouve son aliment brut', () {
    final cases = {
      'Tomates': 'Tomate, crue',
      'Œufs': 'Oeuf, cru',
      'Riz basmati': 'Riz basmati',
      'Beurre doux': 'Beurre a 82',
      'Lait demi-écrémé': 'Lait demi-écrémé',
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      final f = table.match(key);
      expect(f, isNotNull, reason: key);
      expect(
        foldName(f!.name),
        startsWith(foldName(value)),
        reason: '$key → ${f.name}',
      );
    }
    expect(table.match('zzz inconnu'), isNull);
    expect(table.match('Tomates')!.per100g['energy-kcal'], closeTo(19.3, 0.1));
  });
}
