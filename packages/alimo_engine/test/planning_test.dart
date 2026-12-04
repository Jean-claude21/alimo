import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

final _now = DateTime(2026, 12, 4, 9);

Lot _lot(String name, double q, String unit) => Lot(
  id: name,
  name: name,
  quantity: q,
  unit: unit,
  zone: Zone.frigo,
  added: _now,
  lastSeen: _now,
);

Recipe _recipe(String id, List<Ingredient> ingredients, {int minutes = 30}) =>
    Recipe(
      id: id,
      title: id,
      minutes: minutes,
      servings: 2,
      kcalPerServing: 400,
      ingredients: ingredients,
      steps: const [],
    );

PlannedMeal _meal(String recipe, int inDays, {String slot = 'soir'}) =>
    PlannedMeal(
      id: '$recipe$inDays$slot',
      recipeId: recipe,
      day: dayOf(_now).add(Duration(days: inDays)),
      servings: 2,
      slot: slot,
    );

void main() {
  final omelette = _recipe('omelette', const [
    Ingredient('Œufs', 4, 'pièces'),
    Ingredient('Ciboulette', 1, 'botte', optional: true),
  ], minutes: 10);
  final gratin = _recipe('gratin', const [
    Ingredient('Œufs', 4, 'pièces'),
    Ingredient('Lait', 500, 'mL'),
    Ingredient('Pommes de terre', 800, 'g'),
  ]);
  final recipes = [omelette, gratin];

  test('le stock s’épuise d’un repas à l’autre', () {
    final needs = planNeeds(
      [_meal('omelette', 0), _meal('gratin', 1)],
      recipes,
      [_lot('Œufs', 6, 'pièces'), _lot('Lait', 1, 'L')],
      _now,
    );
    final oeufs = needs.firstWhere((n) => n.name == 'Œufs');
    expect(oeufs.quantity, 2);
    expect(oeufs.level, NeedLevel.essential);
    expect(oeufs.meals, ['gratin']);
    expect(needs.any((n) => n.name == 'Lait'), isFalse);
    expect(needs.firstWhere((n) => n.name == 'Pommes de terre').quantity, 800);
    expect(
      needs.firstWhere((n) => n.name == 'Ciboulette').level,
      NeedLevel.optional,
    );
  });

  test('indispensable bientôt, recommandé plus tard, cumulé', () {
    final needs = planNeeds(
      [_meal('gratin', 5), _meal('gratin', 1, slot: 'midi')],
      recipes,
      const [],
      _now,
    );
    final oeufs = needs.firstWhere((n) => n.name == 'Œufs');
    expect(oeufs.quantity, 8);
    expect(oeufs.level, NeedLevel.essential);
    expect(oeufs.firstDay, dayOf(_now).add(const Duration(days: 1)));
    final later = planNeeds([_meal('gratin', 5)], recipes, const [], _now);
    expect(later.first.level, NeedLevel.recommended);
  });

  test('les repas passés ne comptent pas', () {
    expect(planNeeds([_meal('gratin', -1)], recipes, const [], _now), isEmpty);
  });

  test('paquets au format habituel, et ce qu’il en restera', () {
    final usual = PricePoint('Pâtes', 99, 500, 'g', _now);
    expect(packsFor(300, 'g', usual), (packs: 1, leftover: 200));
    expect(packsFor(1, 'kg', usual), (packs: 2, leftover: 0));
    expect(packsFor(2, 'pièces', usual), isNull);
  });

  test('repli d’un soir pressé : rapide et faisable', () {
    final ranked = rankRecipes(recipes, [_lot('Œufs', 6, 'pièces')], _now);
    expect(lateFallback(ranked)?.recipe.id, 'omelette');
    expect(lateFallback(ranked, maxMinutes: 5), isNull);
  });

  test('autonomie : le stock s’épuise, une recette deux fois au plus', () {
    final lots = [_lot('Œufs', 12, 'pièces')];
    expect(mealsFromStock([omelette], lots, _now, people: 2), 2);
    expect(
      mealsFromStock([omelette], [_lot('Œufs', 6, 'pièces')], _now, people: 2),
      1,
    );
    expect(mealsFromStock([gratin], lots, _now, people: 2), 0);
  });
}
