import 'dart:convert';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';

/// Une source du registre de conservation.
class CareSource {
  const new(this.title, this.url);
  final String title;
  final String url;
}

/// État possible d'un produit sans date (« Encore verte », « Tranché »).
class CareState {
  const new(this.id, this.label, this.days);
  final String id;
  final String label;
  final Map<Zone, int> days;
}

/// Conseils « Bien le conserver », au tutoiement.
class CareTips {
  const new({
    this.where,
    this.how,
    this.opened,
    this.freeze,
    this.thaw,
    this.why,
  });
  final String? where;
  final String? how;
  final String? opened;
  final String? freeze;
  final String? thaw;
  final String? why;
}

/// Une catégorie du registre de conservation (spec 006).
class CareCategory {
  const new({
    required this.id,
    required this.label,
    required this.words,
    required this.zone,
    required this.days,
    required this.tips,
    this.opened,
    this.thawed,
    this.freeze = false,
    this.states = const [],
    this.sources = const [],
  });

  final String id;
  final String label;
  final List<String> words;

  /// Emplacement conseillé pour un produit fermé.
  final Zone zone;

  /// Estimation sans date imprimée ; null = pas d'estimation dans ce lieu.
  final Map<Zone, int?> days;
  final int? opened;
  final int? thawed;
  final bool freeze;
  final List<CareState> states;
  final CareTips tips;
  final List<String> sources;

  /// Plus petit délai connu : sert à départager deux catégories, par prudence.
  int get _fragility => [
    ...days.values.whereType<int>(),
    ?opened,
  ].fold(9999, (a, b) => b < a ? b : a);
}

Map<Zone, int?> _days(Object? raw) => {
  for (final MapEntry(:key, :value) in ((raw as Map?) ?? const {}).entries)
    Zone.parse(key as String): (value as num?)?.toInt(),
};

/// Le registre de conservation (`assets/content/conservation.json`) : trouve
/// la catégorie d'un aliment et en tire les repères appliqués au lot.
class CareGuide {
  new({
    required this.version,
    required this.notice,
    required this.categories,
    required this.sources,
  });

  factory parse(String json) {
    final j = (jsonDecode(json) as Map).cast<String, Object?>();
    return CareGuide(
      version: j['version']! as String,
      notice: j['notice'] as String? ?? '',
      sources: {
        for (final MapEntry(:key, :value) in (j['sources']! as Map).entries)
          key as String: CareSource(
            (value as Map)['title']! as String,
            value['url']! as String,
          ),
      },
      categories: [
        for (final raw in j['categories']! as List<Object?>)
          if (raw case final Map<String, Object?> c)
            CareCategory(
              id: c['id']! as String,
              label: c['label']! as String,
              words: [
                for (final w in c['words']! as List<Object?>) w! as String,
              ],
              zone: Zone.parse(c['zone'] as String?),
              days: _days(c['days']),
              opened: (c['opened'] as num?)?.toInt(),
              thawed: (c['thawed'] as num?)?.toInt(),
              freeze: c['freeze'] as bool? ?? false,
              states: [
                for (final s in (c['states'] as List<Object?>?) ?? const [])
                  if (s case final Map<String, Object?> st)
                    CareState(st['id']! as String, st['label']! as String, {
                      for (final e in _days(st['days']).entries)
                        if (e.value != null) e.key: e.value!,
                    }),
              ],
              tips: switch (c['tips']) {
                final Map<String, Object?> t => CareTips(
                  where: t['where'] as String?,
                  how: t['how'] as String?,
                  opened: t['opened'] as String?,
                  freeze: t['freeze'] as String?,
                  thaw: t['thaw'] as String?,
                  why: t['why'] as String?,
                ),
                _ => const CareTips(),
              },
              sources: [
                for (final s in (c['sources'] as List<Object?>?) ?? const [])
                  s! as String,
              ],
            ),
      ],
    );
  }

  final String version;
  final String notice;
  final List<CareCategory> categories;
  final Map<String, CareSource> sources;

  CareCategory? byId(String id) =>
      categories.where((c) => c.id == id).firstOrNull;

  /// La catégorie d'un nom d'aliment. Un mot-clé est une suite de mots entiers
  /// du nom (accents et pluriels ignorés) ; le plus long gagne, un accord exact
  /// des accents départage (« pâté » ≠ « pâtes ») ; à égalité, la catégorie la
  /// plus périssable l'emporte, par prudence. Null si rien ne correspond.
  CareCategory? match(String name) {
    final folded = normalize(name).split(' ');
    final raw = _words(name);
    CareCategory? best;
    var bestScore = 0.0;
    for (final c in categories) {
      for (final w in c.words) {
        final k = normalize(w).split(' ');
        if (k.isEmpty || !_contains(folded, k)) continue;
        final exact = _contains(raw, _words(w));
        final score = k.join(' ').length + (exact ? 0.5 : 0.0);
        if (score > bestScore ||
            (score == bestScore &&
                best != null &&
                c._fragility < best._fragility)) {
          best = c;
          bestScore = score;
        }
      }
    }
    return best;
  }

  /// Repères appliqués à un lot de cette catégorie, pour un état donné.
  Care care(CareCategory c, {String state = ''}) {
    final st = c.states.where((s) => s.id == state).firstOrNull;
    return Care(
      id: c.id,
      label: c.label,
      days: {
        for (final e in c.days.entries)
          if (st?.days[e.key] ?? e.value case final int d) e.key: d,
        ...?st?.days,
      },
      opened: c.opened,
      thawed: c.thawed,
      freeze: c.freeze,
      state: st?.id ?? '',
      version: version,
    );
  }

  /// Repères pour un nom d'aliment, ou null.
  Care? careFor(String name, {String state = ''}) => switch (match(name)) {
    final c? => care(c, state: state),
    null => null,
  };
}

List<String> _words(String s) => s
    .toLowerCase()
    .replaceAll('œ', 'oe')
    .split(RegExp(r"[\s'’-]+"))
    .where((w) => w.isNotEmpty)
    .toList();

bool _contains(List<String> hay, List<String> needle) {
  if (needle.length > hay.length) return false;
  for (var i = 0; i + needle.length <= hay.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length && ok; j++) {
      ok = hay[i + j] == needle[j];
    }
    if (ok) return true;
  }
  return false;
}
