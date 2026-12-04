import 'package:alimo_core/alimo_core.dart';

// Spec 007 · Recettes personnelles : un texte collé ou dicté devient une
// recette à relire (titre, portions, temps, ingrédients, étapes). Règles
// locales, sans IA ; l'IA de l'API, si le foyer l'accepte, fait mieux et
// la personne relit de toute façon.

final _units = <String, String>{
  'g': 'g',
  'gr': 'g',
  'gramme': 'g',
  'grammes': 'g',
  'kg': 'kg',
  'kilo': 'kg',
  'kilos': 'kg',
  'ml': 'mL',
  'cl': 'cL',
  'l': 'L',
  'litre': 'L',
  'litres': 'L',
  'boîte': 'boîtes',
  'boîtes': 'boîtes',
  'boite': 'boîtes',
  'boites': 'boîtes',
  'tranche': 'tranches',
  'tranches': 'tranches',
  'gousse': 'gousses',
  'gousses': 'gousses',
  'sachet': 'sachets',
  'sachets': 'sachets',
  'paquet': 'paquets',
  'paquets': 'paquets',
  'pincée': 'pincée',
  'pincées': 'pincée',
  'pot': 'pots',
  'pots': 'pots',
  'verre': 'verres',
  'verres': 'verres',
  'bouquet': 'bouquets',
  'bouquets': 'bouquets',
};

final _spoons = <RegExp, String>{
  RegExp(
    r'^(c\.?\s*à\s*s\.?|cuill?(?:è|e)res?\s+à\s+soupe|c\.?\s*à\s*soupe|cas)\b',
    caseSensitive: false,
  ): 'c. à soupe',
  RegExp(
    r'^(c\.?\s*à\s*c\.?|cuill?(?:è|e)res?\s+à\s+café|c\.?\s*à\s*café|cac)\b',
    caseSensitive: false,
  ): 'c. à café',
};

const _words = {
  'un': 1.0,
  'une': 1.0,
  'deux': 2.0,
  'trois': 3.0,
  'quatre': 4.0,
  'cinq': 5.0,
  'six': 6.0,
  'huit': 8.0,
  'dix': 10.0,
  'douze': 12.0,
  'demi': 0.5,
};

final _bullet = RegExp(
  r'^\s*([-–•*·]|\d+\s*[.)]|étape\s*\d+\s*:?)\s*',
  caseSensitive: false,
);
final _header = RegExp(
  '^(ingr[ée]dients?|pr[ée]paration|[ée]tapes?|instructions?|recette|'
  r'm[ée]thode|d[ée]roul[ée])\s*:?\s*$',
  caseSensitive: false,
);
final _servings = RegExp(
  r'(?:pour\s+)?(\d+)\s*(personnes?|parts?|portions?|pers\.?)\b',
  caseSensitive: false,
);
final _meta = RegExp(
  r'^(temps|pr[ée]paration|cuisson|repos|total|dur[ée]e)\b[^\n]*?\d',
  caseSensitive: false,
);
final _duration = RegExp(
  r'(\d+)\s*(h|heures?)\s*(\d+)?|(\d+)\s*(?:min|minutes?|mn)\b',
  caseSensitive: false,
);

/// Minutes écrites dans un texte (« 1 h 15 », « 20 min »), additionnées.
int minutesIn(String text) {
  var total = 0;
  for (final m in _duration.allMatches(text)) {
    if (m.group(1) case final h?) {
      total += int.parse(h) * 60 + int.parse(m.group(3) ?? '0');
    } else {
      total += int.parse(m.group(4)!);
    }
  }
  return total;
}

