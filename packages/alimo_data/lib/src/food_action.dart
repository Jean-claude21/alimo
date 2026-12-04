import 'dart:convert';
import 'dart:math';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/src/care.dart';
import 'package:alimo_data/src/foods.dart';
import 'package:alimo_data/src/ops.dart';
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

  /// Registre de conservation : appliqué aux lots au rangement (spec 006).
  /// Null tant qu'il n'est pas chargé : les lots restent sans repères.
  CareGuide? guide;

  /// Allergènes et régimes (spec 017). Null tant qu'ils ne sont pas chargés :
  /// aucune vérification n'est alors affichée.
  ConstraintRules? rules;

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

  /// Efface toute la mémoire de ce téléphone (suppression de compte, RGPD).
  Future<void> eraseAll() => _commit(const Household());

  // --- Lots ---------------------------------------------------------------

  /// Donne leurs repères de conservation aux lots rangés avant le registre.
  /// Ne touche ni aux dates ni à l'historique.
  Future<void> applyCareToAll() async {
    final g = guide;
    if (g == null || _state.lots.every((l) => l.care != null)) return;
    var changed = false;
    final lots = [
      for (final l in _state.lots)
        if (l.care == null)
          switch (g.careFor(l.name)) {
            final c? => () {
              changed = true;
              return l.copyWith(care: c);
            }(),
            null => l,
          }
        else
          l,
    ];
    if (changed) await _commit(_state.copyWith(lots: lots));
  }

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
          photo: d.photo,
          spot: d.spot,
          care: guide?.careFor(d.name),
          allergens: d.allergens,
          traces: d.traces,
          priceCents: d.priceCents,
          boughtQuantity: d.priceCents == null ? null : d.quantity,
          events: [LotEvent(type: LotEventType.achat, date: today)],
        ),
    ];
    await _commit(_state.copyWith(lots: [..._state.lots, ...added]));
    Ops.instance
      ..count('lot.added', added.length)
      ..count('lot.with_date', added.where((l) => l.expiry != null).length);
    return added.length;
  }

  Future<void> editLot(String id, LotDraft d) {
    Ops.instance.count('lot.edited');
    final l = lot(id)!;
    final type = l.zone != d.zone || l.spot != d.spot
        ? LotEventType.rangement
        : LotEventType.correction;
    // Nouveau nom : nouvelle catégorie ; même catégorie : l'état choisi reste.
    final matched = guide?.match(d.name);
    final care = matched == null
        ? null
        : guide!.care(
            matched,
            state: matched.id == l.care?.id ? l.care!.state : '',
          );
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
        spot: d.spot,
        care: care,
        clearCare: care == null && guide != null,
        // Prix changé : il vaut pour la quantité indiquée maintenant.
        priceCents: d.priceCents,
        boughtQuantity: d.priceCents != null && d.priceCents != l.priceCents
            ? d.quantity
            : null,
        clearPrice: d.priceCents == null,
        lastSeen: now,
        events: [
          ...l.events,
          LotEvent(type: type, date: now),
        ],
      ),
    );
  }

  /// Déplace un lot (autre zone ou emplacement précis).
  Future<void> moveLot(String id, Zone zone, {String spot = ''}) {
    final l = lot(id);
    if (l == null) return Future.value();
    return _replace(
      l.copyWith(
        zone: zone,
        spot: spot,
        lastSeen: now,
        events: [
          ...l.events,
          LotEvent(type: LotEventType.rangement, date: now, note: spot),
        ],
      ),
    );
  }

  /// État d'un produit sans date (« Encore verte », « Tranché ») : il fixe
  /// l'estimation. L'estimation part toujours de l'achat.
  Future<void> setLotState(String id, String state) {
    Ops.instance.count('estimate.corrected');
    final l = lot(id);
    final c = l == null ? null : guide?.byId(l.care?.id ?? '');
    if (l == null || c == null) return Future.value();
    final label = c.states.where((s) => s.id == state).firstOrNull?.label;
    return _replace(
      l.copyWith(
        care: guide!.care(c, state: state),
        lastSeen: now,
        events: [
          ...l.events,
          LotEvent(
            type: LotEventType.correction,
            date: now,
            note: label == null ? null : 'État : $label',
          ),
        ],
      ),
    );
  }

  /// « J'en ai utilisé » : retire une partie. Zéro ou moins retire le lot.
  Future<void> useSome(String id, double used) {
    Ops.instance.count('lot.used_some');
    final l = lot(id);
    if (l == null || used <= 0) return Future.value();
    final left = l.quantity - used;
    if (left <= 0) return logLotEvent(id, LotEventType.consommation, now);
    return _commit(
      _state.copyWith(
        lots: [
          for (final x in _state.lots)
            if (x.id == id)
              l.copyWith(
                quantity: left,
                lastSeen: now,
                events: [
                  ...l.events,
                  LotEvent(type: LotEventType.utilisation, date: now),
                ],
              )
            else
              x,
        ],
        outcomes: _withOutcome(l, OutcomeKind.eaten, used),
      ),
    );
  }

  /// Garde la trace de ce que devient un aliment (spec 019), avec sa valeur.
  List<LotOutcome> _withOutcome(Lot l, OutcomeKind kind, double qty) {
    final all = [
      ..._state.outcomes,
      LotOutcome(
        lotId: l.id,
        name: l.name,
        kind: kind,
        date: now,
        quantity: qty,
        unit: l.unit,
        valueCents: l.valueOf(qty),
      ),
    ];
    // Un historique borné : la mémoire du foyer reste légère.
    return all.length > 600 ? all.sublist(all.length - 600) : all;
  }

  /// Annule le dernier geste : remet le lot tel qu'il était (ou le rajoute
  /// s'il avait été retiré).
  Future<void> restoreLot(Lot before) {
    Ops.instance.count('gesture.undone');
    return _restore(before);
  }

  Future<void> _restore(Lot before) => _commit(
    _state.copyWith(
      // Le geste annulé n'a pas eu lieu : sa trace disparaît aussi.
      outcomes: switch (_state.outcomes.lastIndexWhere(
        (o) => o.lotId == before.id,
      )) {
        -1 => _state.outcomes,
        final i => [..._state.outcomes]..removeAt(i),
      },
      lots: _state.lots.any((l) => l.id == before.id)
          ? [
              for (final l in _state.lots)
                if (l.id == before.id) before else l,
            ]
          : [..._state.lots, before],
    ),
  );

  Future<void> logLotEvent(
    String id,
    LotEventType type,
    DateTime day, {
    DateTime? reminder,
  }) {
    final l = lot(id)!;
    Ops.instance.count('lot.${type.name}');
    var next = l.copyWith(
      lastSeen: now,
      events: [
        ...l.events,
        LotEvent(type: type, date: day, reminder: reminder),
      ],
    );
    // La date imprimée n'est jamais effacée : le moteur sait qu'après une
    // décongélation elle ne compte plus (spec 006).
    switch (type) {
      case LotEventType.ouverture ||
          LotEventType.decoupe ||
          LotEventType.transfert:
        next = next.copyWith(opened: true);
      case LotEventType.congelation:
        next = next.copyWith(zone: Zone.congelateur, spot: '');
      case LotEventType.decongelation:
        next = next.copyWith(zone: Zone.frigo, spot: '');
      case LotEventType.consommation || LotEventType.perte || LotEventType.don:
        next = next.copyWith(quantity: 0);
      case LotEventType.achat ||
          LotEventType.correction ||
          LotEventType.rangement ||
          LotEventType.verification ||
          LotEventType.utilisation:
        break;
    }
    if (next.quantity <= 0) {
      return _commit(
        _state.copyWith(
          lots: _state.lots.where((x) => x.id != id).toList(),
          outcomes: _withOutcome(l, switch (type) {
            LotEventType.perte => OutcomeKind.lost,
            LotEventType.don => OutcomeKind.given,
            _ => OutcomeKind.eaten,
          }, l.quantity),
        ),
      );
    }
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

  /// Magic Reset d'une zone (spec 015) : applique en une fois le relevé
  /// confirmé. Les lots sans relevé et les autres zones restent intacts.
  /// [merge] regroupe des doublons (voir [duplicateGroups]).
  Future<ResetSummary> resetZone(
    Zone zone,
    Map<String, ResetEntry> entries, {
    List<List<String>> merge = const [],
  }) async {
    final today = now;
    var confirmed = 0;
    var corrected = 0;
    var removed = 0;
    final byId = <String, Lot>{};
    for (final l in _state.lots) {
      final e = l.zone == zone ? entries[l.id] : null;
      if (e == null) {
        byId[l.id] = l;
      } else if (!e.present || (e.quantity ?? 1) <= 0) {
        removed++;
      } else {
        final change = e.quantity != null && e.quantity != l.quantity;
        change ? corrected++ : confirmed++;
        byId[l.id] = l.copyWith(
          quantity: e.quantity,
          lastSeen: today,
          events: [
            ...l.events,
            LotEvent(
              type: change
                  ? LotEventType.correction
                  : LotEventType.verification,
              date: today,
              note: 'Magic Reset',
            ),
          ],
        );
      }
    }
    var merged = 0;
    for (final group in merge) {
      final lots = [
        for (final id in group)
          if (byId[id] case final l? when l.zone == zone) l,
      ]..sort((a, b) => a.added.compareTo(b.added));
      if (lots.length < 2) continue;
      final keep = lots.first;
      byId[keep.id] = keep.copyWith(
        quantity: lots.fold<double>(0, (s, l) => s + l.quantity),
        lastSeen: today,
        events: [
          for (final l in lots) ...l.events,
          LotEvent(
            type: LotEventType.correction,
            date: today,
            note: 'Regroupé (${lots.length} lots)',
          ),
        ]..sort((a, b) => a.date.compareTo(b.date)),
      );
      for (final l in lots.skip(1)) {
        byId.remove(l.id);
      }
      merged += lots.length - 1;
    }
    await _commit(
      _state.copyWith(lots: [for (final l in _state.lots) ?byId[l.id]]),
    );
    return (
      confirmed: confirmed,
      corrected: corrected,
      removed: removed,
      merged: merged,
    );
  }

  /// Photo du lot (source ou prise par le foyer), ou retrait avec ''.
  Future<void> setLotPhoto(String id, String photo) {
    final l = lot(id);
    if (l == null) return Future.value();
    return _replace(l.copyWith(photo: photo));
  }

  Future<void> _replace(Lot lot) => _commit(
    _state.copyWith(
      lots: [
        for (final l in _state.lots)
          if (l.id == lot.id) lot else l,
      ],
    ),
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
    // Ce que la recette a pris à chaque lot (spec 019), et d'où viennent les
    // restes (spec 016).
    var outcomes = _state.outcomes;
    final origins = <(Lot, double)>[];
    for (final before in _state.lots) {
      final after = lots.where((l) => l.id == before.id).firstOrNull;
      final used = before.quantity - (after?.quantity ?? 0);
      if (used > 0.0001) {
        origins.add((before, used));
        outcomes = [
          ...outcomes,
          LotOutcome(
            lotId: before.id,
            name: before.name,
            kind: OutcomeKind.eaten,
            date: today,
            quantity: used,
            unit: before.unit,
            valueCents: before.valueOf(used),
          ),
        ];
      }
    }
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
          care: switch (guide?.byId('reste')) {
            final c? => guide!.care(c),
            null => null,
          },
          events: [
            LotEvent(type: LotEventType.achat, date: today, note: 'Restes'),
          ],
          allergens: {for (final (l, _) in origins) ...l.allergens}.toList(),
          traces: {for (final (l, _) in origins) ...l.traces}.toList(),
          madeFrom: _lineage(origins),
        ),
      ];
    }
    await _commit(
      _state.copyWith(
        lots: lots,
        outcomes: outcomes,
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

  /// Origines d'une préparation : chaque lot pris, et ses propres origines
  /// quand c'était déjà une préparation (un bouillon dans une soupe).
  static List<LotOrigin> _lineage(List<(Lot, double)> used) => [
    for (final (l, q) in used) ...[LotOrigin.of(l, q), ...l.madeFrom],
  ];

  /// Préparation maison (spec 016) : une sauce, un bouillon, une compote. Les
  /// quantités prises sortent de leurs lots ; la préparation devient un lot
  /// avec sa date de restes, les allergènes et les origines de ce qu'elle
  /// contient, et la valeur de ce qui y est entré. Rend son identifiant.
  Future<String> makePreparation({
    required String name,
    required double quantity,
    required String unit,
    required Zone zone,
    required Map<String, double> uses,
  }) async {
    final today = now;
    final used = <(Lot, double)>[
      for (final l in _state.lots)
        if (uses[l.id] case final q? when q > 0) (l, q.clamp(0, l.quantity)),
    ];
    final values = [for (final (l, q) in used) l.valueOf(q)];
    final value = values.every((v) => v != null) && values.isNotEmpty
        ? values.fold<int>(0, (a, v) => a + v!)
        : null;
    final id = newId();
    final prep = Lot(
      id: id,
      name: name,
      quantity: quantity,
      unit: unit,
      zone: zone,
      added: today,
      lastSeen: today,
      dateKind: DateKind.dlc,
      expiry: leftoverExpiry(zone, today),
      care: switch (guide?.byId('reste')) {
        final c? => guide!.care(c),
        null => null,
      },
      events: [
        LotEvent(
          type: LotEventType.achat,
          date: today,
          note: 'Préparation maison',
        ),
      ],
      allergens: {for (final (l, _) in used) ...l.allergens}.toList(),
      traces: {for (final (l, _) in used) ...l.traces}.toList(),
      priceCents: value,
      boughtQuantity: value == null ? null : quantity,
      madeFrom: _lineage(used),
    );
    await _commit(
      _state.copyWith(
        lots: [
          for (final l in _state.lots)
            if (uses[l.id] case final q? when q > 0)
              if (l.quantity - q > 0.0001)
                l.copyWith(
                  quantity: l.quantity - q,
                  opened: true,
                  lastSeen: today,
                )
              else
                ...[]
            else
              l,
          prep,
        ],
      ),
    );
    return id;
  }

  /// Équipement de cuisine du foyer (spec 016).
  Future<void> setEquipment(Set<String> ids) =>
      _commit(_state.copyWith(equipment: ids));

  Future<void> markTechniqueSeen(String id) =>
      _commit(_state.copyWith(techniquesSeen: {..._state.techniquesSeen, id}));

  // --- Planning et courses ------------------------------------------------

  Future<void> planMeal(
    String? id,
    String recipeId,
    DateTime day,
    int servings, {
    String slot = 'soir',
  }) => planMeals([
    PlannedMeal(
      id: id ?? newId(),
      recipeId: recipeId,
      day: dayOf(day),
      servings: servings,
      slot: slot,
    ),
  ]);

  /// Ajoute ou remplace plusieurs repas d'un coup (remplir la semaine).
  Future<void> planMeals(List<PlannedMeal> meals) {
    final ids = {for (final m in meals) m.id};
    final plan =
        [
          for (final p in _state.plan)
            if (!ids.contains(p.id)) p,
          ...meals,
        ]..sort((a, b) {
          final d = a.day.compareTo(b.day);
          return d != 0 ? d : slotOrder(a.slot).compareTo(slotOrder(b.slot));
        });
    return _commit(_state.copyWith(plan: plan));
  }

  /// Adopte un plan composé (spec 020) : chaque repas remplace celui déjà
  /// prévu au même jour et au même créneau.
  Future<void> adoptPlan(List<PlannedMeal> meals) {
    final taken = {for (final m in meals) '${dayOf(m.day)}|${m.slot}'};
    final kept = [
      for (final p in _state.plan)
        if (!taken.contains('${dayOf(p.day)}|${p.slot}')) p,
    ];
    return _commit(_state.copyWith(plan: kept)).then((_) => planMeals(meals));
  }

  /// Met les besoins du planning dans la liste (spec 008) : un article déjà
  /// présent prend la quantité et l'urgence du planning s'il n'est pas coché.
  /// Renvoie le nombre d'articles ajoutés ou mis à jour.
  Future<int> addPlanNeeds(List<PlanNeed> needs) async {
    var changed = 0;
    final shopping = [..._state.shopping];
    for (final n in needs) {
      final meals = n.meals.join(', ');
      final i = shopping.indexWhere(
        (s) => !s.checked && sameFood(s.name, n.name),
      );
      if (i >= 0) {
        final s = shopping[i];
        final sameUnit = normalize(s.unit) == normalize(n.unit);
        final next = s.copyWith(
          quantity: sameUnit && s.quantity < n.quantity ? n.quantity : null,
          need: n.level.name,
          forMeals: meals,
        );
        if (next.quantity != s.quantity ||
            next.need != s.need ||
            next.forMeals != s.forMeals) {
          shopping[i] = next;
          changed++;
        }
      } else {
        shopping.add(
          ShoppingItem(
            id: newId(),
            name: n.name,
            quantity: n.quantity,
            unit: n.unit,
            need: n.level.name,
            forMeals: meals,
          ),
        );
        changed++;
      }
    }
    if (changed > 0) await _commit(_state.copyWith(shopping: shopping));
    return changed;
  }

  Future<void> removePlanned(String id) => _commit(
    _state.copyWith(plan: _state.plan.where((p) => p.id != id).toList()),
  );

  /// Enregistre une recette du foyer (spec 007), nouvelle ou modifiée.
  Future<void> saveRecipe(Recipe recipe) {
    final exists = _state.recipes.any((r) => r.id == recipe.id);
    return _commit(
      _state.copyWith(
        recipes: exists
            ? [
                for (final r in _state.recipes)
                  if (r.id == recipe.id) recipe else r,
              ]
            : [recipe, ..._state.recipes],
      ),
    );
  }

  /// Retire une recette du foyer et les repas encore prévus avec elle.
  Future<void> deleteRecipe(String id) => _commit(
    _state.copyWith(
      recipes: [
        for (final r in _state.recipes)
          if (r.id != id) r,
      ],
      plan: [
        for (final p in _state.plan)
          if (p.recipeId != id) p,
      ],
    ),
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

  /// Un ticket lu (photo ou texte) devient un achat chiffré : il compte
  /// dans le budget et le suivi des prix. Rien si aucune ligne n'a de prix.
  Future<Purchase?> recordTicket(
    List<LotDraft> drafts, {
    String store = '',
  }) async {
    final priced = [
      for (final d in drafts)
        if (d.selected && d.name.trim().isNotEmpty && d.priceCents != null) d,
    ];
    if (priced.isEmpty) return null;
    final purchase = Purchase(
      id: newId(),
      date: now,
      totalCents: priced.fold(0, (s, d) => s + d.priceCents!),
      items: [for (final d in priced) d.name.trim()],
      store: store.trim(),
      lines: [
        for (final d in priced)
          PurchaseLine(
            name: d.name.trim(),
            quantity: d.quantity,
            unit: d.unit,
            priceCents: d.priceCents,
          ),
      ],
    );
    await _commit(_state.copyWith(purchases: [..._state.purchases, purchase]));
    Ops.instance.count('purchase.ticket');
    return purchase;
  }

  /// Enregistre les achats cochés au total réellement payé. Renvoie les
  /// lignes à ranger (préremplies) ; le rangement reste une confirmation.
  /// Achats réels (spec 009) : le total payé et, si connus, les prix de
  /// chaque article coché. Renvoie les lots à ranger, avec leur prix.
  Future<List<LotDraft>> recordPurchase(
    int totalCents, {
    Map<String, int> prices = const {},
    String store = '',
  }) async {
    final bought = _state.shopping.where((s) => s.checked).toList();
    int? price(ShoppingItem b) => prices[b.id] ?? b.priceCents;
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
            store: store.trim(),
            lines: [
              for (final b in bought)
                PurchaseLine(
                  name: b.name,
                  quantity: b.quantity,
                  unit: b.unit,
                  priceCents: price(b),
                ),
            ],
          ),
        ],
      ),
    );
    Ops.instance.count('purchase.recorded');
    return [
      for (final b in bought)
        LotDraft(
          name: b.name,
          quantity: b.quantity,
          unit: b.unit,
          priceCents: price(b),
        ),
    ];
  }

  /// Dépensé entre deux dates (incluses).
  int spentBetween(DateTime from, DateTime to) => _state.purchases
      .where((p) => !p.date.isBefore(from) && !p.date.isAfter(to))
      .fold(0, (sum, p) => sum + p.totalCents);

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

  /// Profil alimentaire d'un membre (spec 017). Les allergies sont des
  /// données de santé : l'écran demande le consentement avant (consentAt).
  Future<void> saveProfile(String memberId, FoodProfile profile) => _commit(
    _state.copyWith(
      members: [
        for (final m in _state.members)
          if (m.id == memberId) m.copyWith(profile: profile) else m,
      ],
    ),
  );

  /// Vérifie un aliment pour tout le foyer ; null sans règles chargées.
  ConstraintCheck? checkLotFor(Lot lot) {
    final r = rules;
    return r == null ? null : checkLot(r, lot, _state.members);
  }

  Future<void> saveAlertSettings(AlertSettings settings) =>
      _commit(_state.copyWith(alerts: settings));
}

/// Relevé d'un lot pendant un Magic Reset : là (avec une autre quantité
/// éventuelle) ou plus là.
class ResetEntry {
  const new({required this.present, this.quantity});
  final bool present;
  final double? quantity;
}

typedef ResetSummary = ({
  int confirmed,
  int corrected,
  int removed,
  int merged,
});

/// Doublons regroupables d'une zone : même aliment (casse et accents
/// ignorés), même unité, même date et aucun ouvert. Deux dates différentes
/// restent deux lots : on ne mélange jamais une date plus courte avec une
/// plus longue (principe VI).
List<List<Lot>> duplicateGroups(Iterable<Lot> lots) {
  final groups = <String, List<Lot>>{};
  for (final l in lots) {
    if (l.opened) continue;
    final d = l.expiry;
    final key = [
      l.zone.name,
      foldName(l.name),
      l.unit,
      l.dateKind.name,
      if (d != null) '${d.year}-${d.month}-${d.day}',
    ].join('|');
    (groups[key] ??= []).add(l);
  }
  return [
    for (final g in groups.values)
      if (g.length > 1) g,
  ];
}
