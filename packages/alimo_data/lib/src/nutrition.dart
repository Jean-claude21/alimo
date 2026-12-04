import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/src/foods.dart';

// Spec 011 · Équilibre : des repères tirés de la table Ciqual (Anses), en
// phrases et en familles d'aliments, jamais un diagnostic. Chaque estimation
// dit sur quelle part des ingrédients elle repose.

/// Familles d'aliments utilisées pour les repères de la semaine.
enum FoodFamily {
  legumes('légumes'),
  fruits('fruits'),
  feculents('féculents'),
  legumineuses('légumineuses'),
  poisson('poisson'),
  viande('viande'),
  oeufs('œufs'),
  laitiers('produits laitiers');

  new(this.label);
  final String label;

  /// Famille d'un groupe Ciqual, ou null (sauces, matières grasses…).
  static FoodFamily? ofGroup(String group) => switch (group) {
    'légumes' || 'salades composées et crudités' || 'algues' => legumes,
    'fruits' => fruits,
    'pâtes, riz et céréales' ||
    'pains et assimilés' ||
    'pommes de terre et autres tubercules' ||
    'céréales de petit-déjeuner' => feculents,
    'légumineuses' => legumineuses,
    'poissons crus' ||
    'poissons cuits' ||
    'produits à base de poissons et produits de la mer' ||
    'mollusques et crustacés crus' ||
    'mollusques et crustacés cuits' => poisson,
    'viandes crues' ||
    'viandes cuites' ||
    'charcuteries et assimilés' ||
    'autres produits à base de viande' => viande,
    'œufs' => oeufs,
    'laits' ||
    'produits laitiers frais et assimilés' ||
    'fromages et assimilés' => laitiers,
    _ => null,
  };

  /// Part minimale par portion pour compter (une gousse d'ail n'est pas une
  /// portion de légumes).
  double get minGrams => switch (this) {
    legumes || fruits => 40,
    _ => 20,
  };
}

/// Ingrédients de cuisine vers l'aliment Ciqual qui leur correspond le mieux
/// (pâtes sèches et non « sans gluten cuites », huile de tournesol et non
/// de lin…). Clés : nom replié, au singulier. Le reste passe par
/// [FoodTable.match].
const _aliases = <String, String>{
  'pate': 'Pâtes sèches standard, crues',
  'mai': 'Maïs doux, appertisé, égoutté',
  'spaghetti': 'Pâtes sèches standard, crues',
  'riz': 'Riz blanc, cru',
  'riz brise': 'Riz blanc, cru',
  'riz cuit': 'Riz blanc, cuit, non salé',
  'huile': 'Huile de tournesol',
  'huile de friture': 'Huile pour friture, sans précision',
  'huile de palme': 'Huile de palme, sans précision',
  'poisson blanc': 'Cabillaud, cru',
  'tilapia': 'Tilapia, cru',
  'tomate concassee': 'Tomate, pulpe, appertisée',
  'concentre de tomate': 'Tomate, concentré, appertisé',
  'cube de bouillon': 'Bouillon de boeuf, déshydraté',
  'creme fraiche': 'Crème de lait, 30% MG, épaisse, rayon frais',
  'pate brisee': 'Pâte brisée, crue',
  'attieke': 'Manioc, racine cuite',
  'manioc': 'Manioc, racine crue',
  'haricot niebe': 'Haricot blanc, sec',
  'haricot rouge': 'Haricot rouge, appertisé, égoutté',
  'farine': 'Farine de blé tendre ou froment T55 (pour pains)',
  'chou': 'Chou blanc, cru',
  'banane mure': 'Banane, pulpe, crue',
  'banane plantain': 'Banane plantain, crue',
  'pain rassi': 'Pain, baguette, courante',
  'pain de mie': 'Pain de mie, courant',
  'yaourt': 'Yaourt, lait fermenté ou spécialité laitière, nature',
  'poulet': 'Poulet, viande et peau, cru',
  'poulet cuit': 'Poulet, viande et peau, rôti/cuit au four',
  'fromage rape': 'Emmental ou emmenthal râpé',
  'jambon': 'Jambon cuit, supérieur',
  'navet': 'Navet, pelé, cru',
  "pate d'arachide": "Beurre de cacahuète ou Pâte d'arachide",
  'boeuf': 'Boeuf, épaule, crue',
  'viande hachee': 'Boeuf, steak haché 15% MG, cru',
  'saumon': 'Saumon, cru, élevage',
  'lentille': 'Lentille, sèche',
  'lentille corail': 'Lentille corail, sèche',
  'thon': 'Thon, au naturel, appertisé, égoutté',
  'gombo': 'Gombo, fruit, cuit',
  'lait': 'Lait demi-écrémé, UHT',
  'lardon': 'Lardon fumé, cru',
  'pesto': 'Sauce pesto, préemballée',
  'pois chiche': 'Pois chiche, appertisé, égoutté',
  'curry en poudre': 'Curry, poudre',
  'semoule': 'Semoule de blé dur, crue',
  'pomme de terre': 'Pomme de terre, sans peau, crue',
};

