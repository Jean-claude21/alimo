import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/costs.dart';
import 'package:alimo_engine/src/engine.dart';

// Spec 008 · Planning et courses : ce qu'il faut acheter pour les repas
// prévus, en tenant compte du stock qui s'épuise d'un repas à l'autre.

/// Urgence d'un achat.
enum NeedLevel {
  /// Manque pour un repas des prochains jours.
  essential('Indispensable'),

  /// Manque pour un repas plus tard dans la semaine.
  recommended('Recommandé'),

  /// Ingrédient facultatif d'une recette prévue.
  optional('Facultatif');

  new(this.label);
  final String label;

  static NeedLevel? parse(String? v) =>
      values.where((l) => l.name == v).firstOrNull;
}

/// Un achat déduit du planning.
class PlanNeed {
  const new(
    this.name,
    this.quantity,
    this.unit,
    this.level,
    this.meals,
    this.firstDay,
  );
  final String name;
  final double quantity;
  final String unit;
  final NeedLevel level;

  /// Les recettes qui en ont besoin.
  final List<String> meals;

  /// Le premier jour où il en faut.
  final DateTime firstDay;
}

/// Ordre des créneaux dans une journée.
int slotOrder(String slot) => slot == 'midi' ? 0 : 1;

/// Le stock simulé : chaque repas prend ce qu'il utilise, le suivant
/// trouve ce qui reste.
class StockSim {
  factory of(List<Lot> lots, DateTime now) {
    final present = [
      for (final l in lots)
        if (l.quantity > 0 && dateStatus(l, now) != DateStatus.expired) l,
    ];
    return StockSim._(present, {for (final l in present) l.id: l.quantity});
  }

  new _(this._present, this._left);

  final List<Lot> _present;
  final Map<String, double> _left;

  StockSim copy() => StockSim._(_present, {..._left});

  /// Reprend l'état d'une copie (le repas choisi est cuisiné).
  void adopt(StockSim other) => _left
    ..clear()
    ..addAll(other._left);

  /// Cuisine [recipe] pour [servings] et renvoie ce qui manque. Un
  /// ingrédient facultatif ne manque que s'il n'y en a pas du tout.
  List<({Ingredient ingredient, double quantity})> cook(
    Recipe recipe,
    int servings,
  ) {
    final ratio = servings / recipe.servings;
    final out = <({Ingredient ingredient, double quantity})>[];
    for (final i in recipe.ingredients) {
      var need = i.quantity * ratio;
      var found = false;
      for (final l in _present.where((l) => sameFood(l.name, i.name))) {
        found = true;
        final have = _left[l.id]!;
        // Ce lot exprimé dans l'unité de la recette.
        final inRecipeUnit = convertRatio(have, l.unit, 1, i.unit);
        if (inRecipeUnit == null) {
          need = 0;
          break;
        }
        final take = inRecipeUnit < need ? inRecipeUnit : need;
        _left[l.id] = have - take * (convertRatio(1, i.unit, 1, l.unit) ?? 0);
        need -= take;
        if (need <= 1e-6) break;
      }
      if (need <= 1e-6 || (i.optional && found)) continue;
      out.add((ingredient: i, quantity: need));
    }
    return out;
  }
}

/// Les besoins du planning, du plus urgent au moins urgent. Le stock est
/// consommé repas après repas : deux recettes qui prennent chacune 4 œufs
/// sur 6 font acheter 2 œufs. Quand les unités ne se comparent pas (pièces
/// et grammes), un aliment présent suffit, comme pour une recette seule.
List<PlanNeed> planNeeds(
  List<PlannedMeal> plan,
  List<Recipe> recipes,
  List<Lot> lots,
  DateTime now, {
  int soonDays = 3,
}) {
  final today = dayOf(now);
  final sim = StockSim.of(lots, now);
  final meals =
      [
        for (final m in plan)
          if (!m.day.isBefore(today)) m,
      ]..sort((a, b) {
        final d = a.day.compareTo(b.day);
        return d != 0 ? d : slotOrder(a.slot).compareTo(slotOrder(b.slot));
      });
  final merged = <String, PlanNeed>{};
  for (final m in meals) {
    final recipe = recipes.where((r) => r.id == m.recipeId).firstOrNull;
    if (recipe == null) continue;
    for (final (:ingredient, :quantity) in sim.cook(recipe, m.servings)) {
      final i = ingredient;
      final level = i.optional
          ? NeedLevel.optional
          : m.day.difference(today).inDays < soonDays
          ? NeedLevel.essential
          : NeedLevel.recommended;
      final key = '${normalize(i.name)}|${normalize(i.unit)}';
      final prev = merged[key];
      merged[key] = PlanNeed(
        prev?.name ?? i.name,
        quantity + (prev?.quantity ?? 0),
        i.unit,
        prev == null || level.index < prev.level.index ? level : prev.level,
        {...?prev?.meals, recipe.title}.toList(),
        prev?.firstDay ?? m.day,
      );
    }
  }
  return merged.values.toList()..sort((a, b) {
    final l = a.level.index.compareTo(b.level.index);
    return l != 0 ? l : a.firstDay.compareTo(b.firstDay);
  });
}

/// Combien de paquets acheter au format habituel du foyer, et ce qu'il en
/// restera (dans l'unité du paquet).
({int packs, double leftover})? packsFor(
  double quantity,
  String unit,
  PricePoint usual,
) {
  final r = convertRatio(quantity, unit, usual.quantity, usual.unit);
  if (r == null || r <= 0) return null;
  final packs = (r - 1e-9).ceil();
  return (packs: packs, leftover: (packs - r) * usual.quantity);
}

/// Le repli d'un soir pressé : une recette rapide, faisable avec le stock,
/// qui utilise de préférence ce qui doit partir.
RecipeFit? lateFallback(List<RecipeFit> ranked, {int maxMinutes = 20}) => ranked
    .where((f) => f.feasible && f.recipe.minutes <= maxMinutes)
    .firstOrNull;

/// Spec 019 · Autonomie : combien de repas la cuisine permet sans courses,
/// d'après les recettes connues. Chaque repas consomme le stock (les
/// suivants trouvent ce qui reste) ; une recette sert au plus deux fois.
/// [ranked] : recettes classées (ce qui doit partir d'abord), sans allergène.
int mealsFromStock(
  List<Recipe> ranked,
  List<Lot> lots,
  DateTime now, {
  required int people,
  int cap = 28,
}) {
  final sim = StockSim.of(lots, now);
  final uses = <String, int>{};
  var meals = 0;
  while (meals < cap) {
    StockSim? next;
    for (final r in ranked) {
      if ((uses[r.id] ?? 0) >= 2) continue;
      final trial = sim.copy();
      final missing = trial
          .cook(r, people)
          .where((m) => !m.ingredient.optional);
      if (missing.isEmpty) {
        next = trial;
        uses[r.id] = (uses[r.id] ?? 0) + 1;
        break;
      }
    }
    if (next == null) break;
    sim.adopt(next);
    meals++;
  }
  return meals;
}
