// Modèles du foyer. Classes immuables écrites à la main, JSON explicite.

/// Emplacement d'un lot dans la cuisine.
enum Zone {
  frigo('Frigo'),
  placard('Placard'),
  congelateur('Congélateur');

  new(this.label);
  final String label;

  static Zone parse(String? value) => Zone.values.firstWhere(
    (z) => z.name == value || z.label == value,
    orElse: () => Zone.frigo,
  );
}

/// Type de date imprimée sur l'emballage.
enum DateKind {
  none('Non renseigné'),
  dlc('DLC'),
  ddm('DDM');

  new(this.label);
  final String label;

  static DateKind parse(String? value) => DateKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => DateKind.none,
  );
}

/// Opérations du journal d'un lot (reprises du prototype).
enum LotEventType {
  achat('Ajout'),
  ouverture('Ouverture'),
  congelation('Congélation'),
  decongelation('Décongélation'),
  consommation('Consommation'),
  perte('Perte'),
  correction('Correction'),
  rangement('Déplacement'),
  verification('Vérification'),
  decoupe('Découpé'),
  transfert('Transvasé'),
  utilisation('Utilisé en partie'),
  don('Donné');

  new(this.label);
  final String label;

  static LotEventType parse(String? value) => LotEventType.values.firstWhere(
    (t) => t.name == value,
    orElse: () => LotEventType.correction,
  );
}

/// Unités proposées dans les formulaires (prototype).
const List<String> kUnits = [
  'pièces',
  'g',
  'kg',
  'mL',
  'L',
  'pots',
  'portions',
  'paquets',
  'bouteilles',
];

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
String? _iso(DateTime? d) => d == null ? null : _day(d);
String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Date seule (minuit local).
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

class LotEvent {
  const new({required this.type, required this.date, this.note, this.reminder});

  factory fromJson(Map<String, Object?> j) => LotEvent(
    type: LotEventType.parse(j['type'] as String?),
    date: _date(j['date']) ?? DateTime(2000),
    note: j['note'] as String?,
    reminder: _date(j['reminder']),
  );

  final LotEventType type;
  final DateTime date;
  final String? note;
  final DateTime? reminder;

  Map<String, Object?> toJson() => {
    'type': type.name,
    'date': _iso(date),
    if (note != null) 'note': note,
    if (reminder != null) 'reminder': _iso(reminder),
  };
}

/// Repères de conservation appliqués à un lot : copie, au moment du rangement,
/// d'une catégorie du registre (`assets/content/conservation.json`, spec 006).
/// Les durées sont en jours ; une durée absente veut dire « pas d'estimation » :
/// on s'en remet à la date imprimée, ou on la demande.
class Care {
  const new({
    required this.id,
    required this.label,
    this.days = const {},
    this.opened,
    this.thawed,
    this.freeze = false,
    this.state = '',
    this.version = '',
  });

  factory fromJson(Map<String, Object?> j) => Care(
    id: j['id']! as String,
    label: j['label'] as String? ?? '',
    days: {
      for (final MapEntry(:key, :value)
          in ((j['days'] as Map?) ?? const {}).entries)
        if (value is num) Zone.parse(key as String): value.toInt(),
    },
    opened: (j['opened'] as num?)?.toInt(),
    thawed: (j['thawed'] as num?)?.toInt(),
    freeze: j['freeze'] as bool? ?? false,
    state: j['state'] as String? ?? '',
    version: j['version'] as String? ?? '',
  );

  /// Catégorie du registre (« banane », « viande-hachee »).
  final String id;
  final String label;

  /// Estimation sans date imprimée, depuis l'achat, selon l'emplacement.
  final Map<Zone, int> days;

  /// Jours une fois ouvert, coupé ou transvasé.
  final int? opened;

  /// Jours après décongélation, au frigo.
  final int? thawed;
  final bool freeze;

  /// État choisi (« jaune », « tranché ») : il a fixé [days].
  final String state;

  /// Version du registre appliquée.
  final String version;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'days': {for (final e in days.entries) e.key.name: e.value},
    if (opened != null) 'opened': opened,
    if (thawed != null) 'thawed': thawed,
    'freeze': freeze,
    if (state.isNotEmpty) 'state': state,
    if (version.isNotEmpty) 'version': version,
  };
}

