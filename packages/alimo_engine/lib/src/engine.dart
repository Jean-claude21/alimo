import 'package:alimo_core/alimo_core.dart';

// Moteur Food Science (Dart). Mêmes règles que api/src/engine (TS),
// vérifiées par les cas de engine-spec/cases (décision 0008).

/// Statut de date d'un lot.
enum DateStatus { none, ok, soon, expired }

/// Confiance dans la présence d'un lot.
enum Confidence {
  seen('Vu récemment'),
  probable('Probable'),
  check('À vérifier');

  new(this.label);
  final String label;
}

/// Jours de conservation après ouverture, au frigo.
const int kDaysAfterOpening = 3;

/// Jours de conservation des restes selon l'emplacement.
const Map<Zone, int> kLeftoverDays = {
  Zone.frigo: 3,
  Zone.congelateur: 90,
  Zone.placard: 1,
};

/// Au-delà de ces durées sans observation, la confiance baisse.
const Map<Zone, (int, int)> kConfidenceDays = {
  Zone.frigo: (2, 5),
  Zone.placard: (7, 30),
  Zone.congelateur: (14, 60),
};

String normalize(String value) {
  const from = 'àâäáãçéèêëíìîïñóòôöõúùûü';
  const to = 'aaaaaceeeeiiiinooooouuuu';
  final lower = value
      .toLowerCase()
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .trim();
  final out = StringBuffer();
  for (final r in lower.runes) {
    final c = String.fromCharCode(r);
    final i = from.indexOf(c);
    out.write(i >= 0 ? to[i] : c);
  }
  return out
      .toString()
      .split(RegExp('[^a-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .map(
        (w) =>
            w.length > 3 && w.endsWith('s') ? w.substring(0, w.length - 1) : w,
      )
      .join(' ');
}

/// Un lot correspond-il à un ingrédient ? (« Tomates en grappe » ↔ « tomate »)
bool sameFood(String lotName, String ingredient) {
  final a = normalize(lotName);
  final b = normalize(ingredient);
  if (a.isEmpty || b.isEmpty) return false;
  final wa = a.split(' ').toSet();
  final wb = b.split(' ');
  return a == b || wb.every(wa.contains) || wa.containsAll([wb.first]);
}

/// Date limite effective : date imprimée, raccourcie après ouverture au frigo.
DateTime? effectiveExpiry(Lot lot) {
  var limit = lot.expiry == null ? null : dayOf(lot.expiry!);
  if (lot.opened && lot.zone == Zone.frigo) {
    final opening = lot.events
        .where((e) => e.type == LotEventType.ouverture)
        .map((e) => e.date)
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (opening != null) {
      final after = dayOf(opening).add(const Duration(days: kDaysAfterOpening));
      if (limit == null || after.isBefore(limit)) limit = after;
    }
  }
  return limit;
}

DateStatus dateStatus(Lot lot, DateTime now, {int daysBefore = 2}) {
  final limit = effectiveExpiry(lot);
  if (limit == null) return DateStatus.none;
  final today = dayOf(now);
  // Une DDM dépassée n'est pas dangereuse : on la signale comme proche.
  if (limit.isBefore(today)) {
    return lot.dateKind == DateKind.ddm ? DateStatus.soon : DateStatus.expired;
  }
  if (!limit.isAfter(today.add(Duration(days: daysBefore)))) {
    return DateStatus.soon;
  }
  return DateStatus.ok;
}

Confidence confidence(Lot lot, DateTime now) {
  final days = dayOf(now).difference(dayOf(lot.lastSeen)).inDays;
  final (seen, probable) = kConfidenceDays[lot.zone]!;
  if (days <= seen) return Confidence.seen;
  if (days <= probable) return Confidence.probable;
  return Confidence.check;
}

DateTime leftoverExpiry(Zone zone, DateTime day) =>
    dayOf(day).add(Duration(days: kLeftoverDays[zone]!));

/// Lots à utiliser bientôt, du plus urgent au moins urgent.
List<Lot> useSoon(List<Lot> lots, DateTime now, {int daysBefore = 2}) {
  final list =
      lots.where((l) {
          final s = dateStatus(l, now, daysBefore: daysBefore);
          return s == DateStatus.soon || s == DateStatus.expired;
        }).toList()
        ..sort((a, b) => effectiveExpiry(a)!.compareTo(effectiveExpiry(b)!));
  return list;
}

/// Adéquation d'une recette avec le stock.
class RecipeFit {
  const new(this.recipe, this.available, this.missing, this.usesSoon);
  final Recipe recipe;
  final List<Ingredient> available;
  final List<Ingredient> missing;
  final int usesSoon;

  bool get feasible => missing.isEmpty;
}

RecipeFit fit(Recipe recipe, List<Lot> lots, DateTime now) {
  final present = lots.where(
    (l) => l.quantity > 0 && dateStatus(l, now) != DateStatus.expired,
  );
  final soon = useSoon(lots, now).map((l) => l.id).toSet();
  final available = <Ingredient>[];
  final missing = <Ingredient>[];
  var usesSoon = 0;
  for (final i in recipe.ingredients) {
    final lot = present.where((l) => sameFood(l.name, i.name)).firstOrNull;
    if (lot != null) {
      available.add(i);
      if (soon.contains(lot.id)) usesSoon++;
    } else if (!i.optional) {
      missing.add(i);
    }
  }
  return RecipeFit(recipe, available, missing, usesSoon);
}

/// Recettes classées : faisables d'abord, puis celles qui utilisent ce qui
/// presse, puis le moins de manquants.
List<RecipeFit> rankRecipes(
  List<Recipe> recipes,
  List<Lot> lots,
  DateTime now,
) {
  final fits = [for (final r in recipes) fit(r, lots, now)]
    ..sort((a, b) {
      final m = a.missing.length.compareTo(b.missing.length);
      if (m != 0) return m;
      final s = b.usesSoon.compareTo(a.usesSoon);
      if (s != 0) return s;
      return b.available.length.compareTo(a.available.length);
    });
  return fits;
}

/// Ce qu'il manque pour les repas planifiés, quantités ajustées aux portions.
List<Ingredient> missingForPlan(
  List<PlannedMeal> plan,
  List<Recipe> recipes,
  List<Lot> lots,
  DateTime now,
) {
  final byName = <String, Ingredient>{};
  for (final meal in plan) {
    final recipe = recipes.where((r) => r.id == meal.recipeId).firstOrNull;
    if (recipe == null) continue;
    final ratio = meal.servings / recipe.servings;
    for (final i in fit(recipe, lots, now).missing) {
      final key = normalize(i.name);
      final prev = byName[key];
      final qty = i.quantity * ratio + (prev?.quantity ?? 0);
      byName[key] = Ingredient(i.name, qty, i.unit);
    }
  }
  return byName.values.toList();
}

/// Déduit les ingrédients d'une recette cuisinée. Seule une quantité dans la
/// même unité est retirée ; sinon le lot est seulement marqué consommé.
List<Lot> deduct(Recipe recipe, int servings, List<Lot> lots, DateTime now) {
  final ratio = servings / recipe.servings;
  final out = [...lots];
  for (final i in recipe.ingredients) {
    final idx = out.indexWhere(
      (l) => l.quantity > 0 && sameFood(l.name, i.name),
    );
    if (idx < 0) continue;
    final lot = out[idx];
    final sameUnit = normalize(lot.unit) == normalize(i.unit);
    final left = sameUnit ? lot.quantity - i.quantity * ratio : lot.quantity;
    out[idx] = lot.copyWith(
      quantity: left < 0.0001 ? 0 : left,
      lastSeen: now,
      events: [
        ...lot.events,
        LotEvent(
          type: LotEventType.consommation,
          date: now,
          note: recipe.title,
        ),
      ],
    );
  }
  return out.where((l) => l.quantity > 0).toList();
}
