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
    var line = raw.trim().replaceAll(RegExp(r'\s+\d+[.,]\d{2}\s*€?$'), '');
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
      RegExp("^(de |d'|du |des )", caseSensitive: false),
      '',
    );
    if (line.isEmpty) continue;
    final name = line[0].toUpperCase() + line.substring(1);
    drafts.add(
      LotDraft(name: name, quantity: qty, unit: unit, zone: guessZone(name)),
    );
  }
  return drafts;
}

/// Exemple proposé par « Essayer avec un exemple » (comme le prototype).
const String kExampleTicket = '4 tomates\n6 œufs\nPain de campagne';
const String kExampleVoice = '2 tomates en grappe\n1 bouquet de basilic';