/// Un lot : une quantité d'un aliment, à un endroit, avec sa date.
class Lot {
  const new({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.zone,
    required this.added,
    required this.lastSeen,
    this.dateKind = DateKind.none,
    this.expiry,
    this.lotNumber = '',
    this.gtin = '',
    this.opened = false,
    this.events = const [],
    this.photo = '',
    this.spot = '',
    this.care,
    this.allergens = const [],
    this.traces = const [],
    this.priceCents,
    this.boughtQuantity,
    this.madeFrom = const [],
  });

  factory fromJson(Map<String, Object?> j) => Lot(
    id: j['id']! as String,
    name: j['name']! as String,
    quantity: (j['quantity']! as num).toDouble(),
    unit: j['unit'] as String? ?? 'pièces',
    zone: Zone.parse(j['zone'] as String?),
    added: _date(j['added']) ?? DateTime(2000),
    lastSeen: _date(j['lastSeen']) ?? _date(j['added']) ?? DateTime(2000),
    dateKind: DateKind.parse(j['dateKind'] as String?),
    expiry: _date(j['expiry']),
    lotNumber: j['lotNumber'] as String? ?? '',
    gtin: j['gtin'] as String? ?? '',
    opened: j['opened'] as bool? ?? false,
    photo: j['photo'] as String? ?? '',
    spot: j['spot'] as String? ?? '',
    allergens: [
      for (final a in (j['allergens'] as List<Object?>? ?? const []))
        a! as String,
    ],
    traces: [
      for (final a in (j['traces'] as List<Object?>? ?? const [])) a! as String,
    ],
    care: j['care'] is Map
        ? Care.fromJson((j['care']! as Map).cast<String, Object?>())
        : null,
    events: [
      for (final e in (j['events'] as List<Object?>? ?? const []))
        LotEvent.fromJson((e! as Map).cast<String, Object?>()),
    ],
    priceCents: j['priceCents'] as int?,
    boughtQuantity: (j['boughtQuantity'] as num?)?.toDouble(),
    madeFrom: [
      for (final o in (j['madeFrom'] as List<Object?>? ?? const []))
        LotOrigin.fromJson((o! as Map).cast<String, Object?>()),
    ],
  );

  final String id;
  final String name;
  final double quantity;
  final String unit;
  final Zone zone;
  final DateTime added;
  final DateTime lastSeen;
  final DateKind dateKind;
  final DateTime? expiry;
  final String lotNumber;
  final String gtin;
  final bool opened;
  final List<LotEvent> events;

  /// Photo du produit : adresse de la source (Open Food Facts) ou petite
  /// image prise par le foyer (`data:image/jpeg;base64,…`). Vide sinon.
  final String photo;

  /// Emplacement précis choisi par le foyer (« Étagère du haut »), vide sinon.
  final String spot;

  /// Repères de conservation appliqués (null : aucune catégorie reconnue).
  final Care? care;

  /// Allergènes déclarés par la source (étiquette, Open Food Facts) :
  /// identifiants de `contraintes.json` (« lait », « gluten »).
  final List<String> allergens;

  /// « Peut contenir des traces de » déclarés par la source.
  final List<String> traces;

  /// Prix payé pour la quantité achetée (`boughtQuantity`), en centimes.
  final int? priceCents;

  /// Quantité au moment de l'achat, pour valoriser ce qui reste ou se perd.
  final double? boughtQuantity;

  /// Préparation maison ou restes (spec 016) : les lots d'origine, pour
  /// les allergènes et les rappels de produits. Vide pour un achat.
  final List<LotOrigin> madeFrom;

  /// Fait à la maison (restes ou préparation, spec 016) : sa date est celle
  /// des restes, pas une date d'emballage.
  bool get homemade =>
      madeFrom.isNotEmpty ||
      events.any(
        (e) =>
            e.type == LotEventType.achat &&
            (e.note == 'Restes' || e.note == 'Préparation maison'),
      );

  /// Valeur d'une quantité de ce lot, si son prix est connu.
  int? valueOf(double qty) {
    final p = priceCents;
    final b = boughtQuantity;
    if (p == null || b == null || b <= 0) return null;
    return (p * qty / b).round();
  }

