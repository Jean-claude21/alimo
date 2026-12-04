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
  final left = {
    for (final l in lots)
      if (l.quantity > 0 && dateStatus(l, now) != DateStatus.expired)
        l.id: l.quantity,
  };
  final present = lots.where((l) => left.containsKey(l.id)).toList();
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
    final ratio = m.servings / recipe.servings;
    for (final i in recipe.ingredients) {
      var need = i.quantity * ratio;
      var found = false;
      for (final l in present.where((l) => sameFood(l.name, i.name))) {
        found = true;
        final have = left[l.id]!;
        // Ce lot exprimé dans l'unité de la recette.
        final inRecipeUnit = convertRatio(have, l.unit, 1, i.unit);
        if (inRecipeUnit == null) {
          need = 0;
          break;
        }
        final take = inRecipeUnit < need ? inRecipeUnit : need;
        left[l.id] = have - take * (convertRatio(1, i.unit, 1, l.unit) ?? 0);
        need -= take;
        if (need <= 1e-6) break;
      }
      if (need <= 1e-6) continue;
      if (i.optional && found) continue;
      final level = i.optional
          ? NeedLevel.optional
          : m.day.difference(today).inDays < soonDays
          ? NeedLevel.essential
          : NeedLevel.recommended;
      final key = '${normalize(i.name)}|${normalize(i.unit)}';
      final prev = merged[key];
      merged[key] = PlanNeed(
        prev?.name ?? i.name,
        need + (prev?.quantity ?? 0),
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
