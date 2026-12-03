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

/// Noms composés qui désignent un autre aliment que leur premier mot
/// (« pâte brisée » n'est pas « pâtes », « pommes de terre » pas « pommes »).
/// Miroir de `DISTINCT_FOODS` (TS).
const distinctFoods = [
  'pate brisee',
  'pate feuilletee',
  'pate sablee',
  'pate a pizza',
  'pate d arachide',
  'lait de coco',
  'creme de coco',
  'pomme de terre',
  'fromage blanc',
  'sauce soja',
  'sauce tomate',
  'patate douce',
  'haricot vert',
  'pain de mie',
];

/// Deux façons de dire le même aliment. Miroir de `FOOD_ALIASES` (TS).
const foodAliases = {'steak hache': 'viande hachee'};

String _foodKey(String value) {
  var v = normalize(value);
  foodAliases.forEach((from, to) {
    v = ' $v '.replaceAll(' $from ', ' $to ').trim();
  });
  return v;
}

/// Un lot correspond-il à un ingrédient ? (« Tomates en grappe » ↔ « tomate »)
bool sameFood(String lotName, String ingredient) {
  final a = _foodKey(lotName);
  final b = _foodKey(ingredient);
  if (a.isEmpty || b.isEmpty) return false;
  if (a == b) return true;
  for (final c in distinctFoods) {
    if (' $a '.contains(' $c ') != ' $b '.contains(' $c ')) return false;
  }
  final wa = a.split(' ').toSet();
  final wb = b.split(' ');
  return a == b || wb.every(wa.contains) || wa.containsAll([wb.first]);
}

/// D'où vient l'échéance qui fait foi (spec 006).
enum DeadlineKind {
  /// Date imprimée sur l'emballage (DLC ou DDM).
  printed,

  /// Délai après ouverture, découpe ou transvasement.
  opened,

  /// Qualité optimale au congélateur.
  frozen,

  /// Délai après décongélation.
  thawed,

  /// Estimation pour un produit sans date imprimée.
  estimate,
}

/// L'échéance d'un lot, sa raison et sa nature.
class Deadline {
  const new(this.date, this.kind, {required this.safety, this.since});

  final DateTime date;
  final DeadlineKind kind;

  /// Limite de sécurité (DLC, ouvert au frigo, décongelé) : dépassée, on ne
  /// consomme pas. Sinon repère de qualité ou de réévaluation.
  final bool safety;

  /// Date de l'événement qui a lancé le délai (ouverture, congélation…).
  final DateTime? since;
}

DateTime? _first(Lot lot, Set<LotEventType> types, {DateTime? after}) {
  DateTime? found;
  for (final e in lot.events) {
    if (!types.contains(e.type)) continue;
    if (after != null && dayOf(e.date).isBefore(dayOf(after))) continue;
    if (found == null || e.date.isBefore(found)) found = e.date;
  }
  return found;
}

DateTime? _last(Lot lot, LotEventType type) {
  DateTime? found;
  for (final e in lot.events) {
    if (e.type == type && (found == null || !e.date.isBefore(found))) {
      found = e.date;
    }
  }
  return found;
}

DateTime _plus(DateTime d, int days) => dayOf(d).add(Duration(days: days));

/// Jours sans précision du registre une fois ouvert : 3 au frigo (règle
/// historique), aucune estimation ailleurs.
int? _openedDays(Lot lot) =>
    lot.care?.opened ?? (lot.zone == Zone.frigo ? kDaysAfterOpening : null);

/// L'échéance qui fait foi. Deux délais ne sont jamais confondus : la date
/// imprimée et le délai après ouverture sont calculés séparément, le plus
/// proche gagne. La congélation ne remet pas l'historique à zéro : une
/// décongélation fixe un délai court, et la date imprimée ne compte plus.
Deadline? deadline(Lot lot) {
  final frozenAt = _last(lot, LotEventType.congelation);
  final thawedAt = _last(lot, LotEventType.decongelation);
  final thawed =
      thawedAt != null &&
      (frozenAt == null || !thawedAt.isBefore(frozenAt)) &&
      lot.zone != Zone.congelateur;
  final printed = lot.expiry == null
      ? null
      : Deadline(
          dayOf(lot.expiry!),
          DeadlineKind.printed,
          safety: lot.dateKind != DateKind.ddm,
        );

  if (lot.zone == Zone.congelateur) {
    final freezer = lot.care?.days[Zone.congelateur];
    if (frozenAt != null) {
      return Deadline(
        _plus(frozenAt, freezer ?? 90),
        DeadlineKind.frozen,
        safety: false,
        since: frozenAt,
      );
    }
    if (printed != null) return printed;
    return freezer == null
        ? null
        : Deadline(
            _plus(lot.added, freezer),
            DeadlineKind.estimate,
            safety: false,
            since: lot.added,
          );
  }

  final candidates = <Deadline>[];
  if (thawed) {
    candidates.add(
      Deadline(
        _plus(thawedAt, lot.care?.thawed ?? 1),
        DeadlineKind.thawed,
        safety: true,
        since: thawedAt,
      ),
    );
  } else if (printed != null) {
    candidates.add(printed);
  }
  final openedAt = lot.opened
      ? _first(lot, const {
          LotEventType.ouverture,
          LotEventType.decoupe,
          LotEventType.transfert,
        }, after: thawed ? thawedAt : null)
      : null;
  final openDays = _openedDays(lot);
  if (openedAt != null && openDays != null) {
    candidates.add(
      Deadline(
        _plus(openedAt, openDays),
        DeadlineKind.opened,
        safety: lot.zone == Zone.frigo,
        since: openedAt,
      ),
    );
  }
  final estimate = lot.care?.days[lot.zone];
  if (printed == null && !thawed && estimate != null) {
    candidates.add(
      Deadline(
        _plus(lot.added, estimate),
        DeadlineKind.estimate,
        safety: false,
        since: lot.added,
      ),
    );
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final c = a.date.compareTo(b.date);
    if (c != 0) return c;
    return (b.safety ? 1 : 0) - (a.safety ? 1 : 0);
  });
  return candidates.first;
}

/// Date limite effective : celle de [deadline].
DateTime? effectiveExpiry(Lot lot) => deadline(lot)?.date;

DateStatus dateStatus(Lot lot, DateTime now, {int daysBefore = 2}) {
  final d = deadline(lot);
  if (d == null) return DateStatus.none;
  final today = dayOf(now);
  // Une DDM, une estimation ou un repère de congélation dépassés ne rendent
  // pas l'aliment dangereux : on les signale comme à regarder vite.
  if (d.date.isBefore(today)) {
    return d.safety ? DateStatus.expired : DateStatus.soon;
  }
  if (!d.date.isAfter(today.add(Duration(days: daysBefore)))) {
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