  Lot copyWith({
    String? name,
    double? quantity,
    String? unit,
    Zone? zone,
    DateTime? lastSeen,
    DateKind? dateKind,
    DateTime? expiry,
    bool clearExpiry = false,
    String? lotNumber,
    String? gtin,
    bool? opened,
    List<LotEvent>? events,
    String? photo,
    String? spot,
    Care? care,
    bool clearCare = false,
    int? priceCents,
    double? boughtQuantity,
    bool clearPrice = false,
  }) => Lot(
    id: id,
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    zone: zone ?? this.zone,
    added: added,
    lastSeen: lastSeen ?? this.lastSeen,
    dateKind: dateKind ?? this.dateKind,
    expiry: clearExpiry ? null : (expiry ?? this.expiry),
    lotNumber: lotNumber ?? this.lotNumber,
    gtin: gtin ?? this.gtin,
    opened: opened ?? this.opened,
    events: events ?? this.events,
    photo: photo ?? this.photo,
    spot: spot ?? this.spot,
    care: clearCare ? null : (care ?? this.care),
    allergens: allergens,
    traces: traces,
    priceCents: clearPrice ? null : (priceCents ?? this.priceCents),
    boughtQuantity: clearPrice ? null : (boughtQuantity ?? this.boughtQuantity),
    madeFrom: madeFrom,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'zone': zone.name,
    'added': _iso(added),
    'lastSeen': _iso(lastSeen),
    'dateKind': dateKind.name,
    'expiry': _iso(expiry),
    'lotNumber': lotNumber,
    'gtin': gtin,
    'opened': opened,
    'events': [for (final e in events) e.toJson()],
    if (photo.isNotEmpty) 'photo': photo,
    if (spot.isNotEmpty) 'spot': spot,
    if (care != null) 'care': care!.toJson(),
    if (allergens.isNotEmpty) 'allergens': allergens,
    if (traces.isNotEmpty) 'traces': traces,
    if (priceCents != null) 'priceCents': priceCents,
    if (boughtQuantity != null) 'boughtQuantity': boughtQuantity,
    if (madeFrom.isNotEmpty) 'madeFrom': [for (final o in madeFrom) o.toJson()],
  };
}

/// Un lot d'origine d'une préparation maison (spec 016) : ce qu'il faut pour
/// retrouver un rappel de produit même quand le lot n'existe plus.
class LotOrigin {
  const new({
    required this.lotId,
    required this.name,
    required this.quantity,
    required this.unit,
    this.gtin = '',
    this.lotNumber = '',
    this.expiry,
  });

  factory fromJson(Map<String, Object?> j) => LotOrigin(
    lotId: j['lotId'] as String? ?? '',
    name: j['name'] as String? ?? '',
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    unit: j['unit'] as String? ?? 'pièces',
    gtin: j['gtin'] as String? ?? '',
    lotNumber: j['lotNumber'] as String? ?? '',
    expiry: _date(j['expiry']),
  );

  /// L'origine d'une quantité prise à [lot].
  factory of(Lot lot, double used) => LotOrigin(
    lotId: lot.id,
    name: lot.name,
    quantity: used,
    unit: lot.unit,
    gtin: lot.gtin,
    lotNumber: lot.lotNumber,
    expiry: lot.expiry,
  );

  final String lotId;
  final String name;
  final double quantity;
  final String unit;
  final String gtin;
  final String lotNumber;
  final DateTime? expiry;

  Map<String, Object?> toJson() => {
    'lotId': lotId,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    if (gtin.isNotEmpty) 'gtin': gtin,
    if (lotNumber.isNotEmpty) 'lotNumber': lotNumber,
    if (expiry != null) 'expiry': _iso(expiry),
  };
}

/// Ligne candidate venue d'une capture : jamais du stock tant qu'elle
/// n'est pas confirmée.
class LotDraft {
  const new({
    required this.name,
    this.quantity = 1,
    this.unit = 'pièces',
    this.zone = Zone.frigo,
    this.dateKind = DateKind.none,
    this.expiry,
    this.lotNumber = '',
    this.gtin = '',
    this.selected = true,
    this.photo = '',
    this.spot = '',
    this.allergens = const [],
    this.traces = const [],
    this.priceCents,
  });

  final String name;
  final double quantity;
  final String unit;
  final Zone zone;
  final DateKind dateKind;
  final DateTime? expiry;
  final String lotNumber;
  final String gtin;
  final bool selected;
  final String photo;
  final String spot;
  final List<String> allergens;
  final List<String> traces;