/// Poids repère d'une pièce, en grammes (aliments entiers courants).
const _pieceGrams = <String, double>{
  'oeuf': 55,
  'oignon': 100,
  'echalote': 25,
  'tomate': 120,
  'carotte': 90,
  'pate brisee': 230,
  'pate feuilletee': 230,
  'pomme de terre': 150,
  'pommes de terre': 150,
  'patate douce': 250,
  'pomme': 150,
  'poire': 150,
  'banane plantain': 250,
  'banane': 120,
  'citron vert': 60,
  'citron': 100,
  'orange': 180,
  'poivron': 150,
  'aubergine': 300,
  'courgette': 250,
  'concombre': 300,
  'avocat': 200,
  'chou': 1000,
  'manioc': 400,
  'poireau': 200,
  'brocoli': 400,
  'salade': 300,
  'tilapia': 400,
  'poulet': 1300,
  'piment': 10,
  'cube': 10,
  'baguette': 250,
  'pain': 250,
  'tortilla': 60,
  'wrap': 60,
  'mangue': 300,
  'ananas': 1000,
};

/// Grammes d'un ingrédient, ou null si l'unité ne permet pas de le dire.
double? gramsOf(Ingredient i) {
  final q = i.quantity;
  switch (i.unit) {
    case 'g':
      return q;
    case 'kg':
      return q * 1000;
    case 'mL':
      return q;
    case 'cL':
      return q * 10;
    case 'L':
      return q * 1000;
    case 'c. à soupe':
      return q * 15;
    case 'c. à café':
      return q * 5;
    case 'pincée':
      return q * 0.5;
    case 'gousses':
      return q * 5;
    case 'tranches':
      return q * 30;
    case 'pavés':
      return q * 125;
    case 'boîtes':
      return q * 400;
    case 'pots':
      return q * 125;
    case 'pièces':
      final n = _key(i.name);
      final key = _pieceGrams.keys
          .where((k) => n == _key(k) || n.startsWith('${_key(k)} '))
          .fold<String?>(
            null,
            (best, k) => best == null || k.length > best.length ? k : best,
          );
      return key == null ? null : q * _pieceGrams[key]!;
  }
  return null;
}

/// Repères d'une recette, par portion.
class RecipeNutrition {
  const new({
    required this.perServing,
    required this.coverage,
    required this.families,
    required this.unknown,
  });

  /// Mêmes clés que Ciqual et Open Food Facts (energy-kcal, proteins…).
  final Map<String, double> perServing;

  /// Part du poids des ingrédients reconnue (0 à 1).
  final double coverage;

  /// Familles présentes en quantité suffisante dans une portion.
  final Set<FoodFamily> families;

  /// Ingrédients qu'Alimo n'a pas su peser ou retrouver.
  final List<String> unknown;

  double? get kcal => perServing['energy-kcal'];

  /// Assez d'ingrédients reconnus pour parler de la recette.
  bool get reliable => coverage >= 0.6;
}

String _key(String name) =>
    foldName(name).split(' ').map(_one).join(' ').replaceAll(' d ', " d'");

String _one(String w) => w.length > 3 && (w.endsWith('s') || w.endsWith('x'))
    ? w.substring(0, w.length - 1)
    : w;

final _byName = Expando<Map<String, FoodRef>>();

/// L'aliment Ciqual d'un ingrédient : alias de cuisine, sinon le plus proche.
FoodRef? foodFor(String name, FoodTable table) {
  final alias = _aliases[_key(name)];
  if (alias != null) {
    final index = _byName[table] ??= {for (final f in table.foods) f.name: f};
    if (index[alias] case final f?) return f;
  }
  return table.match(name);
}

