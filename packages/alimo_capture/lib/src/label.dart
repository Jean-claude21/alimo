import 'package:alimo_core/alimo_core.dart';

// Spec 004 / 010 · Lire l'étiquette : les dates et le numéro de lot dans le
// texte d'une photo (OCR). Règle d'or de la note de cadrage : une date de
// fabrication, d'emballage ou un numéro de lot ne sont JAMAIS une date limite.

/// Nature d'une date lue sur l'emballage.
enum LabelDateKind {
  /// « À consommer jusqu'au » : limite de sécurité.
  dlc,

  /// « À consommer de préférence avant » : repère de qualité.
  ddm,

  /// Fabrication, emballage, conditionnement : pas une date limite.
  made,

  /// Une date sans mention : à confirmer par la personne.
  unknown,
}

class LabelDate {
  const new(this.date, this.kind, this.text);
  final DateTime date;
  final LabelDateKind kind;

  /// Le morceau de texte lu, pour que la personne vérifie.
  final String text;
}

class LabelReading {
  const new({this.dates = const [], this.lotNumber = ''});
  final List<LabelDate> dates;
  final String lotNumber;

  /// La date à retenir : DLC d'abord, sinon DDM ; jamais une fabrication.
  /// Sans mention, une seule date candidate est proposée (à confirmer).
  LabelDate? get best {
    for (final k in [LabelDateKind.dlc, LabelDateKind.ddm]) {
      final d = dates.where((d) => d.kind == k).firstOrNull;
      if (d != null) return d;
    }
    final unknown = dates.where((d) => d.kind == LabelDateKind.unknown);
    return unknown.length == 1 ? unknown.single : null;
  }

  DateKind get dateKind => switch (best?.kind) {
    LabelDateKind.dlc => DateKind.dlc,
    LabelDateKind.ddm => DateKind.ddm,
    _ => DateKind.none,
  };
}

const _months = {
  'jan': 1,
  'janv': 1,
  'janvier': 1,
  'fev': 2,
  'fevr': 2,
  'fevrier': 2,
  'feb': 2,
  'mar': 3,
  'mars': 3,
  'avr': 4,
  'avril': 4,
  'apr': 4,
  'mai': 5,
  'may': 5,
  'juin': 6,
  'jun': 6,
  'juil': 7,
  'juillet': 7,
  'jul': 7,
  'aou': 8,
  'aout': 8,
  'aug': 8,
  'sep': 9,
  'sept': 9,
  'septembre': 9,
  'oct': 10,
  'octobre': 10,
  'nov': 11,
  'novembre': 11,
  'dec': 12,
  'decembre': 12,
};

String _plain(String s) {
  const from = 'àâäéèêëîïôöùûüç';
  const to = 'aaaeeeeiioouuuc';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = from.indexOf(c);
    b.write(i < 0 ? c : to[i]);
  }
  return b.toString();
}

final _dlc = RegExp(
  r'(consommer\s*jusqu|\bdlc\b|use\s*by|\bexp\b|limite\s*de\s*consommation)',
);
final _ddm = RegExp(
  r'(de\s*preference|\bddm\b|\bdluo\b|best\s*before|\bbbe\b|\bbb\b|\ba\s*consommer\s*avant)',
);
final _made = RegExp(
  r'(fabri|\bfab\b|emball|condition|\bprod|\bmfg\b|\bpacked\b|\bpkd\b|\bne\s*le\b)',
);
final _lot = RegExp(
  r'\b(?:lot|n\s*°\s*de\s*lot|l)\s*[:.\-]?\s*([a-z0-9][a-z0-9\-/]{2,14})',
);
final _numeric = RegExp(
  r'\b(\d{1,2})\s*[/.\-\s]\s*(\d{1,2})\s*[/.\-\s]\s*(\d{2,4})\b',
);
final _monthYear = RegExp(r'\b(\d{1,2})\s*[/.\-]\s*(\d{4})\b');
final _named = RegExp(
  r'\b(?:(\d{1,2})\s*)?(' +
      (_months.keys.toList()..sort((a, b) => b.length - a.length)).join('|') +
      r')\.?\s*(\d{2,4})\b',
);

int _year(String y) {
  final n = int.parse(y);
  return y.length == 2 ? 2000 + n : n;
}

DateTime? _valid(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return null;
  final t = DateTime(y, m, d);
  return t.month == m ? t : null;
}

/// Lit les dates et le numéro de lot d'un texte d'étiquette.
LabelReading readLabel(String ocr) {
  final dates = <LabelDate>[];
  var lot = '';
  // Une mention vaut pour sa ligne et, si la ligne n'a pas de date, pour la
  // suivante (« À consommer jusqu'au : » puis la date en dessous).
  LabelDateKind? carried;
  for (final raw in ocr.split('\n')) {
    final line = _plain(raw);
    LabelDateKind? kind;
    if (_made.hasMatch(line)) {
      kind = LabelDateKind.made;
    } else if (_ddm.hasMatch(line)) {
      kind = LabelDateKind.ddm;
    } else if (_dlc.hasMatch(line)) {
      kind = LabelDateKind.dlc;
    }
    if (lot.isEmpty) {
      final m = _lot.firstMatch(line.replaceAll(_numeric, ' '));
      if (m != null && RegExp(r'\d').hasMatch(m.group(1)!)) {
        lot = m.group(1)!.toUpperCase();
      }
    }
    final found = <(DateTime, String)>[];
    final triples = _numeric.allMatches(line).toList();
    for (final m in triples) {
      final d = _valid(
        _year(m.group(3)!),
        int.parse(m.group(2)!),
        int.parse(m.group(1)!),
      );
      if (d != null) found.add((d, m.group(0)!));
    }
    if (triples.isEmpty) {
      for (final m in _monthYear.allMatches(line)) {
        // « 12/2027 » : une DDM au mois, comprise comme la fin du mois.
        final mo = int.parse(m.group(1)!);
        final y = int.parse(m.group(2)!);
        final d = _valid(y, mo, 1);
        if (d != null) found.add((DateTime(y, mo + 1, 0), m.group(0)!));
      }
    }
    if (triples.isEmpty && found.isEmpty) {
      for (final m in _named.allMatches(line)) {
        final mo = _months[m.group(2)!];
        if (mo == null) continue;
        final y = _year(m.group(3)!);
        final day = m.group(1);
        final d = day == null
            ? _valid(y, mo, 1)?.let((_) => DateTime(y, mo + 1, 0))
            : _valid(y, mo, int.parse(day));
        if (d != null) found.add((d, m.group(0)!));
      }
    }
    final k = kind ?? carried;
    for (final (d, text) in found) {
      dates.add(LabelDate(d, k ?? LabelDateKind.unknown, text.trim()));
    }
    carried = found.isEmpty ? kind : null;
  }
  return LabelReading(dates: dates, lotNumber: lot);
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