  /// Prix payé (ticket, courses cochées), en centimes.
  final int? priceCents;

  LotDraft copyWith({
    String? name,
    double? quantity,
    String? unit,
    Zone? zone,
    DateKind? dateKind,
    DateTime? expiry,
    bool clearExpiry = false,
    String? lotNumber,
    String? gtin,
    bool? selected,
    String? photo,
    String? spot,
    int? priceCents,
    bool clearPrice = false,
  }) => LotDraft(
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    zone: zone ?? this.zone,
    dateKind: dateKind ?? this.dateKind,
    expiry: clearExpiry ? null : (expiry ?? this.expiry),
    lotNumber: lotNumber ?? this.lotNumber,
    gtin: gtin ?? this.gtin,
    selected: selected ?? this.selected,
    photo: photo ?? this.photo,
    spot: spot ?? this.spot,
    allergens: allergens,
    traces: traces,
    priceCents: clearPrice ? null : (priceCents ?? this.priceCents),
  );
}

class Ingredient {
  const new(this.name, this.quantity, this.unit, {this.optional = false});

  factory fromJson(Map<String, Object?> j) => Ingredient(
    j['name']! as String,
    (j['quantity']! as num).toDouble(),
    j['unit']! as String,
    optional: j['optional'] as bool? ?? false,
  );

  final String name;
  final double quantity;
  final String unit;
  final bool optional;

  Map<String, Object?> toJson() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    if (optional) 'optional': true,
  };
}

class RecipeStep {
  const new(this.text, {this.timerMinutes, this.technique});

  factory fromJson(Map<String, Object?> j) => RecipeStep(
    j['text']! as String,
    timerMinutes: j['timer'] as int?,
    technique: j['technique'] as String?,
  );

  final String text;
  final int? timerMinutes;
  final String? technique;

  Map<String, Object?> toJson() => {
    'text': text,
    'timer': ?timerMinutes,
    'technique': ?technique,
  };
}

class Recipe {
  const new({
    required this.id,
    required this.title,
    required this.minutes,
    required this.servings,
    required this.kcalPerServing,
    required this.ingredients,
    required this.steps,
    this.image,
    this.tags = const [],
    this.personal = false,
    this.note = '',
    this.equipment = const [],
  });

  factory fromJson(Map<String, Object?> j) => Recipe(
    id: j['id']! as String,
    title: j['title']! as String,
    minutes: (j['minutes']! as num).toInt(),
    servings: (j['servings']! as num).toInt(),
    kcalPerServing: (j['kcal'] as num?)?.toInt() ?? 0,
    image: j['image'] as String?,
    personal: j['personal'] as bool? ?? false,
    note: j['note'] as String? ?? '',
    equipment: [...?(j['equipment'] as List<Object?>?)?.cast<String>()],
    tags: [...?(j['tags'] as List<Object?>?)?.cast<String>()],
    ingredients: [
      for (final i in j['ingredients']! as List<Object?>)
        Ingredient.fromJson((i! as Map).cast<String, Object?>()),
    ],
    steps: [
      for (final s in j['steps']! as List<Object?>)
        RecipeStep.fromJson((s! as Map).cast<String, Object?>()),
    ],
  );

  final String id;
  final String title;
  final int minutes;
  final int servings;
  final int kcalPerServing;
  final String? image;
  final List<Ingredient> ingredients;
  final List<RecipeStep> steps;

  /// Repères pour varier : « rapide », « végétarien », « monde »…
  final List<String> tags;

  /// Recette du foyer (spec 007) plutôt que de la bibliothèque d'Alimo.
  final bool personal;

  /// Mot du foyer sur la recette (« la version de mamie »).
  final String note;

  /// Appareils demandés (spec 016), identifiants de `kEquipment` ; vide :
  /// déduits des étapes.
  final List<String> equipment;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'minutes': minutes,
    'servings': servings,
    'kcal': kcalPerServing,
    'image': ?image,
    'tags': tags,
    if (personal) 'personal': true,
    if (note.isNotEmpty) 'note': note,
    if (equipment.isNotEmpty) 'equipment': equipment,
    'ingredients': [for (final i in ingredients) i.toJson()],
    'steps': [for (final s in steps) s.toJson()],
  };
}

