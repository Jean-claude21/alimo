// Spec 010 · consommation dictée : « j'ai mangé deux yaourts, fini le lait et
// jeté la salade » → gestes à relire avant d'appliquer.

/// Ce qui est arrivé à un aliment.
enum UseKind {
  /// Une partie utilisée (quantité donnée) ou tout si rien n'est dit.
  used,

  /// Fini : le lot sort de la cuisine.
  finished,
  thrown,
  given,
}

class UseLine {
  const new(this.name, this.kind, {this.quantity});
  final String name;
  final UseKind kind;

  /// Quantité dite ; null = tout le lot (fini, jeté, donné) ou à préciser.
  final double? quantity;
}

const _numbers = {
  'un': 1.0,
  'une': 1.0,
  'deux': 2.0,
  'trois': 3.0,
  'quatre': 4.0,
  'cinq': 5.0,
  'six': 6.0,
  'sept': 7.0,
  'huit': 8.0,
  'neuf': 9.0,
  'dix': 10.0,
  'la moitie': 0.5,
  'la moitié': 0.5,
  'un demi': 0.5,
  'une demi': 0.5,
  'un quart': 0.25,
};

const _verbs = <(String, UseKind)>[
  ('mangé', UseKind.used),
  ('mange', UseKind.used),
  ('utilisé', UseKind.used),
  ('pris', UseKind.used),
  ('bu', UseKind.used),
  ('consommé', UseKind.used),
  ('cuisiné', UseKind.used),
  ('fini', UseKind.finished),
  ('terminé', UseKind.finished),
  ('jeté', UseKind.thrown),
  ('jete', UseKind.thrown),
  ('donné', UseKind.given),
  ('donne', UseKind.given),
];

final _articles = RegExp(
  "^(le |la |les |l'|l’|du |de la |des |de l'|de l’|d'|d’|mes |mon |ma )",
);

/// Lit une phrase dictée en gestes. Le verbe vaut pour la suite de la phrase
/// jusqu'au verbe suivant (« j'ai mangé deux yaourts et une pomme »).
List<UseLine> parseUse(String speech) {
  final parts = speech
      .toLowerCase()
      .replaceAll(RegExp(r"\b(j'ai|j’ai|on a|nous avons|il a|elle a)\b"), ',')
      .replaceAll(RegExp(r'\s+(et|puis)\s+'), ',')
      .split(RegExp(r'[,.;\n]+'));
  final out = <UseLine>[];
  UseKind? kind;
  for (var p in parts) {
    p = p.trim();
    if (p.isEmpty) continue;
    for (final (v, k) in _verbs) {
      if (p == v || p.startsWith('$v ')) {
        kind = k;
        p = p.substring(v.length).trim();
        break;
      }
    }
    if (kind == null || p.isEmpty) continue;
    p = p.replaceFirst(RegExp('^(tout |toute |tous |toutes )'), '');
    double? q;
    final digits = RegExp(r'^(\d+(?:[.,]\d+)?)\s+').firstMatch(p);
    if (digits != null) {
      q = double.parse(digits[1]!.replaceAll(',', '.'));
      p = p.substring(digits.end);
    } else {
      final words = _numbers.keys.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final w in words) {
        if (p.startsWith('$w ')) {
          q = _numbers[w];
          p = p.substring(w.length).trim();
          break;
        }
      }
    }
    p = p
        .replaceFirst(RegExp("^(de |d’|d'|du )"), '')
        .replaceFirst(_articles, '')
        .trim();
    if (p.isEmpty) continue;
    // « fini », « jeté », « donné » valent pour tout le lot, sauf quantité dite.
    out.add(UseLine(p, kind, quantity: q));
  }
  return out;
}
