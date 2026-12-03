import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

void main() {
  test('prix au kilo, au litre, à la pièce', () {
    expect(unitPrice(250, 500, 'g'), (cents: 500, per: 'kg'));
    expect(unitPrice(120, 1, 'L'), (cents: 120, per: 'L'));
    expect(unitPrice(90, 25, 'cL'), (cents: 360, per: 'L'));
    expect(unitPrice(300, 6, 'pièces'), (cents: 50, per: 'pièce'));
  });

  test('conversion : grammes et kilos oui, grammes et pièces non', () {
    expect(convertRatio(250, 'g', 1, 'kg'), 0.25);
    expect(convertRatio(20, 'cL', 1, 'L'), closeTo(0.2, 1e-9));
    expect(convertRatio(2, 'pièces', 500, 'g'), isNull);
  });

  final purchases = [
    Purchase(
      id: 'a',
      date: DateTime(2026, 11, 20),
      totalCents: 500,
      items: const [],
      lines: const [
        PurchaseLine(name: 'Pâtes', quantity: 500, unit: 'g', priceCents: 99),
        PurchaseLine(
          name: 'Œufs',
          quantity: 6,
          unit: 'pièces',
          priceCents: 240,
        ),
      ],
    ),
    Purchase(
      id: 'b',
      date: DateTime(2026, 11, 27),
      totalCents: 300,
      items: const [],
      lines: const [
        PurchaseLine(
          name: 'Œufs',
          quantity: 12,
          unit: 'pièces',
          priceCents: 420,
        ),
      ],
    ),
  ];

  test('carnet : le dernier prix payé gagne', () {
    final book = PriceBook.from(purchases: purchases);
    expect(book.lastFor('oeufs')?.cents, 420);
    expect(PriceBook.history('Œufs', purchases).map((p) => p.cents), [
      240,
      420,
    ]);
  });

  test('coût d’une recette et par portion', () {
    final book = PriceBook.from(purchases: purchases);
    const recipe = Recipe(
      id: 'r',
      title: 'Pâtes et œufs',
      minutes: 10,
      servings: 2,
      kcalPerServing: 500,
      ingredients: [
        Ingredient('Pâtes', 250, 'g'),
        Ingredient('Œufs', 4, 'pièces'),
        Ingredient('Ciboulette', 1, 'botte', optional: true),
      ],
      steps: [],
    );
    final c = recipeCost(recipe, 2, const [], book);
    // 250 g à 0,99 € les 500 g + 4 œufs à 4,20 € les 12.
    expect(c.cents, 50 + 140);
    expect(c.perServing, 95);
    expect(c.complete, isTrue);
  });

  test('pertes valorisées et part consommée', () {
    final s = wasteSummary(
      [
        LotOutcome(
          lotId: '1',
          name: 'Salade',
          kind: OutcomeKind.lost,
          date: DateTime(2026, 12, 2),
          quantity: 1,
          unit: 'pièce',
          valueCents: 150,
        ),
        LotOutcome(
          lotId: '2',
          name: 'Lait',
          kind: OutcomeKind.eaten,
          date: DateTime(2026, 12, 2),
          quantity: 1,
          unit: 'L',
          valueCents: 450,
        ),
      ],
      DateTime(2026, 12),
      DateTime(2026, 12, 31),
    );
    expect(s.lostCents, 150);
    expect(s.usedShare, 0.75);
  });

  test('valeur d’une partie d’un lot', () {
    final lot = Lot.fromJson({
      'id': 'x',
      'name': 'Riz',
      'quantity': 1000,
      'unit': 'g',
      'added': '2026-11-01',
      'priceCents': 200,
      'boughtQuantity': 1000,
    });
    expect(lot.valueOf(250), 50);
  });
}