class Technique {
  const new({
    required this.id,
    required this.title,
    required this.steps,
    this.image,
    this.advice = false,
    this.summary = '',
    this.when = const [],
  });

  factory fromJson(Map<String, Object?> j) => Technique(
    id: j['id']! as String,
    title: j['title']! as String,
    image: j['image'] as String?,
    advice: j['kind'] == 'conseil',
    summary: j['summary'] as String? ?? '',
    when: [...?(j['when'] as List<Object?>?)?.cast<String>()],
    steps: [
      for (final s in j['steps']! as List<Object?>)
        (s! as Map).cast<String, Object?>(),
    ].map((m) => (m['title']! as String, m['detail'] as String?)).toList(),
  );

  final String id;
  final String title;
  final String? image;
  final List<(String, String?)> steps;

  /// Une capsule de conseil (spec 021) plutôt qu'un geste de cuisine.
  final bool advice;

  /// Une phrase qui résume la capsule.
  final String summary;

  /// Moments où la capsule sert : `freezer`, `thawed`, `opened`, `soon`,
  /// `leftovers`, `shopping`, `raw_meat`, `bread`.
  final List<String> when;
}

class PlannedMeal {
  const new({
    required this.id,
    required this.recipeId,
    required this.day,
    required this.servings,
    this.slot = 'soir',
  });

  factory fromJson(Map<String, Object?> j) => PlannedMeal(
    id: j['id']! as String,
    recipeId: j['recipeId']! as String,
    day: _date(j['day']) ?? DateTime(2000),
    servings: j['servings']! as int,
    slot: j['slot'] == 'midi' ? 'midi' : 'soir',
  );

  final String id;
  final String recipeId;
  final DateTime day;
  final int servings;

  /// Créneau : `midi` ou `soir`.
  final String slot;

  Map<String, Object?> toJson() => {
    'id': id,
    'recipeId': recipeId,
    'day': _iso(day),
    'servings': servings,
    'slot': slot,
  };
}

class ShoppingItem {
  const new({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    this.priceCents,
    this.checked = false,
    this.need = '',
    this.forMeals = '',
  });

  factory fromJson(Map<String, Object?> j) => ShoppingItem(
    id: j['id']! as String,
    name: j['name']! as String,
    quantity: (j['quantity']! as num).toDouble(),
    unit: j['unit']! as String,
    priceCents: j['priceCents'] as int?,
    checked: j['checked'] as bool? ?? false,
    need: j['need'] as String? ?? '',
    forMeals: j['forMeals'] as String? ?? '',
  );

  final String id;
  final String name;
  final double quantity;
  final String unit;
  final int? priceCents;
  final bool checked;

  /// Urgence quand l'article vient du planning (spec 008) : `essential`,
  /// `recommended`, `optional` ; vide pour un article ajouté à la main.
  final String need;

  /// Les repas prévus qui en ont besoin, en clair.
  final String forMeals;

  ShoppingItem copyWith({
    String? name,
    double? quantity,
    String? unit,
    int? priceCents,
    bool clearPrice = false,
    bool? checked,
    String? need,
    String? forMeals,
  }) => ShoppingItem(
    id: id,
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    priceCents: clearPrice ? null : (priceCents ?? this.priceCents),
    checked: checked ?? this.checked,
    need: need ?? this.need,
    forMeals: forMeals ?? this.forMeals,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'priceCents': priceCents,
    'checked': checked,
    if (need.isNotEmpty) 'need': need,
    if (forMeals.isNotEmpty) 'forMeals': forMeals,
  };
}

/// Une ligne d'achat réel (spec 009) : ce qui a été payé, pour quelle
/// quantité. Le prix au kilo ou au litre se calcule à partir d'elle.
class PurchaseLine {
  const new({
    required this.name,
    required this.quantity,
    required this.unit,
    this.priceCents,
  });

  factory fromJson(Map<String, Object?> j) => PurchaseLine(
    name: j['name']! as String,
    quantity: (j['quantity'] as num?)?.toDouble() ?? 1,
    unit: j['unit'] as String? ?? 'pièces',
    priceCents: j['priceCents'] as int?,
  );

  final String name;
  final double quantity;
  final String unit;

  /// Prix payé pour la ligne (null : pas indiqué).
  final int? priceCents;

