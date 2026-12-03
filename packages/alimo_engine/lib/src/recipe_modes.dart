import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/engine.dart';

// Spec 007 · Trois façons de choisir un plat (note de cadrage) :
// « Avec ce que j'ai », « Améliorer avec quelques achats », « Découvrir ».

enum RecipeMode {
  /// Rien à acheter ; ce qui presse d'abord.
  have,

  /// Un à trois achats pour un meilleur plat.
  few,

  /// Varier : ce qu'on n'a pas cuisiné récemment, d'autres styles.
  discover,
}

/// Recettes d'un mode, dans l'ordre où les proposer.
List<RecipeFit> recipesFor(
  RecipeMode mode,
  List<Recipe> recipes,
  List<Lot> lots,
  DateTime now, {
  List<MealLog> meals = const [],
  int maxMissing = 3,
}) {
  final fits = [for (final r in recipes) fit(r, lots, now)];
  int bySoon(RecipeFit a, RecipeFit b) {
    final s = b.usesSoon.compareTo(a.usesSoon);
    return s != 0 ? s : b.available.length.compareTo(a.available.length);
  }

  switch (mode) {
    case RecipeMode.have:
      return fits.where((f) => f.feasible).toList()..sort(bySoon);
    case RecipeMode.few:
      return fits
          // La cuisine fournit l'essentiel : plus d'ingrédients présents que
          // d'achats (sinon ce n'est pas « améliorer », c'est tout acheter).
          .where(
            (f) =>
                f.missing.isNotEmpty &&
                f.missing.length <= maxMissing &&
                f.available.length > f.missing.length,
          )
          .toList()
        ..sort((a, b) {
          final m = a.missing.length.compareTo(b.missing.length);
          return m != 0 ? m : bySoon(a, b);
        });
    case RecipeMode.discover:
      final last = <String, DateTime>{};
      for (final m in meals) {
        final prev = last[m.recipeId];
        if (prev == null || m.date.isAfter(prev)) last[m.recipeId] = m.date;
      }
      // Styles déjà beaucoup mangés ces deux dernières semaines.
      final recentTags = <String, int>{};
      final byId = {for (final r in recipes) r.id: r};
      for (final m in meals) {
        if (now.difference(m.date).inDays > 14) continue;
        for (final t in byId[m.recipeId]?.tags ?? const <String>[]) {
          recentTags[t] = (recentTags[t] ?? 0) + 1;
        }
      }
      int staleness(RecipeFit f) {
        final d = last[f.recipe.id];
        return d == null ? 1 << 20 : now.difference(d).inDays;
      }

      int repeat(RecipeFit f) =>
          f.recipe.tags.fold(0, (n, t) => n + (recentTags[t] ?? 0));
      return fits
        // Jamais cuisinée ou pas depuis longtemps d'abord, puis styles peu
        // mangés, puis le moins de manquants.
        ..sort((a, b) {
          final ra = staleness(a) >= 14;
          final rb = staleness(b) >= 14;
          if (ra != rb) return ra ? -1 : 1;
          final t = repeat(a).compareTo(repeat(b));
          if (t != 0) return t;
          return a.missing.length.compareTo(b.missing.length);
        });
  }
}

/// Ce qu'il restera d'un lot après la recette.
class LeftAfter {
  const new(this.lot, this.left, {required this.known});
  final Lot lot;

  /// Quantité restante, dans l'unité du lot.
  final double left;

  /// Faux si l'unité de la recette diffère de celle du lot : la quantité
  /// restante n'est pas calculable, seule la personne peut la dire.
  final bool known;

  bool get finished => known && left <= 0.0001;
}

/// Les lots que la recette entame, et ce qu'il en restera.
List<LeftAfter> leftoversAfter(
  Recipe recipe,
  int servings,
  List<Lot> lots,
  DateTime now,
) {
  final ratio = servings / recipe.servings;
  final out = <LeftAfter>[];
  final used = <String>{};
  for (final i in recipe.ingredients) {
    final lot = lots
        .where(
          (l) =>
              l.quantity > 0 &&
              !used.contains(l.id) &&
              dateStatus(l, now) != DateStatus.expired &&
              sameFood(l.name, i.name),
        )
        .firstOrNull;
    if (lot == null) continue;
    used.add(lot.id);
    final sameUnit = normalize(lot.unit) == normalize(i.unit);
    final left = sameUnit ? lot.quantity - i.quantity * ratio : lot.quantity;
    out.add(LeftAfter(lot, left < 0 ? 0 : left, known: sameUnit));
  }
  return out;
}

/// « Que faire avec ? » : les recettes qui utilisent ce lot, les plus
/// faisables d'abord (spec 016, anti-gaspillage).
List<RecipeFit> recipesWith(
  Lot lot,
  List<Recipe> recipes,
  List<Lot> lots,
  DateTime now,
) =>
    [
      for (final r in recipes)
        if (r.ingredients.any((i) => sameFood(lot.name, i.name)))
          fit(r, lots, now),
    ]..sort((a, b) {
      final m = a.missing.length.compareTo(b.missing.length);
      return m != 0 ? m : a.recipe.minutes.compareTo(b.recipe.minutes);
    });
