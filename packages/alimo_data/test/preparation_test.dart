import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<FoodAction> fresh() async {
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4),
    );
    await a.init();
    await a.addLots([
      LotDraft(
        name: 'Tomates concassées',
        quantity: 2,
        unit: 'boîtes',
        zone: Zone.placard,
        gtin: '3560070000001',
        lotNumber: 'L123',
        expiry: DateTime(2027, 6),
        priceCents: 180,
      ),
      const LotDraft(
        name: 'Beurre',
        quantity: 250,
        unit: 'g',
        allergens: ['lait'],
        priceCents: 250,
      ),
    ]);
    return a;
  }

  Lot named(FoodAction a, String n) =>
      a.state.lots.firstWhere((l) => l.name == n);

  test(
    'une préparation garde ses origines, ses allergènes, sa valeur',
    () async {
      final a = await fresh();
      final id = await a.makePreparation(
        name: 'Sauce tomate maison',
        quantity: 4,
        unit: 'portions',
        zone: Zone.frigo,
        uses: {named(a, 'Tomates concassées').id: 1, named(a, 'Beurre').id: 50},
      );
      final prep = a.lot(id)!;
      expect(prep.madeFrom.map((o) => o.name), [
        'Tomates concassées',
        'Beurre',
      ]);
      expect(prep.madeFrom.first.lotNumber, 'L123');
      expect(prep.allergens, ['lait']);
      expect(prep.expiry, DateTime(2026, 12, 7));
      expect(prep.priceCents, 90 + 50);
      expect(named(a, 'Tomates concassées').quantity, 1);
      expect(named(a, 'Beurre').quantity, 200);
      // Survit à l'aller-retour de la mémoire du foyer.
      final again = Lot.fromJson(prep.toJson());
      expect(again.madeFrom.first.gtin, '3560070000001');
      expect(again.madeFrom.first.expiry, DateTime(2027, 6));
    },
  );

  test('un lot utilisé en entier disparaît de la cuisine', () async {
    final a = await fresh();
    final beurre = named(a, 'Beurre');
    await a.makePreparation(
      name: 'Beurre clarifié',
      quantity: 1,
      unit: 'pots',
      zone: Zone.frigo,
      uses: {beurre.id: 250},
    );
    expect(a.lot(beurre.id), isNull);
  });

  test('le rappel d’un ingrédient concerne la préparation', () async {
    final a = await fresh();
    final id = await a.makePreparation(
      name: 'Sauce',
      quantity: 4,
      unit: 'portions',
      zone: Zone.congelateur,
      uses: {named(a, 'Tomates concassées').id: 2},
    );
    final recall = Recall(
      id: 'r1',
      title: 'Tomates concassées',
      brand: 'X',
      published: DateTime(2026, 12, 4),
      reason: 'Corps étranger',
      url: '',
      identification: 'Lots L123 et L124',
      gtin: '3560070000001',
    );
    expect(matchRecallWithOrigins(recall, a.lot(id)!), RecallFit.yourLot);
    expect(matchRecall(recall, a.lot(id)!), isNull);
  });
}
