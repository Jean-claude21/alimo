import 'dart:convert';
import 'dart:io';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final table = FoodTable.parse(
    File('../../apps/alimo/assets/content/ciqual.json').readAsStringSync(),
  );
  final recipes = {
    for (final r in jsonDecode(
      File('../../apps/alimo/assets/content/recipes.json').readAsStringSync(),
    ) as List)
      (r as Map)['id'] as String: Recipe.fromJson(r.cast<String, Object?>()),
  };

  test('les ingrédients de cuisine trouvent le bon aliment Ciqual', () {
    expect(foodFor('Pâtes', table)?.name, 'Pâtes sèches standard, crues');
    expect(foodFor('Huile', table)?.name, 'Huile de tournesol');
    expect(foodFor('Tomates concassées', table)?.name, contains('appertis'));
    expect(foodFor('Pâte d’arachide', table)?.name, contains('arachide'));
    expect(foodFor('Tomates', table)?.name, 'Tomate, crue');
  });

  test('poids : unités de cuisine et pièces courantes', () {
    expect(gramsOf(const Ingredient('Lait', 25, 'cL')), 250);
    expect(gramsOf(const Ingredient('Huile', 2, 'c. à soupe')), 30);
    expect(gramsOf(const Ingredient('Oignons', 2, 'pièces')), 200);
    expect(gramsOf(const Ingredient('Bananes plantain', 1, 'pièces')), 250);
    expect(gramsOf(const Ingredient('Truc inconnu', 1, 'pièces')), isNull);
  });

  test('toutes les recettes d’Alimo sont estimées sur au moins 80 %', () {
    for (final r in recipes.values) {
      final n = nutritionOf(r, table);
      expect(n.coverage, greaterThanOrEqualTo(0.8), reason: r.id);
      expect(n.kcal, isNotNull, reason: r.id);
      expect(n.kcal, inInclusiveRange(60, 1000), reason: r.id);
    }
  });

  test('familles : le thiéboudienne a poisson, féculents, légumes', () {
    final n = nutritionOf(recipes['thieboudienne']!, table);
    expect(
      n.families,
      containsAll([
        FoodFamily.poisson,
        FoodFamily.feculents,
        FoodFamily.legumes,
      ]),
    );
    expect(n.families, isNot(contains(FoodFamily.viande)));
  });

  test('l’huile de friture compte pour ce que l’aliment absorbe', () {
    final fried = nutritionOf(recipes['accras-niebe']!, table).kcal!;
    expect(fried, lessThan(600));
  });

  test('une semaine de repas en repères', () {
    final now = DateTime(2026, 12, 4);
    MealLog meal(String id, int daysAgo) => MealLog(
      id: '$id$daysAgo',
      recipeId: id,
      date: now.subtract(Duration(days: daysAgo)),
      portionsEaten: 2,
      portionsLeft: 0,
    );
    final w = weekBalance(
      [
        meal('thieboudienne', 1),
        meal('dahl-lentilles', 2),
        meal('carbonara', 3),
        meal('mafe', 12),
      ],
      (id) => recipes[id],
      table,
      now,
    );
    expect(w.meals, 3);
    expect(w.counted, 3);
    expect(w.withFamily[FoodFamily.poisson], 1);
    expect(w.withFamily[FoodFamily.legumineuses], 1);
    expect(w.kcalPerPortion, isNotNull);
  });
}
