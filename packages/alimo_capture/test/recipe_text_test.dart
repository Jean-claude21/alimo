import 'package:alimo_capture/alimo_capture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('une recette avec sections devient titre, ingrédients, étapes', () {
    final r = parseRecipeText('''
Sauce gombo de maman
Pour 6 personnes
Préparation : 20 min
Cuisson : 1 h
Ingrédients
- 500 g de bœuf
- 300 g de gombos
- 2 c. à soupe d'huile de palme
- 1/2 cube de bouillon
- Sel
Préparation
1. Coupe les gombos en rondelles.
2. Fais revenir la viande puis laisse mijoter 45 min.
3. Sers avec du riz.
''', id: 'x');
    expect(r.title, 'Sauce gombo de maman');
    expect(r.servings, 6);
    expect(r.minutes, 80);
    expect(r.personal, isTrue);
    expect(r.ingredients.map((i) => i.name), [
      'Bœuf',
      'Gombos',
      'Huile de palme',
      'Cube de bouillon',
      'Sel',
    ]);
    expect(r.ingredients[0].quantity, 500);
    expect(r.ingredients[0].unit, 'g');
    expect(r.ingredients[2].unit, 'c. à soupe');
    expect(r.ingredients[3].quantity, 0.5);
    expect(r.ingredients[4].unit, 'au goût');
    expect(r.ingredients[4].optional, isTrue);
    expect(r.steps, hasLength(3));
    expect(r.steps[1].timerMinutes, 45);
  });

  test('sans sections : les lignes chiffrées courtes sont des ingrédients', () {
    final r = parseRecipeText('''
Omelette du dimanche
3 œufs
deux tomates
Bats les œufs avec une pincée de sel.
Fais cuire 5 min à feu doux.
''', id: 'y');
    expect(r.title, 'Omelette du dimanche');
    expect(r.ingredients.map((i) => (i.name, i.quantity)), [
      ('Œufs', 3),
      ('Tomates', 2),
    ]);
    expect(r.steps, hasLength(2));
    expect(r.minutes, 15);
    expect(r.servings, 4);
  });

  test('minutesIn additionne heures et minutes', () {
    expect(minutesIn('1 h 15'), 75);
    expect(minutesIn('20 min puis 10 minutes'), 30);
  });
}
