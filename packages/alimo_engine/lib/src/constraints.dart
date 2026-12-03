import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/engine.dart';

// Allergies, régimes et « à éviter » (spec 017). Mêmes règles que
// api/src/engine/constraints.ts, vérifiées par engine-spec/cases. Les mots-clés
// vivent dans apps/alimo/assets/content/contraintes.json.

/// Gravité d'un constat, de la moins à la plus grave.
enum Verdict {
  /// Rien trouvé dans les ingrédients connus (jamais une garantie).
  ok,

  /// Ingrédients inconnus : impossible de vérifier une allergie.
  unknown,

  /// À vérifier sur l'emballage (certification, gélatine…).
  verify,

  /// Contraire à un régime ou à un « à éviter » : préférence.
  conflict,

  /// « Peut contenir des traces » d'un allergène.
  traces,

  /// Contient un allergène : règle de sécurité.
  blocked,
}

/// Un constat pour un membre.
class Hit {
  const new(this.member, this.verdict, this.id, this.label, {this.found = ''});

  final String member;
  final Verdict verdict;

  /// Allergène, régime ou mot « à éviter » concerné.
  final String id;
  final String label;

  /// Ingrédient ou mention qui a déclenché le constat.
  final String found;
}

/// Résultat d'une vérification : le constat le plus grave et le détail.
class ConstraintCheck {
  const new(this.hits, {required this.checked});

  final List<Hit> hits;

  /// Au moins un membre a déclaré quelque chose : la vérification a eu lieu.
  final bool checked;

  Verdict get verdict => hits.fold(
    Verdict.ok,
    (v, h) => h.verdict.index > v.index ? h.verdict : v,
  );
}

class AllergenRule {
  const new(this.id, this.label, this.off, this.words, this.except);
  final String id;
  final String label;
  final List<String> off;
  final List<String> words;
  final List<String> except;
}

class DietRule {
  const new({
    required this.id,
    required this.label,
    this.allergens = const [],
    this.diets = const [],
    this.words = const [],
    this.caution = const [],
    this.except = const [],
    this.cautionNote = '',
  });
  final String id;
  final String label;
  final List<String> allergens;
  final List<String> diets;
  final List<String> words;
  final List<String> caution;
  final List<String> except;
  final String cautionNote;
}

/// Les règles de `contraintes.json`.
class ConstraintRules {
  const new({
    required this.version,
    required this.notice,
    required this.allergens,
    required this.diets,
    required this.goals,
  });

  factory fromJson(Map<String, Object?> j) {
    List<String> l(Object? v) => [
      for (final e in (v as List<Object?>? ?? const [])) e! as String,
    ];
    return ConstraintRules(
      version: j['version'] as String? ?? '',
      notice: j['notice'] as String? ?? '',
      allergens: [
        for (final a in j['allergens']! as List<Object?>)
          if (a case final Map<String, Object?> m)
            AllergenRule(
              m['id']! as String,
              m['label']! as String,
              l(m['off']),
              l(m['words']),
              l(m['except']),
            ),
      ],
      diets: [
        for (final d in j['diets']! as List<Object?>)
          if (d case final Map<String, Object?> m)
            DietRule(
              id: m['id']! as String,
              label: m['label']! as String,
              allergens: l(m['allergens']),
              diets: l(m['diets']),
              words: l(m['words']),
              caution: l(m['caution']),
              except: l(m['except']),
              cautionNote: m['cautionNote'] as String? ?? '',
            ),
      ],
      goals: {
        for (final g in (j['goals'] as List<Object?>? ?? const []))
          if (g case final Map<String, Object?> m)
            m['id']! as String: m['label']! as String,
      },
    );
  }

  final String version;
  final String notice;
  final List<AllergenRule> allergens;
  final List<DietRule> diets;
  final Map<String, String> goals;

  AllergenRule? allergen(String id) =>
      allergens.where((a) => a.id == id).firstOrNull;
  DietRule? diet(String id) => diets.where((d) => d.id == id).firstOrNull;

  /// « en:milk » → « lait » ; null si l'étiquette n'est pas réglementaire.
  String? fromOff(String tag) =>
      allergens.where((a) => a.off.contains(tag)).firstOrNull?.id;
}

// Sans accents, « pâté » et « pâtes » se confondent : on garde le pâté à part.
final _pate = RegExp(r'pâtés?(?![\p{L}])', unicode: true);

List<String> _tokens(String s) =>
    normalize(s.toLowerCase().replaceAll(_pate, ' patemeat '))
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();

/// Efface des jetons les expressions exclues (« lait de coco »).
List<String> _without(List<String> tokens, List<String> except) {
  final out = [...tokens];
  for (final e in except) {
    final k = _tokens(e);
    if (k.isEmpty) continue;
    for (var i = 0; i + k.length <= out.length; i++) {
      var ok = true;
      for (var j = 0; j < k.length && ok; j++) {
        ok = out[i + j] == k[j];
      }
      if (ok) {
        for (var j = 0; j < k.length; j++) {
          out[i + j] = '';
        }
      }
    }
  }
  return out;
}

