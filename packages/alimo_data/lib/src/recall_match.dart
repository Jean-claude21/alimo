import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/src/sources.dart';

// Spec 006 partie 2 · rapprocher un avis RappelConso d'un lot du foyer par le
// code-barres, puis par le numéro de lot ou la date imprimée.

enum RecallFit {
  /// Le numéro de lot (ou la date) figure dans l'avis : ne pas consommer.
  yourLot,

  /// Même produit, numéro de lot inconnu : vérifier l'emballage.
  checkLot,

  /// Même produit, mais un autre numéro de lot.
  otherLot,
}

String _flat(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s.\-/]'), '');

/// Comment l'avis [r] concerne le lot [l] ; null s'il ne le concerne pas.
RecallFit? matchRecall(Recall r, Lot l) {
  final gtin = l.gtin.replaceAll(RegExp(r'\D'), '');
  if (gtin.isEmpty || r.gtin == null) return null;
  if (r.gtin!.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^0+'), '') !=
      gtin.replaceFirst(RegExp('^0+'), '')) {
    return null;
  }
  final ident = r.identification;
  final e = l.expiry;
  if (e != null) {
    final dd = e.day.toString().padLeft(2, '0');
    final mm = e.month.toString().padLeft(2, '0');
    if (ident.contains('$dd/$mm/${e.year}')) return RecallFit.yourLot;
  }
  final lot = _flat(l.lotNumber);
  if (lot.isEmpty) return RecallFit.checkLot;
  if (lot.length >= 3 && _flat(ident).contains(lot)) return RecallFit.yourLot;
  final n = int.tryParse(lot);
  if (n != null) {
    for (final m in RegExp(r'(\d+)\s*(?:à|a|-)\s*(\d+)').allMatches(ident)) {
      final lo = int.parse(m[1]!);
      final hi = int.parse(m[2]!);
      if (n >= lo && n <= hi) return RecallFit.yourLot;
    }
  }
  return RecallFit.otherLot;
}

/// Comme [matchRecall], en regardant aussi les lots d'origine d'une
/// préparation maison (spec 016). Garde la correspondance la plus sûre.
RecallFit? matchRecallWithOrigins(Recall r, Lot l) {
  final fits = [
    matchRecall(r, l),
    for (final o in l.madeFrom)
      matchRecall(
        r,
        l.copyWith(
          gtin: o.gtin,
          lotNumber: o.lotNumber,
          expiry: o.expiry,
          clearExpiry: o.expiry == null,
        ),
      ),
  ].nonNulls.toList();
  if (fits.isEmpty) return null;
  return fits.reduce((a, b) => a.index <= b.index ? a : b);
}
