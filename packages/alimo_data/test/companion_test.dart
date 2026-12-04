import 'dart:io';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 4, 10);
  final guide = CareGuide.parse(
    File('../../apps/alimo/assets/content/conservation.json')
        .readAsStringSync(),
  );
  Lot lot(String name, {DateTime? expiry, DateKind kind = DateKind.dlc}) => Lot(
    id: name,
    name: name,
    quantity: 2,
    unit: 'pièces',
    zone: Zone.frigo,
    added: now,
    lastSeen: now,
    expiry: expiry,
    dateKind: expiry == null ? DateKind.none : kind,
  );
  final lots = [
    lot('Yaourt nature', expiry: DateTime(2026, 12, 2)),
    lot('Biscuits', expiry: DateTime(2026, 11, 20), kind: DateKind.ddm),
    lot('Jambon', expiry: DateTime(2026, 12, 6)),
  ];
  CompanionAnswer ask(String q) => answer(
    q,
    lots: lots,
    suggested: rankRecipes(const [], lots, now),
    now: now,
    guide: guide,
  );

  test('les intentions du quotidien', () {
    expect(intentOf('Puis-je encore manger le yaourt ?'), Intent.canEat);
    expect(intentOf('Où ranger les champignons ?'), Intent.store);
    expect(intentOf('Qu’est-ce qui doit partir ?'), Intent.soon);
    expect(intentOf('Il me reste du jambon ?'), Intent.stock);
    expect(intentOf('Ajoute du lait à la liste'), Intent.add);
    expect(intentOf('Quoi faire avec mes tomates ?'), Intent.cook);
  });

  test('DLC dépassée : non, sans détour', () {
    final a = ask('Est-ce que le yaourt est encore bon ?');
    expect(a.warn, isTrue);
    expect(a.text, startsWith('Non'));
  });

  test('DDM dépassée : repère de qualité, pas de sécurité', () {
    final a = ask('Les biscuits sont périmés ?');
    expect(a.warn, isFalse);
    expect(a.text, contains('encore consommable'));
  });

  test('date à venir : oui, jusqu’à quand', () {
    expect(ask('Le jambon est encore bon ?').text, contains('jusqu’au 06/12'));
  });

  test('ranger : le registre de conservation répond', () {
    final a = ask('Où ranger les champignons ?');
    expect(a.intent, Intent.store);
    expect(a.text, isNotEmpty);
  });

  test('ajouter aux courses : demande confirmation', () {
    expect(
      ask('Ajoute du lait demi-écrémé à la liste').toAdd,
      'Lait demi-écrémé',
    );
  });

  test('à finir en premier', () {
    expect(ask('Qu’est-ce qui doit partir ?').text, contains('Yaourt nature'));
  });
}
