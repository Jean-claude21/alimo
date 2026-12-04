import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

final _now = DateTime(2026, 12, 4, 9);

Recipe _r(String id, List<Ingredient> ing) => Recipe(
  id: id,
  title: id,
  minutes: 20,
  servings: 2,
  kcalPerServing: 400,
  ingredients: ing,
  steps: const [],
);

void main() {
  final pates = _r('pates', const [
    Ingredient('Pâtes', 200, 'g'),
    Ingredient('Tomates', 400, 'g'),
  ]);
  final saumon = _r('saumon', const [
    Ingredient('Saumon', 300, 'g'),
    Ingredient('Riz', 150, 'g'),
  ]);
  final mystere = _r('mystere', const [Ingredient('Truffe', 20, 'g')]);
  final book = PriceBook.from(
    purchases: [
      Purchase(
        id: 'p',
        date: DateTime(2026, 11, 20),
        totalCents: 0,
        items: const [],
        lines: const [
          PurchaseLine(
            name: 'Pâtes',
            quantity: 500,
            unit: 'g',
            priceCents: 100,
          ),
          PurchaseLine(
            name: 'Tomates',
            quantity: 1,
            unit: 'kg',
            priceCents: 300,
          ),
          PurchaseLine(
            name: 'Saumon',
            quantity: 300,
            unit: 'g',
            priceCents: 900,
          ),
          PurchaseLine(name: 'Riz', quantity: 1, unit: 'kg', priceCents: 200),
        ],
      ),
    ],
  );
  List<RecipeFit> fits(List<Recipe> r) => rankRecipes(r, const [], _now);

  test('le moins cher d’abord, les recettes sans prix en dernier', () {
    final plan = composeBudget(
      const BudgetRequest(budgetCents: 5000, days: 3, people: 2),
      fits([saumon, pates, mystere]),
      const [],
      book,
      _now,
    );
    expect(plan.complete, isTrue);
    expect(plan.meals.first.recipeId, 'pates');
    expect(plan.meals.map((m) => m.recipeId), ['pates', 'saumon', 'pates']);
    expect(plan.cost.unpriced, isEmpty);
    expect(plan.withinBudget, isTrue);
  });

  test('on paie des paquets entiers', () {
    final needs = [
      PlanNeed('Pâtes', 600, 'g', NeedLevel.essential, const ['x'], _now),
    ];
    expect(basketCost(needs, book).cents, 200);
  });

  test('budget trop serré : on explique avec des variantes qui tiennent', () {
    const request = BudgetRequest(
      budgetCents: 500,
      days: 4,
      people: 2,
      slots: ['midi', 'soir'],
    );
    final candidates = fits([saumon, pates]);
    final plan = composeBudget(request, candidates, const [], book, _now);
    expect(plan.withinBudget, isFalse);
    final alt = budgetAlternatives(plan, candidates, const [], book, _now);
    expect(alt, isNotEmpty);
    expect(alt.every((p) => p.withinBudget), isTrue);
  });

  test('un achat sans prix est signalé, pas inventé', () {
    final plan = composeBudget(
      const BudgetRequest(budgetCents: 5000, days: 1, people: 2),
      fits([mystere]),
      const [],
      book,
      _now,
    );
    expect(plan.cost.unpriced, ['Truffe']);
    expect(plan.cost.reliable, isFalse);
  });
}
