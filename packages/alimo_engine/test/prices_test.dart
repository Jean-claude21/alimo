import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

Purchase _buy(String id, DateTime d, String store, List<PurchaseLine> lines) =>
    Purchase(
      id: id,
      date: d,
      totalCents: 0,
      items: const [],
      lines: lines,
      store: store,
    );

void main() {
  final purchases = [
    _buy('a', DateTime(2026, 9, 5), 'Lidl', const [
      PurchaseLine(name: 'Lait', quantity: 1, unit: 'L', priceCents: 100),
      PurchaseLine(name: 'Riz', quantity: 1, unit: 'kg', priceCents: 200),
    ]),
    _buy('b', DateTime(2026, 10, 10), 'Carrefour', const [
      PurchaseLine(
        name: 'Lait demi-écrémé',
        quantity: 1,
        unit: 'L',
        priceCents: 125,
      ),
      PurchaseLine(name: 'Riz', quantity: 500, unit: 'g', priceCents: 130),
    ]),
    _buy('c', DateTime(2026, 11, 20), 'Carrefour', const [
      PurchaseLine(name: 'Lait', quantity: 6, unit: 'L', priceCents: 690),
    ]),
  ];

  test('un suivi par aliment, le dernier acheté d’abord', () {
    final t = priceTracks(purchases);
    expect(t.map((x) => x.name), ['Lait', 'Riz']);
    expect(t.first.points, hasLength(3));
  });

  test('variation du prix au litre, du premier au dernier achat', () {
    final lait = trackFor('lait', priceTracks(purchases))!;
    expect(lait.last.perUnit, (cents: 115, per: 'L'));
    expect(lait.change, closeTo(0.15, 1e-9));
    final riz = trackFor('riz', priceTracks(purchases))!;
    expect(riz.change, closeTo(0.30, 1e-9));
  });

  test('le magasin le moins cher, seulement s’il l’est vraiment', () {
    final lait = trackFor('lait', priceTracks(purchases))!;
    expect(lait.stores.map((s) => s.store), ['Lidl', 'Carrefour']);
    expect(lait.cheaperElsewhere?.store, 'Lidl');
    final seul = priceTracks([purchases.first]).first;
    expect(seul.change, isNull);
    expect(seul.cheaperElsewhere, isNull);
  });

  test('un lot chiffré hors passage en caisse compte, sans doublon', () {
    final lot = Lot(
      id: 'l',
      name: 'Beurre',
      quantity: 250,
      unit: 'g',
      zone: Zone.frigo,
      added: DateTime(2026, 11, 2),
      lastSeen: DateTime(2026, 11, 2),
      priceCents: 250,
      boughtQuantity: 250,
    );
    final t = priceTracks(purchases, lots: [lot]);
    expect(trackFor('beurre', t)?.last.perUnit, (cents: 1000, per: 'kg'));
  });

  test('comparer la liste entre magasins sur les mêmes articles', () {
    const items = [
      ShoppingItem(id: '1', name: 'Lait', quantity: 2, unit: 'L'),
      ShoppingItem(id: '2', name: 'Riz', quantity: 1, unit: 'kg'),
      ShoppingItem(id: '3', name: 'Sel', quantity: 1, unit: 'kg'),
    ];
    final b = compareBaskets(items, purchases);
    expect(b.map((x) => x.store), ['Lidl', 'Carrefour']);
    expect(b.first.cents, 400);
    expect(b.last.cents, 230 + 260);
    expect(b.first.priced, 2);
    expect(b.first.total, 3);
    expect(compareBaskets(items, [purchases.first]), isEmpty);
  });
}