  Map<String, Object?> toJson() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    if (priceCents != null) 'priceCents': priceCents,
  };
}

class Purchase {
  const new({
    required this.id,
    required this.date,
    required this.totalCents,
    required this.items,
    this.lines = const [],
    this.store = '',
  });

  factory fromJson(Map<String, Object?> j) => Purchase(
    id: j['id']! as String,
    date: _date(j['date']) ?? DateTime(2000),
    totalCents: j['totalCents']! as int,
    items: [for (final i in j['items']! as List<Object?>) i! as String],
    lines: [
      for (final l in (j['lines'] as List<Object?>? ?? const []))
        PurchaseLine.fromJson((l! as Map).cast<String, Object?>()),
    ],
    store: j['store'] as String? ?? '',
  );

  final String id;
  final DateTime date;

  /// Total réellement payé (remises comprises).
  final int totalCents;
  final List<String> items;
  final List<PurchaseLine> lines;
  final String store;

  Map<String, Object?> toJson() => {
    'id': id,
    'date': _iso(date),
    'totalCents': totalCents,
    'items': items,
    if (lines.isNotEmpty) 'lines': [for (final l in lines) l.toJson()],
    if (store.isNotEmpty) 'store': store,
  };
}

/// Ce que devient un aliment (spec 019) : mangé, perdu ou donné, avec sa
/// valeur quand le prix est connu. Gardé après le départ du lot.
enum OutcomeKind {
  eaten,
  lost,
  given;

  static OutcomeKind parse(String? v) =>
      values.where((k) => k.name == v).firstOrNull ?? eaten;
}

class LotOutcome {
  const new({
    required this.lotId,
    required this.name,
    required this.kind,
    required this.date,
    required this.quantity,
    required this.unit,
    this.valueCents,
  });

  factory fromJson(Map<String, Object?> j) => LotOutcome(
    lotId: j['lotId'] as String? ?? '',
    name: j['name']! as String,
    kind: OutcomeKind.parse(j['kind'] as String?),
    date: _date(j['date']) ?? DateTime(2000),
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    unit: j['unit'] as String? ?? '',
    valueCents: j['valueCents'] as int?,
  );

  final String lotId;
  final String name;
  final OutcomeKind kind;
  final DateTime date;
  final double quantity;
  final String unit;
  final int? valueCents;

  Map<String, Object?> toJson() => {
    'lotId': lotId,
    'name': name,
    'kind': kind.name,
    'date': _iso(date),
    'quantity': quantity,
    'unit': unit,
    if (valueCents != null) 'valueCents': valueCents,
  };
}

class MealLog {
  const new({
    required this.id,
    required this.recipeId,
    required this.date,
    required this.portionsEaten,
    required this.portionsLeft,
  });

  factory fromJson(Map<String, Object?> j) => MealLog(
    id: j['id']! as String,
    recipeId: j['recipeId']! as String,
    date: _date(j['date']) ?? DateTime(2000),
    portionsEaten: j['portionsEaten']! as int,
    portionsLeft: j['portionsLeft']! as int,
  );

  final String id;
  final String recipeId;
  final DateTime date;
  final int portionsEaten;
  final int portionsLeft;

  Map<String, Object?> toJson() => {
    'id': id,
    'recipeId': recipeId,
    'date': _iso(date),
    'portionsEaten': portionsEaten,
    'portionsLeft': portionsLeft,
  };
}

/// Profil alimentaire d'un membre (spec 017). Les allergies sont des
/// contraintes de sécurité ; régimes et « à éviter » sont des préférences.
/// Données de santé : enregistrées seulement après consentement ([consentAt]).
class FoodProfile {
  const new({
    this.allergies = const {},
    this.otherAllergies = const [],
    this.diets = const {},
    this.avoid = const [],
    this.goal = '',
    this.consentAt,
    this.reviewed = false,
    this.private = false,
  });

  factory fromJson(Map<String, Object?> j) {
    List<String> strings(String k) => [
      for (final v in (j[k] as List<Object?>? ?? const [])) v! as String,
    ];
    return FoodProfile(
      allergies: strings('allergies').toSet(),
      otherAllergies: strings('otherAllergies'),
      diets: strings('diets').toSet(),
      avoid: strings('avoid'),
      goal: j['goal'] as String? ?? '',
      consentAt: j['consentAt'] is String
          ? DateTime.tryParse(j['consentAt']! as String)
          : null,
      reviewed: j['reviewed'] as bool? ?? false,
      private: j['private'] as bool? ?? false,
    );
  }

