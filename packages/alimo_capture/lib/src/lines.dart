import 'package:alimo_core/alimo_core.dart';

/// Modes de capture (planches 02 et 03).
enum CaptureMode {
  video('Vidéo'),
  photo('Photo'),
  barcode('Code-barres'),
  ticket('Ticket'),
  voice('Voix'),
  manual('Saisie');

  new(this.label);
  final String label;
}

final _unitWords = <String, String>{
  'g': 'g',
  'gr': 'g',
  'kg': 'kg',
  'ml': 'mL',
  'cl': 'mL',
  'l': 'L',
  'pot': 'pots',
  'pots': 'pots',
  'paquet': 'paquets',
  'paquets': 'paquets',
  'bouteille': 'bouteilles',
  'bouteilles': 'bouteilles',
  'portion': 'portions',
  'portions': 'portions',
};

const _freezer = ['surgelé', 'surgelée', 'surgelés', 'glace', 'congel'];
const _pantry = [
  'pâte',
  'pates',
  'riz',
  'farine',
  'sucre',
  'huile',
  'lentille',
  'conserve',
  'pain',
  'café',
  'thé',
  'sel',
  'vinaigre',
  'sauce',
  'biscuit',
  'céréale',
];

const _fridge = [
  'lait',
  'yaourt',
  'fromage',
  'beurre',
  'crème',
  'jambon',
  'viande',
  'poulet',
  'poisson',
  'saumon',
  'salade',
  'œuf',
  'oeuf',
];

/// Zone probable d'un aliment d'après son nom (l'utilisateur corrige).
/// [fallback] sert quand le nom ne dit rien : un produit emballé scanné va
/// plutôt au placard, un produit frais saisi plutôt au frigo.
Zone guessZone(String name, {Zone fallback = Zone.frigo}) {
  final n = name.toLowerCase();
  if (_freezer.any(n.contains)) return Zone.congelateur;
  if (_pantry.any(n.contains)) return Zone.placard;
  if (_fridge.any(n.contains)) return Zone.frigo;
  return fallback;
}

/// Transforme des lignes de ticket ou de dictée en lignes à vérifier.
/// « 4 tomates », « 500 g de farine », « 1 bouquet de basilic », « Pain ».
List<LotDraft> parseLines(String text) {
  final drafts = <LotDraft>[];
  final number = RegExp(r'^(\d+(?:[.,]\d+)?)\s*(.*)$');
  for (final raw in text.split(RegExp(r'[\n;]+'))) {
    var line = raw.trim();
    // Un prix en fin de ligne (ticket) est gardé avec l'aliment.
    int? priceCents;
    if (RegExp(r'\s+(\d+[.,]\d{2})\s*€?$').firstMatch(line) case final p?) {
      final c = _cents(p.group(1)!);
      if (c > 0) priceCents = c;
      line = line.substring(0, p.start);
    }
    if (line.isEmpty) continue;
    var qty = 1.0;
    var unit = 'pièces';
    final m = number.firstMatch(line);
    if (m != null) {
      qty = double.parse(m.group(1)!.replaceAll(',', '.'));
      line = m.group(2)!.trim();
      final first = line.split(' ').first.toLowerCase();
      if (_unitWords.containsKey(first)) {
        unit = _unitWords[first]!;
        if (first == 'cl') qty *= 10;
        line = line.substring(first.length).trim();
      }
    }
    line = line.replaceFirst(
      RegExp("^(de |d'|d’|du |des )", caseSensitive: false),
      '',
    );
    if (line.isEmpty) continue;
    final name = line[0].toUpperCase() + line.substring(1);
    drafts.add(
      LotDraft(
        name: name,
        quantity: qty,
        unit: unit,
        zone: guessZone(name),
        priceCents: priceCents,
      ),
    );
  }
  return drafts;
}

/// Exemple proposé par « Essayer avec un exemple » (comme le prototype).
const String kExampleTicket = '4 tomates\n6 œufs\nPain de campagne';
const String kExampleVoice = '2 tomates en grappe\n1 bouquet de basilic';

