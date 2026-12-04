import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/costs.dart';
import 'package:alimo_engine/src/engine.dart';

// Spec 018 · Suivi des prix : ce que le foyer a payé, dans le temps et selon
// le magasin. Rien n'est extrapolé : seuls des prix réellement payés servent.

/// Le dernier prix au kilo (ou au litre, à la pièce) d'un magasin.
class StorePrice {
  const new(this.store, this.cents, this.per, this.date);
  final String store;
  final int cents;
  final String per;
  final DateTime date;
}

/// Tous les prix payés pour un aliment.
class PriceTrack {
  const new(this.name, this.points);

  /// Le nom le plus récent sous lequel l'aliment a été acheté.
  final String name;

  /// Du plus ancien au plus récent.
  final List<PricePoint> points;

  PricePoint get last => points.last;

  /// Les points comparables au dernier (même base : kg, L ou pièce).
  List<({DateTime date, int cents, String store})> get comparable {
    final per = last.perUnit?.per;
    if (per == null) return const [];
    return [
      for (final p in points)
        if (p.perUnit case final u? when u.per == per)
          (date: p.date, cents: u.cents, store: p.store),
    ];
  }

  /// Variation du prix unitaire entre le premier et le dernier achat
  /// comparables (0,08 : +8 %). Null avec un seul achat.
  double? get change {
    final c = comparable;
    if (c.length < 2 || c.first.cents == 0) return null;
    return (c.last.cents - c.first.cents) / c.first.cents;
  }

  /// Le dernier prix connu dans chaque magasin, le moins cher d'abord.
  List<StorePrice> get stores {
    final per = last.perUnit?.per;
    final byStore = <String, StorePrice>{};
    for (final p in points) {
      final u = p.perUnit;
      if (p.store.trim().isEmpty || u == null || u.per != per) continue;
      byStore[normalize(p.store)] = StorePrice(
        p.store.trim(),
        u.cents,
        u.per,
        p.date,
      );
    }
    return byStore.values.toList()..sort((a, b) => a.cents.compareTo(b.cents));
  }

  /// Le magasin le moins cher, s'il l'est vraiment (au moins 5 %) et
  /// différent du dernier magasin fréquenté.
  StorePrice? get cheaperElsewhere {
    final s = stores;
    if (s.length < 2) return null;
    final lastStore = normalize(last.store);
    final best = s.first;
    final here = s.where((x) => normalize(x.store) == lastStore).firstOrNull;
    if (here == null || normalize(best.store) == lastStore) return null;
    return best.cents <= here.cents * 0.95 ? best : null;
  }
}

/// Les prix suivis, regroupés par aliment, le dernier acheté d'abord.
/// Les lots chiffrés hors passage en caisse comptent aussi (sans doublon).
List<PriceTrack> priceTracks(
  List<Purchase> purchases, {
  List<Lot> lots = const [],
}) {
  final all = <PricePoint>[
    for (final p in purchases)
      for (final l in p.lines)
        if (l.priceCents case final c? when c > 0)
          PricePoint(l.name, c, l.quantity, l.unit, p.date, store: p.store),
  ];
  String key(PricePoint p) =>
      '${normalize(p.name)}|${dayOf(p.date)}|${p.cents}';
  final seen = {for (final p in all) key(p)};
  for (final l in lots) {
    if ((l.priceCents, l.boughtQuantity) case (final c?, final q?)
        when c > 0 && q > 0) {
      final p = PricePoint(l.name, c, q, l.unit, l.added);
      if (seen.add(key(p))) all.add(p);
    }
  }
  all.sort((a, b) => a.date.compareTo(b.date));
  final groups = <List<PricePoint>>[];
  for (final p in all) {
    final g = groups.where((g) => sameFood(g.first.name, p.name)).firstOrNull;
    if (g == null) {
      groups.add([p]);
    } else {
      g.add(p);
    }
  }
  return [for (final g in groups) PriceTrack(g.last.name, g)]
    ..sort((a, b) => b.last.date.compareTo(a.last.date));
}

/// Le suivi d'un aliment, s'il a déjà été payé.
PriceTrack? trackFor(String name, List<PriceTrack> tracks) =>
    tracks.where((t) => sameFood(t.name, name)).firstOrNull;

/// Ce que coûterait une liste dans un magasin, d'après les derniers prix
/// payés là-bas.
class BasketAtStore {
  const new(this.store, this.cents, this.priced, this.total);
  final String store;
  final int cents;

  /// Articles dont le prix est connu dans ce magasin, sur [total].
  final int priced;
  final int total;
}

/// Compare la liste de courses entre les magasins déjà fréquentés. Seuls
/// les articles connus dans tous les magasins comparés comptent, pour
/// comparer des paniers identiques.
List<BasketAtStore> compareBaskets(
  List<ShoppingItem> items,
  List<Purchase> purchases,
) {
  final names = {
    for (final p in purchases)
      if (p.store.trim().isNotEmpty) normalize(p.store): p.store.trim(),
  };
  if (names.length < 2 || items.isEmpty) return const [];
  // Le dernier prix de chaque article dans chaque magasin.
  final costs = <String, Map<String, int>>{};
  for (final i in items) {
    for (final p in purchases) {
      final s = normalize(p.store);
      if (s.isEmpty) continue;
      for (final l in p.lines) {
        final c = l.priceCents;
        if (c == null || c <= 0 || !sameFood(l.name, i.name)) continue;
        final r = convertRatio(i.quantity, i.unit, l.quantity, l.unit);
        if (r == null) continue;
        (costs[s] ??= {})[i.id] = (c * r).round();
      }
    }
  }
  final stores = costs.keys.toList();
  if (stores.length < 2) return const [];
  final shared = items
      .where((i) => stores.every((s) => costs[s]!.containsKey(i.id)))
      .toList();
  if (shared.isEmpty) return const [];
  return [
    for (final s in stores)
      BasketAtStore(
        names[s]!,
        shared.fold(0, (sum, i) => sum + costs[s]![i.id]!),
        shared.length,
        items.length,
      ),
  ]..sort((a, b) => a.cents.compareTo(b.cents));
}