  /// Allergènes réglementaires (identifiants de `contraintes.json`).
  final Set<String> allergies;

  /// Autres allergies, en clair (« kiwi »).
  final List<String> otherAllergies;
  final Set<String> diets;

  /// Intolérances, aliments refusés, goûts (« coriandre »).
  final List<String> avoid;

  /// Objectif déclaré (« equilibre », « perte »…), vide sinon.
  final String goal;
  final DateTime? consentAt;

  /// La personne a vu et rempli (ou passé) son profil.
  final bool reviewed;

  /// Profil privé (spec 013) : l'objectif et ce qui est évité restent sur ce
  /// téléphone ; allergies et régimes sont partagés pour la sécurité des repas.
  final bool private;

  bool get hasSafety => allergies.isNotEmpty || otherAllergies.isNotEmpty;
  bool get isEmpty =>
      !hasSafety && diets.isEmpty && avoid.isEmpty && goal.isEmpty;

  FoodProfile copyWith({
    Set<String>? allergies,
    List<String>? otherAllergies,
    Set<String>? diets,
    List<String>? avoid,
    String? goal,
    DateTime? consentAt,
    bool? reviewed,
    bool? private,
  }) => FoodProfile(
    allergies: allergies ?? this.allergies,
    otherAllergies: otherAllergies ?? this.otherAllergies,
    diets: diets ?? this.diets,
    avoid: avoid ?? this.avoid,
    goal: goal ?? this.goal,
    consentAt: consentAt ?? this.consentAt,
    reviewed: reviewed ?? this.reviewed,
    private: private ?? this.private,
  );

  Map<String, Object?> toJson() => {
    if (allergies.isNotEmpty) 'allergies': allergies.toList(),
    if (otherAllergies.isNotEmpty) 'otherAllergies': otherAllergies,
    if (diets.isNotEmpty) 'diets': diets.toList(),
    if (avoid.isNotEmpty) 'avoid': avoid,
    if (goal.isNotEmpty) 'goal': goal,
    if (consentAt != null) 'consentAt': consentAt!.toIso8601String(),
    if (reviewed) 'reviewed': true,
    if (private) 'private': true,
  };
}

class Member {
  const new({
    required this.id,
    required this.name,
    this.organizer = false,
    this.profile = const FoodProfile(),
  });

  factory fromJson(Map<String, Object?> j) => Member(
    id: j['id']! as String,
    name: j['name']! as String,
    organizer: j['organizer'] as bool? ?? false,
    profile: j['profile'] is Map
        ? FoodProfile.fromJson((j['profile']! as Map).cast<String, Object?>())
        : const FoodProfile(),
  );

  final String id;
  final String name;
  final bool organizer;
  final FoodProfile profile;

  Member copyWith({String? name, FoodProfile? profile}) => Member(
    id: id,
    name: name ?? this.name,
    organizer: organizer,
    profile: profile ?? this.profile,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'organizer': organizer,
    if (!profile.isEmpty || profile.reviewed) 'profile': profile.toJson(),
  };
}

class AlertSettings {
  const new({
    this.dateReminders = true,
    this.daysBefore = 2,
    this.hour = 18,
    this.minute = 0,
    this.showRecalls = true,
  });

  factory fromJson(Map<String, Object?> j) => AlertSettings(
    dateReminders: j['dateReminders'] as bool? ?? true,
    daysBefore: j['daysBefore'] as int? ?? 2,
    hour: j['hour'] as int? ?? 18,
    minute: j['minute'] as int? ?? 0,
    showRecalls: j['showRecalls'] as bool? ?? true,
  );

  final bool dateReminders;
  final int daysBefore;
  final int hour;
  final int minute;
  final bool showRecalls;

  Map<String, Object?> toJson() => {
    'dateReminders': dateReminders,
    'daysBefore': daysBefore,
    'hour': hour,
    'minute': minute,
    'showRecalls': showRecalls,
  };
}

