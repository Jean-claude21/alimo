import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/src/care.dart';
import 'package:alimo_engine/alimo_engine.dart';

// Spec 012 · Le compagnon. Il comprend quelques questions du quotidien et
// répond avec ce qu'Alimo sait déjà (stock, dates, registre de conservation,
// prix payés, recettes) : il ne redemande pas ce qui est connu et n'invente
// rien. Les règles de sécurité viennent du moteur, jamais d'une supposition.

enum Intent { canEat, store, soon, stock, add, price, cook }

/// Une réponse : un texte court, des précisions (affichées en mode
/// « détaillé »), et ce qu'on peut ouvrir ou faire ensuite.
class CompanionAnswer {
  const new(
    this.intent,
    this.text, {
    this.details = const [],
    this.lots = const [],
    this.recipes = const [],
    this.toAdd,
    this.warn = false,
  });

  final Intent intent;
  final String text;
  final List<String> details;
  final List<Lot> lots;
  final List<RecipeFit> recipes;

  /// Article à ajouter aux courses, après confirmation.
  final String? toAdd;

  /// Réponse de prudence (date de sécurité dépassée).
  final bool warn;
}

bool _has(String q, List<String> keys) => keys.any(q.contains);

/// L'intention d'une question, d'après ses mots.
Intent intentOf(String question) {
  final q = ' ${normalize(question)} ';
  if (_has(q, [
    ' ajoute',
    ' ajouter ',
    ' rajoute',
    ' note ',
    ' penser a acheter',
  ])) {
    return Intent.add;
  }
  if (_has(q, [
    ' encore bon',
    ' encore manger',
    ' encore utiliser',
    ' encore le manger',
    ' encore la manger',
    ' perime',
    ' peut on manger',
    ' puis je manger',
    ' toujours bon',
    ' consommable',
    ' dlc',
    ' ddm',
  ])) {
    return Intent.canEat;
  }
  if (_has(q, [
    ' ou ranger',
    ' ou mettre',
    ' ou garder',
    ' comment conserver',
    ' comment garder',
    ' conserver ',
    ' ranger ',
    ' congeler',
  ])) {
    return Intent.store;
  }
  if (_has(q, [
    ' bientot',
    ' doit partir',
    ' a finir',
    ' urgent',
    ' en premier',
    ' va perimer',
  ])) {
    return Intent.soon;
  }
  if (_has(q, [' prix', ' coute', ' combien pour', ' cher'])) {
    return Intent.price;
  }
  if (_has(q, [
    ' il me reste',
    ' reste t il',
    ' combien de',
    ' est ce que j ai',
    ' ai je ',
    ' j ai encore',
  ])) {
    return Intent.stock;
  }
  return Intent.cook;
}

/// Les lots dont le nom apparaît dans la question.
List<Lot> lotsIn(String question, List<Lot> lots) {
  final words = normalize(question)
      .split(' ')
      .where((w) => w.length > 2)
      .toSet();
  bool named(Lot l) {
    final parts = normalize(l.name).split(' ').where((w) => w.length > 2);
    return parts.any(
      (p) =>
          words.contains(p) ||
          words.contains('${p}s') ||
          words.contains(p.replaceAll(RegExp(r's$'), '')),
    );
  }

  return [
    for (final l in lots)
      if (l.quantity > 0 && named(l)) l,
  ];
}

