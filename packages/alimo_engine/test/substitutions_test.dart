import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

Lot _lot(String name) => Lot.fromJson({
  'id': name,
  'name': name,
  'quantity': 1,
  'added': '2026-11-30',
});

void main() {
  final now = DateTime(2026, 12, 3);
  final table = SubstitutionTable.fromJson([
    {
      'for': 'Crème fraîche',
      'use': ['Fromage blanc', 'Yaourt nature'],
      'note': 'même quantité',
    },
  ]);

  test('propose un remplaçant présent, dans l’ordre du registre', () {
    final got = table.inStock(const Ingredient('Crème fraîche', 20, 'cL'), [
      _lot('Yaourt nature'),
      _lot('Fromage blanc'),
    ], now);
    expect(got.map((s) => s.lot.name), ['Fromage blanc', 'Yaourt nature']);
    expect(got.first.note, 'même quantité');
  });

  test('rien si aucun remplaçant n’est dans la cuisine', () {
    expect(
      table.inStock(const Ingredient('Crème fraîche', 1, 'cL'), [
        _lot('Lait'),
      ], now),
      isEmpty,
    );
  });

  test(
    'que faire avec un lot : recettes qui l’utilisent, faisables d’abord',
    () {
      Recipe r(String id, List<String> needs) => Recipe(
        id: id,
        title: id,
        minutes: 10,
        servings: 2,
        kcalPerServing: 300,
        ingredients: [for (final n in needs) Ingredient(n, 1, 'pièce')],
        steps: const [],
      );
      final banane = _lot('Bananes');
      final got = recipesWith(
        banane,
        [
          r('cake', ['Bananes', 'Farine', 'Sucre']),
          r('smoothie', ['Bananes']),
          r('omelette', ['Œufs']),
        ],
        [banane],
        now,
      );
      expect(got.map((f) => f.recipe.id), ['smoothie', 'cake']);
    },
  );
}
