import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

Recipe _r(String id, List<String> needs, {List<String> tags = const []}) =>
    Recipe(
      id: id,
      title: id,
      minutes: 10,
      servings: 2,
      kcalPerServing: 400,
      tags: tags,
      ingredients: [for (final n in needs) Ingredient(n, 2, 'pièce')],
      steps: const [],
    );

Lot _lot(String name, double q, {String unit = 'pièce'}) => Lot.fromJson({
  'id': name,
  'name': name,
  'quantity': q,
  'unit': unit,
  'added': '2026-11-30',
});

void main() {
  final now = DateTime(2026, 12, 3);
  final lots = [
    _lot('oeufs', 6),
    _lot('tomate', 3),
    _lot('lait', 1, unit: 'L'),
  ];
  final recipes = [
    _r('omelette', ['oeufs'], tags: ['rapide']),
    _r('chakchouka', ['oeufs', 'tomate', 'poivron']),
    _r('gratin', ['pomme de terre', 'lait', 'fromage', 'creme', 'oignon']),
    _r('salade', ['tomate', 'oeufs'], tags: ['froid']),
  ];

  test('avec ce que j’ai : seulement les recettes sans achat', () {
    final ids = recipesFor(
      RecipeMode.have,
      recipes,
      lots,
      now,
    ).map((f) => f.recipe.id);
    expect(ids, containsAll(['omelette', 'salade']));
    expect(ids, isNot(contains('chakchouka')));
  });

  test('quelques achats : un à trois manquants, le moins d’abord', () {
    final got = recipesFor(RecipeMode.few, recipes, lots, now);
    expect(got.map((f) => f.recipe.id), ['chakchouka']);
    expect(got.single.missing.single.name, 'poivron');
  });

  test('découvrir : ce qu’on vient de manger passe après', () {
    final meals = [
      MealLog(
        id: 'm',
        recipeId: 'omelette',
        date: DateTime(2026, 12, 2),
        portionsEaten: 2,
        portionsLeft: 0,
      ),
    ];
    final got = recipesFor(
      RecipeMode.discover,
      recipes,
      lots,
      now,
      meals: meals,
    );
    expect(got.last.recipe.id, 'omelette');
    expect(got, hasLength(recipes.length));
  });

  test('ce qu’il restera après la recette', () {
    final left = leftoversAfter(recipes[1], 2, lots, now);
    final oeufs = left.firstWhere((l) => l.lot.name == 'oeufs');
    expect(oeufs.left, 4);
    expect(oeufs.known, isTrue);
    final tomate = left.firstWhere((l) => l.lot.name == 'tomate');
    expect(tomate.left, 1);
    // Unité différente : on ne devine pas.
    final gratin = leftoversAfter(
      _r('g', ['lait']).copyWithUnit('mL'),
      2,
      lots,
      now,
    );
    expect(gratin.single.known, isFalse);
  });
}

extension on Recipe {
  Recipe copyWithUnit(String unit) => Recipe(
    id: id,
    title: title,
    minutes: minutes,
    servings: servings,
    kcalPerServing: kcalPerServing,
    ingredients: [for (final i in ingredients) Ingredient(i.name, 200, unit)],
    steps: steps,
  );
}
