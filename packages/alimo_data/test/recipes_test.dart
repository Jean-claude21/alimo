import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

const _mine = Recipe(
  id: 'perso-1',
  title: 'Yassa de tata Awa',
  minutes: 90,
  servings: 4,
  kcalPerServing: 0,
  image: 'data:image/jpeg;base64,AAAA',
  tags: ['monde'],
  personal: true,
  note: 'Sans piment pour les petits',
  ingredients: [
    Ingredient('Poulet', 1, 'pièces'),
    Ingredient('Sel', 1, 'au goût', optional: true),
  ],
  steps: [RecipeStep('Fais mariner 2 h.', timerMinutes: 120)],
);

void main() {
  test('une recette du foyer fait l’aller-retour avec la mémoire', () {
    final h = Household.fromJson(const Household(recipes: [_mine]).toJson());
    final r = h.recipes.single;
    expect(r.personal, isTrue);
    expect(r.note, 'Sans piment pour les petits');
    expect(r.image, startsWith('data:'));
    expect(r.ingredients.last.optional, isTrue);
    expect(r.steps.single.timerMinutes, 120);
  });

  test('deux téléphones ajoutent chacun une recette : les deux restent', () {
    final base = const Household().toJson();
    final local = const Household(recipes: [_mine]).toJson();
    final other = Recipe.fromJson({
      ..._mine.toJson(),
      'id': 'perso-2',
      'title': 'Alloco du samedi',
    });
    final remote = Household(recipes: [other]).toJson();
    final merged = Household.fromJson(mergeHousehold(base, local, remote));
    expect(merged.recipes.map((r) => r.id).toSet(), {'perso-1', 'perso-2'});
  });
}
