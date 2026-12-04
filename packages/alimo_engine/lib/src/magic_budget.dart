import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/costs.dart';
import 'package:alimo_engine/src/engine.dart';
import 'package:alimo_engine/src/planning.dart';

// Spec 020 · Magic Budget : un budget, une durée, des personnes → un plan de
// repas et la liste d'achats, avec ses hypothèses. Les coûts viennent des
// prix réellement payés par le foyer ; un article sans prix connu est
// signalé, jamais inventé.

/// Ce que demande le foyer.
class BudgetRequest {
  const new({
    required this.budgetCents,
    required this.days,
    required this.people,
    this.slots = const ['soir'],
  });
  final int budgetCents;
  final int days;
  final int people;

  /// Créneaux à prévoir chaque jour : `midi`, `soir`.
  final List<String> slots;

  int get mealCount => days * slots.length;

  BudgetRequest copyWith({int? days, List<String>? slots}) => BudgetRequest(
    budgetCents: budgetCents,
    days: days ?? this.days,
    people: people,
    slots: slots ?? this.slots,
  );
}

/// Ce que coûteront les achats d'un plan.
class BasketCost {
  const new(this.cents, this.priced, this.unpriced);

  /// Coût des achats dont le prix est connu (paquets entiers).
  final int cents;
  final int priced;

  /// Achats sans prix connu : à ajouter au coût, sans qu'on sache combien.
  final List<String> unpriced;

  /// Au moins trois achats sur quatre chiffrés : un total qui a du sens.
  bool get reliable {
    final total = priced + unpriced.length;
    return total == 0 || priced * 4 >= total * 3;
  }
}

/// Coût des besoins (hors facultatifs) au format habituel du foyer : on
/// paie des paquets entiers.
BasketCost basketCost(List<PlanNeed> needs, PriceBook book) {
  var cents = 0;
  var priced = 0;
  final unpriced = <String>[];
  for (final n in needs) {
    if (n.level == NeedLevel.optional) continue;
    final usual = book.lastFor(n.name);
    final packs = usual == null ? null : packsFor(n.quantity, n.unit, usual);
    final c = packs != null
        ? packs.packs * usual!.cents
        : usual?.costOf(n.quantity, n.unit);
    if (c == null) {
      unpriced.add(n.name);
    } else {
      cents += c;
      priced++;
    }
  }
  return BasketCost(cents, priced, unpriced);
}

/// Le plan proposé.
class BudgetPlan {
  const new(this.request, this.meals, this.needs, this.cost);
  final BudgetRequest request;
  final List<PlannedMeal> meals;
  final List<PlanNeed> needs;
  final BasketCost cost;

  bool get complete => meals.length == request.mealCount;
  bool get withinBudget => cost.cents <= request.budgetCents;
  int get perMealCents =>
      meals.isEmpty ? 0 : (cost.cents / meals.length).round();
}

/// Compose un plan : pour chaque créneau, la recette qui coûte le moins en
/// achats en plus, compte tenu de ce qui reste du stock après les repas
/// déjà choisis. À coût égal, celle qui utilise ce qui doit partir. Une
/// recette dont un achat n'a pas de prix connu passe après les autres.
/// [candidates] : recettes déjà filtrées (aucun allergène d'un membre).
BudgetPlan composeBudget(
  BudgetRequest request,
  List<RecipeFit> candidates,
  List<Lot> lots,
  PriceBook book,
  DateTime now, {
  String Function()? newId,
}) {
  final today = dayOf(now);
  final sim = StockSim.of(lots, now);
  final uses = <String, int>{};
  final maxUses = candidates.isEmpty
      ? 0
      : (request.mealCount / candidates.length).ceil().clamp(2, 3);
  final meals = <PlannedMeal>[];
  var n = 0;
  for (var d = 0; d < request.days; d++) {
    for (final slot in request.slots) {
      ({RecipeFit fit, int cents, int unknown, StockSim after})? best;
      for (final f in candidates) {
        if ((uses[f.recipe.id] ?? 0) >= maxUses) continue;
        // Pas deux fois la même recette deux jours de suite.
        if (meals.isNotEmpty &&
            meals.reversed
                .take(request.slots.length)
                .any((m) => m.recipeId == f.recipe.id)) {
          continue;
        }
        final after = sim.copy();
        var cents = 0;
        var unknown = 0;
        for (final (:ingredient, :quantity) in after.cook(
          f.recipe,
          request.people,
        )) {
          if (ingredient.optional) continue;
          final c = book
              .lastFor(ingredient.name)
              ?.costOf(quantity, ingredient.unit);
          if (c == null) {
            unknown++;
          } else {
            cents += c;
          }
        }
        final better =
            best == null ||
            unknown < best.unknown ||
            (unknown == best.unknown && cents < best.cents) ||
            (unknown == best.unknown &&
                cents == best.cents &&
                f.usesSoon > best.fit.usesSoon);
        if (better) {
          best = (fit: f, cents: cents, unknown: unknown, after: after);
        }
      }
      if (best == null) continue;
      uses[best.fit.recipe.id] = (uses[best.fit.recipe.id] ?? 0) + 1;
      sim.adopt(best.after);
      meals.add(
        PlannedMeal(
          id: newId?.call() ?? 'budget-${n++}',
          recipeId: best.fit.recipe.id,
          day: today.add(Duration(days: d)),
          servings: request.people,
          slot: slot,
        ),
      );
    }
  }
  final needs = planNeeds(
    meals,
    [for (final f in candidates) f.recipe],
    lots,
    now,
  );
  return BudgetPlan(request, meals, needs, basketCost(needs, book));
}

/// Quand le budget ne suffit pas : des variantes qui tiennent, pour
/// expliquer plutôt que promettre.
List<BudgetPlan> budgetAlternatives(
  BudgetPlan plan,
  List<RecipeFit> candidates,
  List<Lot> lots,
  PriceBook book,
  DateTime now,
) {
  if (plan.withinBudget) return const [];
  final r = plan.request;
  final variants = <BudgetRequest>[
    if (r.slots.length > 1) r.copyWith(slots: const ['soir']),
    for (var d = r.days - 1; d >= 1; d--) r.copyWith(days: d),
    if (r.slots.length > 1)
      for (var d = r.days - 1; d >= 1; d--)
        r.copyWith(days: d, slots: const ['soir']),
  ];
  final out = <BudgetPlan>[];
  for (final v in variants) {
    final p = composeBudget(v, candidates, lots, book, now);
    if (p.withinBudget && p.complete) out.add(p);
    if (out.length == 2) break;
  }
  return out;
}