/// Certaines fiches Ciqual n'ont pas d'énergie : on la calcule avec les
/// coefficients d'Atwater (4 kcal par g de glucides et de protéines, 9 par
/// g de lipides, 2 par g de fibres).
Map<String, double> _withEnergy(Map<String, double> v) {
  if (v.containsKey('energy-kcal')) return v;
  final carbs = v['carbohydrates'];
  final fat = v['fat'];
  final proteins = v['proteins'];
  if (carbs == null && fat == null && proteins == null) return v;
  return {
    ...v,
    'energy-kcal':
        4 * (carbs ?? 0) +
        9 * (fat ?? 0) +
        4 * (proteins ?? 0) +
        2 * (v['fiber'] ?? 0),
  };
}

/// Repères Ciqual d'une recette, par portion. Les ingrédients facultatifs
/// et « au goût » ne comptent pas.
RecipeNutrition nutritionOf(Recipe r, FoodTable table) {
  final totals = <String, double>{};
  final familyGrams = <FoodFamily, double>{};
  final unknown = <String>[];
  var known = 0.0;
  var weighed = 0.0;
  for (final i in r.ingredients) {
    if (i.optional || i.unit == 'au goût') continue;
    // L'huile d'une friture reste en grande partie dans la poêle : on en
    // compte un dixième, ce que l'aliment absorbe à peu près.
    final frying = foldName(i.name).contains('friture');
    final g = switch (gramsOf(i)) {
      final x? when frying => x * 0.1,
      final x => x,
    };
    final ref = foodFor(i.name, table);
    if (g == null || ref == null) {
      unknown.add(i.name);
      // Poids inconnu : on compte une part moyenne pour la couverture.
      weighed += g ?? 100;
      continue;
    }
    weighed += g;
    known += g;
    for (final MapEntry(:key, :value) in _withEnergy(ref.per100g).entries) {
      totals[key] = (totals[key] ?? 0) + value * g / 100;
    }
    if (FoodFamily.ofGroup(ref.group) case final f?) {
      familyGrams[f] = (familyGrams[f] ?? 0) + g;
    }
  }
  final s = r.servings <= 0 ? 1 : r.servings;
  return RecipeNutrition(
    perServing: {for (final e in totals.entries) e.key: e.value / s},
    coverage: weighed == 0 ? 0 : known / weighed,
    families: {
      for (final MapEntry(:key, :value) in familyGrams.entries)
        if (value / s >= key.minGrams) key,
    },
    unknown: unknown,
  );
}

/// Une semaine de repas déclarés, en repères.
class WeekBalance {
  const new({
    required this.meals,
    required this.counted,
    required this.withFamily,
    required this.kcalPerPortion,
  });

  /// Repas déclarés sur la période.
  final int meals;

  /// Repas dont la recette est assez connue pour compter.
  final int counted;

  /// Nombre de repas où chaque famille est présente.
  final Map<FoodFamily, int> withFamily;

  /// Énergie moyenne d'une portion mangée, si assez de repas sont connus.
  final double? kcalPerPortion;
}

/// Repères des repas déclarés depuis [days] jours.
WeekBalance weekBalance(
  List<MealLog> meals,
  Recipe? Function(String id) recipe,
  FoodTable table,
  DateTime now, {
  int days = 7,
}) {
  final recent = meals
      .where((m) => now.difference(m.date).inDays < days)
      .toList();
  final withFamily = <FoodFamily, int>{};
  var counted = 0;
  var kcal = 0.0;
  var portions = 0;
  for (final m in recent) {
    final r = recipe(m.recipeId);
    if (r == null) continue;
    final n = nutritionOf(r, table);
    if (!n.reliable) continue;
    counted++;
    for (final f in n.families) {
      withFamily[f] = (withFamily[f] ?? 0) + 1;
    }
    if (n.kcal case final k?) {
      kcal += k * m.portionsEaten;
      portions += m.portionsEaten;
    }
  }
  return WeekBalance(
    meals: recent.length,
    counted: counted,
    withFamily: withFamily,
    kcalPerPortion: portions == 0 ? null : kcal / portions,
  );
}