/// Quantité, unité et nom d'une ligne d'ingrédient (« 2 c. à soupe d'huile »,
/// « 500 g de bœuf », « 1/2 citron », « Sel »). Null si ce n'est visiblement
/// pas un ingrédient.
Ingredient? ingredientLine(String raw) {
  var line = raw.trim().replaceFirst(_bullet, '').trim();
  if (line.isEmpty) return null;
  var optional = false;
  if (RegExp(
    r'\(?facultatif\)?|\(?optionnel\)?',
    caseSensitive: false,
  ).hasMatch(line)) {
    optional = true;
    line = line
        .replaceAll(
          RegExp(r'\s*\(?(facultatif|optionnel)\)?', caseSensitive: false),
          '',
        )
        .trim();
  }
  double? qty;
  final num = RegExp(r'^(\d+)\s*/\s*(\d+)|^(\d+(?:[.,]\d+)?)').firstMatch(line);
  if (num != null) {
    qty = num.group(1) != null
        ? int.parse(num.group(1)!) / int.parse(num.group(2)!)
        : double.parse(num.group(3)!.replaceAll(',', '.'));
    line = line.substring(num.end).trim();
  } else {
    final first = line.split(RegExp(r'\s+')).first.toLowerCase();
    if (_words[first] case final w?) {
      qty = w;
      line = line.substring(first.length).trim();
    }
  }
  var unit = 'pièces';
  if (qty != null) {
    var matched = false;
    for (final MapEntry(key: re, value: u) in _spoons.entries) {
      final m = re.firstMatch(line);
      if (m != null) {
        unit = u;
        line = line.substring(m.end).trim();
        matched = true;
        break;
      }
    }
    if (!matched) {
      final w = RegExp(r'^([^\s]+)').firstMatch(line)?.group(1) ?? '';
      if (_units[w.toLowerCase()] case final u?) {
        unit = u;
        line = line.substring(w.length).trim();
      }
    }
  }
  line = line
      .replaceFirst(
        RegExp("^(de |d'|d’|du |des |de la )", caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (line.isEmpty) return null;
  // Une phrase longue est une étape, pas un ingrédient.
  if (line.split(' ').length > 7) return null;
  return Ingredient(
    line[0].toUpperCase() + line.substring(1),
    qty ?? 1,
    qty == null ? 'au goût' : unit,
    optional: optional || qty == null && _toTaste(line),
  );
}

bool _toTaste(String name) => RegExp(
  '^(sel|poivre|piment|persil|coriandre|ciboulette|basilic|herbes)',
  caseSensitive: false,
).hasMatch(name);

bool _looksLikeIngredient(String line) {
  final l = line.replaceFirst(RegExp(r'^\s*[-–•*·]\s*'), '').trim();
  if (l.isEmpty || l.endsWith('.') && l.split(' ').length > 4) return false;
  final startsQty =
      RegExp(r'^(\d|½|¼)').hasMatch(l) ||
      _words.containsKey(l.split(' ').first.toLowerCase());
  return startsQty && l.split(' ').length <= 7 || _toTaste(l) && l.length < 30;
}

/// Une recette à relire, tirée d'un texte libre. Rien n'est enregistré ici.
Recipe parseRecipeText(String text, {required String id}) {
  final lines = [for (final l in text.split(RegExp(r'\r?\n'))) l.trim()]
      .where((l) => l.isNotEmpty)
      .toList();
  String? title;
  var servings = 0;
  var metaMinutes = 0;
  final ingredients = <Ingredient>[];
  final steps = <RecipeStep>[];
  String? section;
  for (final line in lines) {
    final h = _header.firstMatch(line);
    if (h != null) {
      section = h.group(1)!.toLowerCase().startsWith('ingr')
          ? 'ingredients'
          : 'steps';
      continue;
    }
    if (_meta.hasMatch(line) && line.length < 60) {
      metaMinutes += minutesIn(line);
      if (_servings.firstMatch(line) case final s?) {
        servings = int.parse(s.group(1)!);
      }
      continue;
    }
    if (_servings.firstMatch(line) case final s?
        when line.length < 40 && servings == 0) {
      servings = int.parse(s.group(1)!);
      if (title == null && !line.toLowerCase().startsWith('pour')) {
        title = line
            .substring(0, s.start)
            .replaceAll(RegExp(r'[\s(:,-]+$'), '');
        if (title.isEmpty) title = null;
      }
      continue;
    }
    if (title == null && section == null && !_looksLikeIngredient(line)) {
      title = line.replaceFirst(_bullet, '').replaceAll(RegExp(r'[:.]$'), '');
      continue;
    }
    final asIngredient = switch (section) {
      'ingredients' => ingredientLine(line),
      'steps' => null,
      _ => _looksLikeIngredient(line) ? ingredientLine(line) : null,
    };
    if (asIngredient != null) {
      ingredients.add(asIngredient);
      continue;
    }
    final step = line.replaceFirst(_bullet, '').trim();
    if (step.isEmpty) continue;
    final t = minutesIn(step);
    steps.add(
      RecipeStep(
        step[0].toUpperCase() + step.substring(1),
        timerMinutes: t > 0 ? t : null,
      ),
    );
  }
  final stepMinutes = steps.fold(0, (a, s) => a + (s.timerMinutes ?? 0));
  final minutes = metaMinutes > 0
      ? metaMinutes
      : stepMinutes > 0
      ? stepMinutes + 10
      : 30;
  return Recipe(
    id: id,
    title: title ?? 'Ma recette',
    minutes: minutes,
    servings: servings > 0 ? servings : 4,
    kcalPerServing: 0,
    ingredients: ingredients,
    steps: steps,
    personal: true,
  );
}
