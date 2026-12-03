import 'dart:convert';

/// Un aliment de la table Ciqual (Anses), valeurs pour 100 g.
class FoodRef {
  const new({
    required this.code,
    required this.name,
    required this.group,
    required this.per100g,
  });
  final int code;
  final String name;
  final String group;

  /// Mêmes clés que les fiches Open Food Facts (energy-kcal, sugars…).
  final Map<String, double> per100g;
}

/// Table Ciqual compacte (`assets/content/ciqual.json`, produite par
/// `tools/ciqual.mjs`) : repères nutritionnels des aliments sans code-barres.
class FoodTable {
  new(this.source, this.foods);

  factory parse(String json) {
    final j = (jsonDecode(json) as Map).cast<String, Object?>();
    final keys = (j['keys']! as List).cast<String>();
    return FoodTable(j['source']! as String, [
      for (final f in j['foods']! as List)
        if (f case {
          'c': final int c,
          'n': final String n,
          'g': final String g,
          'v': final List<Object?> v,
        })
          FoodRef(
            code: c,
            name: n,
            group: g,
            per100g: {
              for (var i = 0; i < keys.length && i < v.length; i++)
                if (v[i] case final num x) keys[i]: x.toDouble(),
            },
          ),
    ]);
  }

  final String source;
  final List<FoodRef> foods;
  final _cache = <String, FoodRef?>{};

  /// Meilleure correspondance pour le nom d'un lot (« Tomates » → « Tomate,
  /// crue »), ou null. On préfère l'aliment brut (« cru ») et le nom le plus
  /// court : c'est un repère, pas une fiche exacte.
  FoodRef? match(String name) {
    final q = foldName(name);
    if (q.isEmpty) return null;
    return _cache.putIfAbsent(q, () {
      final words = q.split(' ').map(_singular).toList();
      final head = words.join(' ');
      FoodRef? best;
      var bestScore = 0.0;
      for (final f in foods) {
        final n = foldName(f.name);
        final first = n
            .split(',')
            .first
            .trim()
            .split(' ')
            .map(_singular)
            .join(' ');
        double score;
        if (first == head) {
          score = 100;
        } else if (first.startsWith('$head ')) {
          score = 60;
        } else if (words.every(
          n.split(RegExp("[ ,']+")).map(_singular).toSet().contains,
        )) {
          score = 30;
        } else {
          continue;
        }
        if (RegExp(r'\bcrue?s?\b').hasMatch(n)) score += 10;
        score -= n.length / 20;
        if (score > bestScore) {
          bestScore = score;
          best = f;
        }
      }
      return best;
    });
  }
}

String _singular(String w) =>
    w.length > 3 && (w.endsWith('s') || w.endsWith('x'))
    ? w.substring(0, w.length - 1)
    : w;

/// Minuscules, sans accents ni ponctuation superflue.
String foldName(String s) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyy';
  final b = StringBuffer();
  for (final c in s.trim().toLowerCase().split('')) {
    final i = from.indexOf(c);
    b.write(switch (c) {
      'œ' => 'oe',
      'æ' => 'ae',
      _ => i < 0 ? c : to[i],
    });
  }
  return b
      .toString()
      .replaceAll(RegExp("[^a-z0-9, ']"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
