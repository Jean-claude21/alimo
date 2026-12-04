import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

Recipe r(
  String title,
  List<String> steps, {
  List<String> equipment = const [],
}) => Recipe(
  id: title,
  title: title,
  minutes: 10,
  servings: 2,
  kcalPerServing: 0,
  ingredients: const [],
  steps: [for (final s in steps) RecipeStep(s)],
  equipment: equipment,
);

void main() {
  test('les mots des étapes disent l’équipement', () {
    expect(equipmentFor(r('Gratin', ['Enfourne 20 min.', 'Mixe la sauce.'])), {
      'four',
      'mixeur',
    });
    expect(equipmentFor(r('Compote', ['Écrase à la fourchette.'])), isEmpty);
  });

  test('une recette qui déclare son équipement fait foi', () {
    expect(
      equipmentFor(
        r('Attiéké', ['Grille au four ou à la poêle.'], equipment: ['plaques']),
      ),
      {'plaques'},
    );
  });

  test('rien de déclaré par le foyer : rien ne manque', () {
    final g = r('Gratin', ['Enfourne.']);
    expect(missingEquipment(g, {}), isEmpty);
    expect(missingEquipment(g, {'plaques'}), {'four'});
    expect(missingCaption({'four'}), 'Il faut un four');
    expect(
      missingCaption({'four', 'friteuse'}),
      'Il faut un four et une friteuse',
    );
  });
}
