import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/engine.dart';

// Spec 009 / 019 · Prix payés, coût d'une recette, pertes valorisées.
// Tout part des prix réellement payés par le foyer ; rien n'est inventé.

/// Une quantité ramenée à son unité de base : g, mL ou pièce.
({double amount, String base})? _base(double qty, String unit) {
  final u = normalize(unit);
  return switch (u) {
    'g' || 'gramme' => (amount: qty, base: 'g'),
    'kg' || 'kilo' => (amount: qty * 1000, base: 'g'),
    'ml' => (amount: qty, base: 'ml'),
    'cl' => (amount: qty * 10, base: 'ml'),
    'l' || 'litre' => (amount: qty * 1000, base: 'ml'),
    _ => (amount: qty, base: u),
  };
}

/// Combien de [qty] [unit] dans [refQty] [refUnit] ? (null : unités sans
/// rapport, par exemple des grammes et des pièces).
double? convertRatio(double qty, String unit, double refQty, String refUnit) {
  final a = _base(qty, unit);
  final b = _base(refQty, refUnit);
  if (a == null || b == null || a.base != b.base || b.amount <= 0) return null;
  return a.amount / b.amount;
}

/// Prix au kilo, au litre ou à la pièce, pour comparer deux achats.
({int cents, String per})? unitPrice(int cents, double qty, String unit) {
  final b = _base(qty, unit);
  if (b == null || b.amount <= 0) return null;
  return switch (b.base) {
    'g' => (cents: (cents * 1000 / b.amount).round(), per: 'kg'),
    'ml' => (cents: (cents * 1000 / b.amount).round(), per: 'L'),
    _ => (cents: (cents / b.amount).round(), per: 'pièce'),
  };
}

/// Un prix payé, pour une quantité.
class PricePoint {
  const new(
    this.name,
    this.cents,
    this.quantity,
    this.unit,
    this.date, {
    this.store = '',
  });
  final String name;
  final int cents;
  final double quantity;
  final String unit;
  final DateTime date;

  /// Magasin, quand il a été indiqué.
  final String store;

  /// Prix au kilo, au litre ou à la pièce.
  ({int cents, String per})? get perUnit => unitPrice(cents, quantity, unit);

  /// Coût de [qty] [u] à ce prix (null si les unités ne se comparent pas).
  int? costOf(double qty, String u) {
    final r = convertRatio(qty, u, quantity, unit);
    return r == null ? null : (cents * r).round();
  }
}

/// Le carnet des prix : le dernier prix payé pour chaque aliment, à partir
/// des achats et des lots (spec 018 commence ici).
class PriceBook {
  const new(this.points);

  factory from({
    List<Purchase> purchases = const [],
    List<Lot> lots = const [],
  }) {
    final all = <PricePoint>[
      for (final p in purchases)
        for (final l in p.lines)
          if (l.priceCents case final c? when c > 0)
            PricePoint(l.name, c, l.quantity, l.unit, p.date),
      for (final l in lots)
        if ((l.priceCents, l.boughtQuantity) case (final c?, final q?)
            when c > 0 && q > 0)
          PricePoint(l.name, c, q, l.unit, l.added),
    ]..sort((a, b) => a.date.compareTo(b.date));
    return PriceBook([
      for (final (i, p) in all.indexed)
        // Le plus récent pour chaque nom.
        if (!all.skip(i + 1).any((q) => normalize(q.name) == normalize(p.name)))
          p,
    ]);
  }

  final List<PricePoint> points;

  /// Le dernier prix payé pour un aliment.
  PricePoint? lastFor(String name) =>
      points.where((p) => sameFood(p.name, name)).lastOrNull;

  /// Tous les prix payés pour un aliment, du plus ancien au plus récent.
  static List<PricePoint> history(String name, List<Purchase> purchases) => [
    for (final p in [...purchases]..sort((a, b) => a.date.compareTo(b.date)))
      for (final l in p.lines)
        if (l.priceCents case final c? when c > 0 && sameFood(l.name, name))
          PricePoint(l.name, c, l.quantity, l.unit, p.date, store: p.store),
  ];
}

class RecipeCost {
  const new(this.cents, this.priced, this.total, this.servings);

  /// Coût des ingrédients dont le prix est connu.
  final int cents;

  /// Ingrédients chiffrés sur [total] (facultatifs exclus).
  final int priced;
  final int total;
  final int servings;

  /// Assez d'ingrédients chiffrés pour donner un coût honnête.
  bool get reliable => total > 0 && priced * 2 >= total;
  bool get complete => priced == total;
  int get perServing => servings == 0 ? cents : (cents / servings).round();
}

/// Coût d'une recette : d'abord le prix du lot qu'elle utilise, sinon le
/// dernier prix payé pour cet aliment.
RecipeCost recipeCost(
  Recipe recipe,
  int servings,
  List<Lot> lots,
  PriceBook book,
) {
  final ratio = servings / recipe.servings;
  var cents = 0;
  var priced = 0;
  final needed = recipe.ingredients.where((i) => !i.optional).toList();
  for (final i in needed) {
    final qty = i.quantity * ratio;
    final lot = lots
        .where((l) => l.priceCents != null && sameFood(l.name, i.name))
        .firstOrNull;
    int? c;
    if (lot != null) {
      final r = convertRatio(qty, i.unit, lot.boughtQuantity ?? 0, lot.unit);
      if (r != null) c = (lot.priceCents! * r).round();
    }
    c ??= book.lastFor(i.name)?.costOf(qty, i.unit);
    if (c != null) {
      cents += c;
      priced++;
    }
  }
  return RecipeCost(cents, priced, needed.length, servings);
}

/// Bilan de ce que sont devenus les aliments sur une période.
class WasteSummary {
  const new({
    required this.eatenCents,
    required this.lostCents,
    required this.givenCents,
    required this.eaten,
    required this.lost,
    required this.given,
  });

  final int eatenCents;
  final int lostCents;
  final int givenCents;
  final int eaten;
  final int lost;
  final int given;

  /// Part des achats (en valeur) réellement mangée ou donnée ; null sans prix.
  double? get usedShare {
    final all = eatenCents + lostCents + givenCents;
    return all == 0 ? null : (eatenCents + givenCents) / all;
  }
}

WasteSummary wasteSummary(
  List<LotOutcome> outcomes,
  DateTime from,
  DateTime to,
) {
  var e = 0;
  var l = 0;
  var g = 0;
  var ne = 0;
  var nl = 0;
  var ng = 0;
  for (final o in outcomes) {
    if (o.date.isBefore(from) || o.date.isAfter(to)) continue;
    final v = o.valueCents ?? 0;
    switch (o.kind) {
      case OutcomeKind.eaten:
        e += v;
        ne++;
      case OutcomeKind.lost:
        l += v;
        nl++;
      case OutcomeKind.given:
        g += v;
        ng++;
    }
  }
  return WasteSummary(
    eatenCents: e,
    lostCents: l,
    givenCents: g,
    eaten: ne,
    lost: nl,
    given: ng,
  );
}