/// Ce qui suit « ajoute » : le nom de l'article.
String? _itemToAdd(String question) {
  final m = RegExp(
    r'(?:ajoute|ajouter|rajoute|note)\s+(?:du |de la |des |de l.|un |une |le |la |les )?(.+?)(?:\s+(?:a|à|aux|dans|sur)\s+(?:la |ma )?(?:liste|courses).*)?[ ?.!]*$',
    caseSensitive: false,
  ).firstMatch(question.trim());
  final name = m?.group(1)?.trim();
  if (name == null || name.isEmpty) return null;
  return name[0].toUpperCase() + name.substring(1);
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

String _inDays(DateTime date, DateTime now) {
  final n = dayOf(date).difference(dayOf(now)).inDays;
  return switch (n) {
    0 => 'aujourd’hui',
    1 => 'demain',
    -1 => 'hier',
    > 1 => 'dans $n jours',
    _ => 'il y a ${-n} jours',
  };
}

String _zone(Zone z) => switch (z) {
  Zone.frigo => 'au frigo',
  Zone.placard => 'à température ambiante',
  Zone.congelateur => 'au congélateur',
};

const _dlcDdm =
    'DLC (« à consommer jusqu’au ») : ne pas dépasser. DDM (« de préférence avant ») : encore '
    'consommable après si l’emballage est intact et l’aspect normal.';

/// « Puis-je encore le manger ? » d'après l'échéance qui fait foi.
CompanionAnswer _canEat(Lot l, DateTime now) {
  final d = deadline(l);
  if (d == null) {
    return CompanionAnswer(
      Intent.canEat,
      'Je n’ai pas de date pour ${l.name}. Regarde l’emballage.',
      details: const [_dlcDdm],
      lots: [l],
    );
  }
  final passed = dayOf(d.date).isBefore(dayOf(now));
  final why = switch (d.kind) {
    DeadlineKind.printed =>
      l.dateKind == DateKind.ddm ? 'sa DDM' : 'sa date limite (DLC)',
    DeadlineKind.opened => 'le délai après ouverture',
    DeadlineKind.thawed => 'le délai après décongélation',
    DeadlineKind.frozen => 'le repère de qualité au congélateur',
    DeadlineKind.estimate => 'l’estimation d’Alimo (sans date imprimée)',
  };
  if (!passed) {
    return CompanionAnswer(
      Intent.canEat,
      'Oui : ${l.name} est bon jusqu’au ${_date(d.date)} (${_inDays(d.date, now)}).',
      details: [
        'D’après $why.',
        if (!d.safety)
          'C’est un repère de qualité, pas une limite de sécurité.',
      ],
      lots: [l],
    );
  }
  if (d.safety) {
    return CompanionAnswer(
      Intent.canEat,
      'Non : ${l.name} a dépassé $why (${_date(d.date)}). Ne le mange pas.',
      details: const [
        'Une limite de sécurité dépassée ne se rattrape pas en cuisant ou en sentant le produit.',
      ],
      lots: [l],
      warn: true,
    );
  }
  return CompanionAnswer(
    Intent.canEat,
    d.kind == DeadlineKind.estimate
        ? '${l.name} a passé l’estimation d’Alimo (${_date(d.date)}) : regarde et sens-le ; dans le doute, ne le mange pas.'
        : '${l.name} a passé $why (${_date(d.date)}) : en général encore consommable si l’emballage est intact et l’aspect normal.',
    details: [
      'C’est un repère de qualité, pas une limite de sécurité.',
      _dlcDdm,
    ],
    lots: [l],
  );
}

/// Répond à une question avec ce que sait Alimo.
CompanionAnswer answer(
  String question, {
  required List<Lot> lots,
  required List<RecipeFit> suggested,
  required DateTime now,
  CareGuide? guide,
  PriceBook? prices,
}) {
  final intent = intentOf(question);
  final named = lotsIn(question, lots);
  switch (intent) {
    case Intent.add:
      final item = _itemToAdd(question);
      return item == null
          ? const CompanionAnswer(
              Intent.add,
              'Que faut-il ajouter ? Par exemple « ajoute du lait ».',
            )
          : CompanionAnswer(
              Intent.add,
              'J’ajoute « $item » à ta liste de courses ?',
              toAdd: item,
            );
    case Intent.canEat:
      if (named.isNotEmpty) {
        // Le lot le plus urgent d'abord.
        named.sort(
          (a, b) => (effectiveExpiry(a) ?? DateTime(9999)).compareTo(
            effectiveExpiry(b) ?? DateTime(9999),
          ),
        );
        return _canEat(named.first, now);
      }
      return const CompanionAnswer(
        Intent.canEat,
        'Je ne trouve pas cet aliment dans ta cuisine. Regarde la date sur l’emballage.',
        details: [_dlcDdm],
      );
    case Intent.store:
      final c = named.isNotEmpty
          ? guide?.match(named.first.name)
          : guide?.match(question);
      if (c == null) {
        return const CompanionAnswer(
          Intent.store,
          'Je n’ai pas de repère pour cet aliment. Suis l’emballage : « à conserver au frais » veut dire au frigo.',
        );
      }
      final tips = c.tips;
      return CompanionAnswer(
        Intent.store,
        tips.where ?? '${c.label} : ${_zone(c.zone)}.',
        details: [?tips.how, ?tips.opened, ?tips.freeze, ?tips.why],
        lots: named,
      );
    case Intent.soon:
      final list = useSoon(lots, now);
      if (list.isEmpty) {
        return const CompanionAnswer(
          Intent.soon,
          'Rien ne presse : aucune date dans les deux jours.',
        );
      }
      return CompanionAnswer(
        Intent.soon,
        'À finir en premier : ${list.take(4).map((l) => l.name).join(', ')}.',
        lots: list,
        recipes: [
          for (final f in suggested)
            if (f.usesSoon > 0) f,
        ].take(2).toList(),
      );
    case Intent.stock:
      if (named.isEmpty) {
        return CompanionAnswer(
          Intent.stock,
          'Je ne vois pas cet aliment dans ta cuisine. Tu veux l’ajouter aux courses ?',
          toAdd: _guessName(question),
        );
      }
      return CompanionAnswer(
        Intent.stock,
        named
            .map(
              (l) =>
                  '${l.name} : ${_qty(l.quantity)} ${l.unit} ${_zone(l.zone)}',
            )
            .join(' · '),
        lots: named,
      );
    case Intent.price:
      final name = named.isNotEmpty ? named.first.name : _guessName(question);
      final p = name == null ? null : prices?.lastFor(name);
      if (p == null) {
        return const CompanionAnswer(
          Intent.price,
          'Je n’ai pas encore de prix payé pour cet aliment. Indique-le en validant tes courses.',
        );
      }
      final u = p.perUnit;
      return CompanionAnswer(
        Intent.price,
        'Dernier prix payé pour ${p.name} : ${_euros(p.cents)} pour ${_qty(p.quantity)} ${p.unit}${u == null ? '' : ' (${_euros(u.cents)} / ${u.per})'}.',
        details: [
          'Le ${_date(p.date)}${p.store.isEmpty ? '' : ' chez ${p.store}'}.',
        ],
      );
    case Intent.cook:
      final withNamed = named.isEmpty
          ? suggested
          : [
              for (final f in suggested)
                if (named.any(
                  (l) =>
                      f.recipe.ingredients.any((i) => sameFood(l.name, i.name)),
                ))
                  f,
            ];
      final picks = (withNamed.isEmpty ? suggested : withNamed)
          .take(3)
          .toList();
      if (picks.isEmpty) {
        return const CompanionAnswer(
          Intent.cook,
          'Ta cuisine est vide pour l’instant : ajoute tes courses et je te propose des repas.',
        );
      }
      return CompanionAnswer(
        Intent.cook,
        named.isNotEmpty && withNamed.isNotEmpty
            ? 'Avec ${named.first.name}, voici ${picks.length} idée${picks.length > 1 ? 's' : ''}.'
            : 'Voici ${picks.length} idée${picks.length > 1 ? 's' : ''} avec ce que tu as.',
        recipes: picks,
      );
  }
}

String? _guessName(String question) {
  final stop = {
    'est',
    'que',
    'qui',
    'quoi',
    'combien',
    'reste',
    'il',
    'me',
    'encore',
    'prix',
    'du',
    'de',
    'des',
    'la',
    'le',
    'les',
    'mon',
    'ma',
    'mes',
    'j',
    'ai',
    'je',
    'coute',
    'cher',
    'un',
    'une',
    'pour',
    'dernier',
    'a',
    't',
    'ce',
    'y',
  };
  final words = normalize(question)
      .split(' ')
      .where((w) => w.length > 1 && !stop.contains(w))
      .toList();
  if (words.isEmpty) return null;
  final w = words.last;
  return w[0].toUpperCase() + w.substring(1);
}

String _qty(double q) => q == q.roundToDouble()
    ? q.toStringAsFixed(0)
    : q.toStringAsFixed(1).replaceAll('.', ',');
String _euros(int c) =>
    '${(c / 100).toStringAsFixed(2).replaceAll('.', ',')} €';