bool _has(List<String> tokens, String word) {
  final k = _tokens(word);
  if (k.isEmpty) return false;
  for (var i = 0; i + k.length <= tokens.length; i++) {
    var ok = true;
    for (var j = 0; j < k.length && ok; j++) {
      ok = tokens[i + j] == k[j];
    }
    if (ok) return true;
  }
  return false;
}

/// Premier nom qui contient un des mots (hors exceptions), ou null.
String? _match(List<String> names, List<String> words, List<String> except) {
  for (final n in names) {
    final t = _without(_tokens(n), except);
    if (words.any((w) => _has(t, w))) return n;
  }
  return null;
}

/// Vérifie un aliment, un produit ou une recette pour chaque membre.
///
/// [names] : noms et ingrédients connus. [declared] et [traces] : allergènes
/// déclarés par la source (identifiants). [known] : la liste des ingrédients
/// est connue ; sinon une allergie ne peut pas être écartée.
ConstraintCheck checkFood(
  ConstraintRules rules, {
  required List<String> names,
  required List<Member> members,
  Set<String> declared = const {},
  Set<String> traces = const {},
  bool known = true,
}) {
  final hits = <Hit>[];
  var checked = false;
  for (final m in members) {
    final p = m.profile;
    if (p.isEmpty) continue;
    checked = true;
    var safetyHit = false;

    for (final id in p.allergies) {
      final a = rules.allergen(id);
      if (a == null) continue;
      final found = declared.contains(id)
          ? 'déclaré par la source'
          : _match(names, a.words, a.except);
      if (found != null) {
        hits.add(Hit(m.name, Verdict.blocked, id, a.label, found: found));
        safetyHit = true;
      } else if (traces.contains(id)) {
        hits.add(
          Hit(m.name, Verdict.traces, id, a.label, found: 'traces possibles'),
        );
        safetyHit = true;
      }
    }
    for (final w in p.otherAllergies) {
      final found = _match(names, [w], const []);
      if (found != null) {
        hits.add(Hit(m.name, Verdict.blocked, w, w, found: found));
        safetyHit = true;
      }
    }
    if (p.hasSafety && !known && !safetyHit) {
      hits.add(Hit(m.name, Verdict.unknown, '', 'Ingrédients inconnus'));
    }

    final seen = <String>{};
    void diet(String id, String label) {
      final d = rules.diet(id);
      if (d == null || !seen.add(id)) return;
      for (final aid in d.allergens) {
        final a = rules.allergen(aid);
        if (a == null) continue;
        final found = declared.contains(aid)
            ? 'déclaré par la source'
            : _match(names, a.words, [...a.except, ...d.except]);
        if (found != null) {
          hits.add(Hit(m.name, Verdict.conflict, id, label, found: found));
          return;
        }
      }
      final found = _match(names, d.words, d.except);
      if (found != null) {
        hits.add(Hit(m.name, Verdict.conflict, id, label, found: found));
        return;
      }
      for (final sub in d.diets) {
        diet(sub, label);
      }
      final verify = _match(names, d.caution, d.except);
      if (verify != null &&
          !hits.any((h) => h.member == m.name && h.id == id)) {
        hits.add(Hit(m.name, Verdict.verify, id, label, found: verify));
      }
    }

    for (final id in p.diets) {
      diet(id, rules.diet(id)?.label ?? id);
    }
    for (final w in p.avoid) {
      final found = _match(names, [w], const []);
      if (found != null) {
        hits.add(Hit(m.name, Verdict.conflict, w, w, found: found));
      }
    }
  }
  return ConstraintCheck(hits, checked: checked);
}

/// Vérifie un lot : son nom et les allergènes déclarés par sa source.
ConstraintCheck checkLot(
  ConstraintRules rules,
  Lot lot,
  List<Member> members,
) => checkFood(
  rules,
  names: [lot.name],
  members: members,
  declared: lot.allergens.toSet(),
  traces: lot.traces.toSet(),
);

/// Vérifie une recette : ses ingrédients, et les allergènes déclarés des
/// lots du stock qui serviraient à la faire.
ConstraintCheck checkRecipe(
  ConstraintRules rules,
  Recipe recipe,
  List<Member> members, {
  List<Lot> lots = const [],
}) {
  final used = [
    for (final i in recipe.ingredients)
      ...lots.where((l) => sameFood(l.name, i.name)),
  ];
  return checkFood(
    rules,
    names: [for (final i in recipe.ingredients) i.name],
    members: members,
    declared: {for (final l in used) ...l.allergens},
    traces: {for (final l in used) ...l.traces},
  );
}