// --- Ticket lu par la caméra (OCR) ------------------------------------------

const _ticketNoise = [
  'total',
  'tva',
  'carte',
  ' cb',
  'cb ',
  'especes',
  'espèces',
  'rendu',
  'remise',
  'fidelite',
  'fidélité',
  'merci',
  'ticket',
  'caisse',
  'siret',
  'tel',
  'tél',
  'montant',
  'paiement',
  'avoir',
  'bon achat',
  'sous-total',
  'a payer',
  'à payer',
  'nb articles',
  'articles',
];

/// Garde, dans le texte brut d'un ticket de caisse, les lignes qui
/// ressemblent à un article (un libellé suivi d'un prix), prix compris.
/// Les lignes « 2 x 1,25 » donnent la quantité de l'article qui précède et
/// son prix total.
/// Le résultat est à relire : rien n'entre en cuisine sans confirmation.
String ticketLines(String ocr) {
  final price = RegExp(
    r'(-?\d+[.,]\d{2})\s*(€|eur|[a-z])?\s*$',
    caseSensitive: false,
  );
  final multi = RegExp(
    r'^(\d+)\s*[x×*]\s*(\d+[.,]\d{2})',
    caseSensitive: false,
  );
  final out = <(String, int)>[];
  for (final raw in ocr.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final m = multi.firstMatch(line);
    if (m != null && out.isNotEmpty) {
      final n = int.parse(m.group(1)!);
      out.last = (
        '$n ${out.last.$1.replaceFirst(RegExp(r'^\d+ '), '')}',
        n * _cents(m.group(2)!),
      );
      continue;
    }
    final lower = ' ${line.toLowerCase()} ';
    if (_ticketNoise.any(lower.contains)) continue;
    final p = price.firstMatch(line);
    if (p == null || p.group(1)!.startsWith('-')) continue;
    var name = line.substring(0, p.start).trim();
    name = name
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .replaceAll(RegExp('[*#]+'), '');
    if (RegExp('[a-zA-Zà-ÿ]{3,}').allMatches(name).isEmpty) continue;
    out.add((_capitalize(name.toLowerCase()), _cents(p.group(1)!)));
  }
  return [for (final (name, c) in out) '$name ${_euros(c)}'].join('\n');
}

int _cents(String s) => (double.parse(s.replaceAll(',', '.')) * 100).round();

String _euros(int c) => '${c ~/ 100},${(c % 100).toString().padLeft(2, '0')}';

// --- Dictée ------------------------------------------------------------------

const _numberWords = {
  'un': '1',
  'une': '1',
  'deux': '2',
  'trois': '3',
  'quatre': '4',
  'cinq': '5',
  'six': '6',
  'sept': '7',
  'huit': '8',
  'neuf': '9',
  'dix': '10',
  'douze': '12',
  'quinze': '15',
  'vingt': '20',
  'une douzaine': '12',
  'une demi-douzaine': '6',
};

/// Transforme une phrase dictée (« deux tomates, un litre de lait et six
/// œufs ») en lignes que [parseLines] sait lire.
String speechLines(String speech) {
  final parts = speech
      .toLowerCase()
      .replaceAll(RegExp(r'\s+(et|puis|avec)\s+'), ',')
      .split(RegExp(r'[,.;\n]+'));
  final words = _numberWords.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final out = <String>[];
  for (var p in parts) {
    p = p.trim();
    if (p.isEmpty) continue;
    for (final w in words) {
      if (p == w || p.startsWith('$w ')) {
        p = '${_numberWords[w]} ${p.substring(w.length).trim()}';
        break;
      }
    }
    for (final (pattern, unit) in [
      (r'^(\d+) litres? (de |d.)?', 'l'),
      (r'^(\d+) kilos? (de |d.)?', 'kg'),
      (r'^(\d+) grammes? (de |d.)?', 'g'),
    ]) {
      p = p.replaceFirstMapped(RegExp(pattern), (m) => '${m[1]} $unit ');
    }
    out.add(p);
  }
  return out.join('\n');
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
