import 'dart:convert';
import 'dart:math';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stockage local de l'état du foyer. Interface pour pouvoir passer à Drift
/// et à la synchronisation (spec 002) sans toucher aux écrans.
abstract interface class HouseholdStore {
  Future<Household> load();
  Future<void> save(Household household);
}

class PrefsHouseholdStore implements HouseholdStore {
  static const _key = 'alimo.household.v1';

  @override
  Future<Household> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const Household();
    return Household.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
  }

  @override
  Future<void> save(Household household) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(household.toJson()));
  }
}

class MemoryHouseholdStore implements HouseholdStore {
  new([this._value = const Household()]);
  Household _value;
  @override
  Future<Household> load() async => _value;
  @override
  Future<void> save(Household household) async => _value = household;
}

final _random = Random();
String newId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
    '${_random.nextInt(0x3fffffff).toRadixString(36)}';

/// Food Action : le seul chemin d'écriture de la mémoire du foyer.
/// Chaque méthode est une commande confirmée par l'utilisateur.
class FoodAction extends ChangeNotifier {
  new(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final HouseholdStore _store;
  final DateTime Function() _clock;
  Household _state = const Household();
  bool _ready = false;

  Household get state => _state;
  bool get ready => _ready;
  DateTime get now => _clock();

  Future<void> init() async {
    _state = await _store.load();
    _ready = true;
    notifyListeners();
  }

  Future<void> _commit(Household next) async {
    _state = next;
    notifyListeners();
    await _store.save(next);
  }

  /// Remplace l'état par celui fusionné avec le foyer en ligne (décision
  /// 0010). Réservé à la synchronisation : les écrans passent par les commandes.
  Future<void> applySynced(Household merged) => _commit(merged);

  Lot? lot(String id) => _state.lots.where((l) => l.id == id).firstOrNull;

  Future<void> start() => _commit(_state.copyWith(started: true));

  // --- Lots ---------------------------------------------------------------

  Future<int> addLots(List<LotDraft> drafts) async {
    final today = now;
    final added = [
      for (final d in drafts.where(
        (d) => d.selected && d.name.trim().isNotEmpty,
      ))
        Lot(
          id: newId(),
          name: d.name.trim(),
          quantity: d.quantity,
          unit: d.unit,
          zone: d.zone,
          added: today,
          lastSeen: today,
          dateKind: d.dateKind,
          expiry: d.expiry,
          lotNumber: d.lotNumber,
          gtin: d.gtin,
          events: [LotEvent(type: LotEventType.achat, date: today)],
        ),
    ];
    await _commit(_state.copyWith(lots: [..._state.lots, ...added]));
    return added.length;
  }

  Future<void> editLot(String id, LotDraft d) {
    final l = lot(id)!;
    final type = l.zone != d.zone
        ? LotEventType.rangement
        : LotEventType.correction;
    return _replace(
      l.copyWith(
        name: d.name.trim(),
        quantity: d.quantity,
        unit: d.unit,
        zone: d.zone,
        dateKind: d.dateKind,
        expiry: d.expiry,
        clearExpiry: d.expiry == null,
        lotNumber: d.lotNumber,
        gtin: d.gtin,
        lastSeen: now,
        events: [
          ...l.events,
          LotEvent(type: type, date: now),
        ],
      ),
    );
  }

  Future<void> logLotEvent(
    String id,
    LotEventType type,
    DateTime day, {
    DateTime? reminder,
  }) {
    final l = lot(id)!;
    var next = l.copyWith(
      lastSeen: now,
      events: [
        ...l.events,
        LotEvent(type: type, date: day, reminder: reminder),
      ],
    );
    switch (type) {
      case LotEventType.ouverture:
        next = next.copyWith(opened: true);
      case LotEventType.congelation:
        next = next.copyWith(zone: Zone.congelateur);
      case LotEventType.decongelation:
        next = next.copyWith(
          zone: Zone.frigo,
          dateKind: DateKind.dlc,
          expiry: dayOf(day).add(const Duration(days: 1)),
        );
      case LotEventType.consommation || LotEventType.perte:
        next = next.copyWith(quantity: 0);
      case LotEventType.achat ||
          LotEventType.correction ||
          LotEventType.rangement ||
          LotEventType.verification:
        break;
    }
    if (next.quantity <= 0) return _remove(id);
    return _replace(next);
  }

  /// Réconcilier : le lot est là (confiance rétablie) ou n'est plus là.
  Future<void> verifyLot(String id, {required bool present}) {
    if (!present) return logLotEvent(id, LotEventType.perte, now);
    final l = lot(id)!;
    return _replace(
      l.copyWith(
        lastSeen: now,
        events: [
          ...l.events,
          LotEvent(type: LotEventType.verification, date: now),
        ],
      ),
    );
  }

  Future<void> _replace(Lot lot) => _commit(
    _state.copyWith(
      lots: [
        for (final l in _state.lots)
          if (l.id == lot.id) lot else l,
      ],
    ),
  );

  Future<void> _remove(String id) => _commit(
    _state.copyWith(lots: _state.lots.where((l) => l.id != id).toList()),
  );

  // --- Repas ----------------------------------------------------------------

  /// Fin de repas en un geste : déduit les ingrédients, range les restes,
  /// enregistre le repas.
  Future<void> logMeal(
    Recipe recipe, {
    required int eaten,
    required int left,
    required Zone leftoversZone,
    required bool deductStock,
  }) async {
    final today = now;
    var lots = deductStock
        ? deduct(recipe, eaten + left, _state.lots, today)
        : _state.lots;
    if (left > 0) {
      lots = [
        ...lots,
        Lot(
          id: newId(),
          name: 'Restes · ${recipe.title}',
          quantity: left.toDouble(),
          unit: 'portions',
          zone: leftoversZone,
          added: today,
          lastSeen: today,
          dateKind: DateKind.dlc,
          expiry: leftoverExpiry(leftoversZone, today),
          events: [
            LotEvent(type: LotEventType.achat, date: today, note: 'Restes'),
          ],
        ),
      ];
    }
    await _commit(
      _state.copyWith(
        lots: lots,
        meals: [
          ..._state.meals,
          MealLog(
            id: newId(),
            recipeId: recipe.id,
            date: today,
            portionsEaten: eaten,
            portionsLeft: left,
          ),
        ],
      ),
    );
  }

  Future<void> markTechniqueSeen(String id) =>
      _commit(_state.copyWith(techniquesSeen: {..._state.techniquesSeen, id}));

  // --- Planning et courses ------------------------------------------------

  Future<void> planMeal(
    String? id,
    String recipeId,
    DateTime day,
    int servings,
  ) {
    final meal = PlannedMeal(
      id: id ?? newId(),
      recipeId: recipeId,
      day: dayOf(day),
      servings: servings,
    );
    final plan = [
      for (final p in _state.plan)
        if (p.id != meal.id) p,
      meal,
    ]..sort((a, b) => a.day.compareTo(b.day));
    return _commit(_state.copyWith(plan: plan));
  }

  Future<void> removePlanned(String id) => _commit(
    _state.copyWith(plan: _state.plan.where((p) => p.id != id).toList()),
  );

  Future<void> saveShoppingItem(ShoppingItem item) {
    final exists = _state.shopping.any((s) => s.id == item.id);
    return _commit(
      _state.copyWith(
        shopping: exists
            ? [
                for (final s in _state.shopping)
                  if (s.id == item.id) item else s,
              ]
            : [..._state.shopping, item],
      ),
    );
  }

  Future<void> removeShoppingItem(String id) => _commit(
    _state.copyWith(
      shopping: _state.shopping.where((s) => s.id != id).toList(),
    ),
  );

  Future<int> addMissingToShopping(List<Ingredient> missing) async {
    final known = _state.shopping.map((s) => normalize(s.name)).toSet();
    final added = [
      for (final i in missing)
        if (!known.contains(normalize(i.name)))
          ShoppingItem(
            id: newId(),
            name: i.name,
            quantity: i.quantity,
            unit: i.unit,
            priceCents: lastPriceCents(i.name),
          ),
    ];
    await _commit(_state.copyWith(shopping: [..._state.shopping, ...added]));
    return added.length;
  }

  /// Dernier prix payé connu pour cet article (achats réels du foyer).
  int? lastPriceCents(String name) => _state.shopping
      .where(
        (s) => normalize(s.name) == normalize(name) && s.priceCents != null,
      )
      .map((s) => s.priceCents)
      .lastOrNull;

  /// Enregistre les achats cochés au total réellement payé. Renvoie les
  /// lignes à ranger (préremplies) ; le rangement reste une confirmation.
  Future<List<LotDraft>> recordPurchase(int totalCents) async {
    final bought = _state.shopping.where((s) => s.checked).toList();
    await _commit(
      _state.copyWith(
        shopping: _state.shopping.where((s) => !s.checked).toList(),
        purchases: [
          ..._state.purchases,
          Purchase(
            id: newId(),
            date: now,
            totalCents: totalCents,
            items: [for (final b in bought) b.name],
          ),
        ],
      ),
    );
    return [
      for (final b in bought)
        LotDraft(name: b.name, quantity: b.quantity, unit: b.unit),
    ];
  }

  Future<void> setWeeklyBudget(int cents) =>
      _commit(_state.copyWith(weeklyBudgetCents: cents));

  /// Dépensé depuis lundi.
  int spentThisWeekCents() {
    final today = dayOf(now);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return _state.purchases
        .where((p) => !p.date.isBefore(monday))
        .fold(0, (sum, p) => sum + p.totalCents);
  }

  // --- Foyer et réglages --------------------------------------------------

  Future<void> addMember(String name) => _commit(
    _state.copyWith(
      members: [
        ..._state.members,
        Member(id: newId(), name: name.trim()),
      ],
    ),
  );

  Future<void> saveAlertSettings(AlertSettings settings) =>
      _commit(_state.copyWith(alerts: settings));
}
