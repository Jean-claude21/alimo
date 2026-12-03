import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/engine.dart';

// Spec 021 · Le conseil au bon moment : la capsule qui correspond à ce qui
// se passe dans la cuisine, pas une leçon au hasard.

/// Les moments présents dans la cuisine d'un lot (voir `Technique.when`).
Set<String> momentsOf(Lot l, DateTime now) {
  final recent = now.subtract(const Duration(days: 2));
  bool lately(LotEventType t) =>
      l.events.any((e) => e.type == t && e.date.isAfter(recent));
  final name = normalize(l.name);
  return {
    if (l.zone == Zone.congelateur && l.added.isAfter(recent)) 'freezer',
    if (lately(LotEventType.congelation)) 'freezer',
    if (lately(LotEventType.decongelation)) 'thawed',
    if (lately(LotEventType.ouverture)) 'opened',
    if (name.startsWith('reste')) 'leftovers',
    if (RegExp(r'\b(viande|poulet|steak|hache|boeuf|porc|dinde|veau|agneau)\b')
        .hasMatch(name))
      'raw_meat',
    if (RegExp(r'\b(pain|baguette)\b').hasMatch(name)) 'bread',
  };
}

/// Le conseil du moment : une capsule pas encore lue qui répond à ce qui se
/// passe (aliment congelé, décongelé, à finir, restes, courses…).
Technique? adviceFor(
  List<Technique> capsules,
  List<Lot> lots,
  DateTime now, {
  Set<String> seen = const {},
}) {
  final moments = <String>{
    for (final l in lots) ...momentsOf(l, now),
    if (useSoon(lots, now).isNotEmpty) 'soon',
    if (lots.where((l) => dayOf(l.added) == dayOf(now)).length >= 3) 'shopping',
  };
  // L'ordre des moments dit l'urgence : sécurité d'abord.
  const priority = [
    'thawed',
    'leftovers',
    'raw_meat',
    'freezer',
    'soon',
    'opened',
    'shopping',
    'bread',
  ];
  final advice = capsules.where((c) => c.advice && !seen.contains(c.id));
  for (final m in priority) {
    if (!moments.contains(m)) continue;
    final c = advice.where((c) => c.when.contains(m)).firstOrNull;
    if (c != null) return c;
  }
  return null;
}
