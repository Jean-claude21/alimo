import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 3, 9);

  Lot lot(
    String id,
    String name,
    DateTime expiry, {
    String gtin = '',
    String lotNumber = '',
  }) => Lot(
    id: id,
    name: name,
    quantity: 1,
    unit: 'pièces',
    zone: Zone.frigo,
    added: DateTime(2026, 12),
    lastSeen: DateTime(2026, 12),
    dateKind: DateKind.dlc,
    expiry: expiry,
    gtin: gtin,
    lotNumber: lotNumber,
  );

  test('un message par jour, chaque aliment deux fois au plus', () {
    final s = Household(
      lots: [
        lot('a', 'Lait', DateTime(2026, 12, 4)),
        lot('b', 'Steak', DateTime(2026, 12, 7)),
      ],
    );
    final plan = planNotifications(s, now);
    expect([for (final p in plan) p.at.day], [3, 4, 5, 7]);
    expect(plan.first.title, 'À utiliser : Lait');
    expect(plan.first.body, 'Lait (demain)');
    expect(plan.first.at.hour, 18);
    expect(plan[1].body, 'Lait (aujourd’hui)');
    expect(plan[2].body, 'Steak (dans 2 jours)');
    expect(plan.last.payload, 'lot:b');
  });

  test('rappels de dates coupés : rien', () {
    final s = Household(
      lots: [lot('a', 'Lait', DateTime(2026, 12, 4))],
      alerts: const AlertSettings(dateReminders: false),
    );
    expect(planNotifications(s, now), isEmpty);
  });

  test('rappel produit : par numéro de lot, plage ou date', () {
    Recall r(String ident) => Recall(
      id: '1',
      title: 'Fromage',
      brand: 'X',
      published: DateTime(2026, 12),
      reason: 'Listeria',
      url: '',
      identification: ident,
      gtin: '3250390000001',
    );
    final mine = lot(
      'a',
      'Fromage',
      DateTime(2026, 12, 20),
      gtin: '3250390000001',
      lotNumber: 'L 2345',
    );
    expect(matchRecall(r(r'3250390000001$L2345$'), mine), RecallFit.yourLot);
    expect(matchRecall(r(r'3250390000001$L9999$'), mine), RecallFit.otherLot);
    expect(
      matchRecall(r(r'3250390000001$$DLC 20/12/2026'), mine),
      RecallFit.yourLot,
    );
    final numeric = lot(
      'b',
      'Fromage',
      DateTime(2026, 12, 21),
      gtin: '3250390000001',
      lotNumber: '300',
    );
    expect(
      matchRecall(r(r'3250390000001$299 à 331 inclus$'), numeric),
      RecallFit.yourLot,
    );
    final unknown = lot(
      'c',
      'Fromage',
      DateTime(2026, 12, 21),
      gtin: '3250390000001',
    );
    expect(matchRecall(r(r'3250390000001$L1$'), unknown), RecallFit.checkLot);
    final other = lot('d', 'Lait', DateTime(2026, 12, 21), gtin: '111');
    expect(matchRecall(r(''), other), isNull);
  });
}