/// L'état complet du foyer, tel que stocké localement.
class Household {
  const new({
    this.lots = const [],
    this.plan = const [],
    this.shopping = const [],
    this.purchases = const [],
    this.outcomes = const [],
    this.meals = const [],
    this.recipes = const [],
    this.members = const [Member(id: 'moi', name: 'Moi', organizer: true)],
    this.techniquesSeen = const {},
    this.equipment = const {},
    this.weeklyBudgetCents = 4000,
    this.alerts = const AlertSettings(),
    this.started = false,
  });

  factory fromJson(Map<String, Object?> j) {
    List<T> list<T>(String key, T Function(Map<String, Object?>) f) => [
      for (final e in (j[key] as List<Object?>? ?? const []))
        f((e! as Map).cast<String, Object?>()),
    ];
    return Household(
      lots: list('lots', Lot.fromJson),
      plan: list('plan', PlannedMeal.fromJson),
      shopping: list('shopping', ShoppingItem.fromJson),
      purchases: list('purchases', Purchase.fromJson),
      outcomes: list('outcomes', LotOutcome.fromJson),
      meals: list('meals', MealLog.fromJson),
      recipes: list(
        'recipes',
        (m) => Recipe.fromJson({...m, 'personal': true}),
      ),
      members: list('members', Member.fromJson),
      techniquesSeen: {
        for (final t in (j['techniquesSeen'] as List<Object?>? ?? const []))
          t! as String,
      },
      equipment: {
        for (final t in (j['equipment'] as List<Object?>? ?? const []))
          t! as String,
      },
      weeklyBudgetCents: j['weeklyBudgetCents'] as int? ?? 4000,
      alerts: AlertSettings.fromJson(
        (j['alerts'] as Map?)?.cast<String, Object?>() ?? const {},
      ),
      started: j['started'] as bool? ?? false,
    );
  }

  final List<Lot> lots;
  final List<PlannedMeal> plan;
  final List<ShoppingItem> shopping;
  final List<Purchase> purchases;

  /// Ce que sont devenus les aliments (spec 019), les plus récents en dernier.
  final List<LotOutcome> outcomes;
  final List<MealLog> meals;

  /// Recettes du foyer (spec 007), partagées avec lui.
  final List<Recipe> recipes;
  final List<Member> members;
  final Set<String> techniquesSeen;

  /// Appareils de cuisine du foyer (spec 016) ; vide : pas encore déclaré.
  final Set<String> equipment;
  final int weeklyBudgetCents;
  final AlertSettings alerts;
  final bool started;

  Household copyWith({
    List<Lot>? lots,
    List<PlannedMeal>? plan,
    List<ShoppingItem>? shopping,
    List<Purchase>? purchases,
    List<LotOutcome>? outcomes,
    List<MealLog>? meals,
    List<Recipe>? recipes,
    List<Member>? members,
    Set<String>? techniquesSeen,
    Set<String>? equipment,
    int? weeklyBudgetCents,
    AlertSettings? alerts,
    bool? started,
  }) => Household(
    lots: lots ?? this.lots,
    plan: plan ?? this.plan,
    shopping: shopping ?? this.shopping,
    purchases: purchases ?? this.purchases,
    outcomes: outcomes ?? this.outcomes,
    meals: meals ?? this.meals,
    recipes: recipes ?? this.recipes,
    members: members ?? this.members,
    techniquesSeen: techniquesSeen ?? this.techniquesSeen,
    equipment: equipment ?? this.equipment,
    weeklyBudgetCents: weeklyBudgetCents ?? this.weeklyBudgetCents,
    alerts: alerts ?? this.alerts,
    started: started ?? this.started,
  );

  Map<String, Object?> toJson() => {
    'lots': [for (final l in lots) l.toJson()],
    'plan': [for (final p in plan) p.toJson()],
    'shopping': [for (final s in shopping) s.toJson()],
    'purchases': [for (final p in purchases) p.toJson()],
    'outcomes': [for (final o in outcomes) o.toJson()],
    'meals': [for (final m in meals) m.toJson()],
    'recipes': [for (final r in recipes) r.toJson()],
    'members': [for (final m in members) m.toJson()],
    'techniquesSeen': techniquesSeen.toList(),
    if (equipment.isNotEmpty) 'equipment': equipment.toList(),
    'weeklyBudgetCents': weeklyBudgetCents,
    'alerts': alerts.toJson(),
    'started': started,
  };
}
