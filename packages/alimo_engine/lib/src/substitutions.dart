import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/engine.dart';

// Spec 016 · Remplacer un ingrédient manquant par ce qu'on a déjà.

class Substitution {
  const new(this.forName, this.use, this.note);

  factory fromJson(Map<String, Object?> j) => Substitution(
    j['for']! as String,
    [...(j['use']! as List<Object?>).cast<String>()],
    j['note'] as String? ?? '',
  );

  final String forName;
  final List<String> use;

  /// Comment doser (« 80 % de la quantité en huile »).
  final String note;
}

/// Un remplaçant présent dans la cuisine.
class Substitute {
  const new(this.lot, this.note);
  final Lot lot;
  final String note;
}

class SubstitutionTable {
  const new(this.entries);

  factory fromJson(List<Object?> j) => SubstitutionTable([
    for (final e in j)
      Substitution.fromJson((e! as Map).cast<String, Object?>()),
  ]);

  final List<Substitution> entries;

  /// Les remplaçants de l'ingrédient qui sont dans la cuisine, dans l'ordre
  /// de préférence du registre.
  List<Substitute> inStock(Ingredient i, List<Lot> lots, DateTime now) {
    final entry = entries.where((e) => sameFood(e.forName, i.name)).firstOrNull;
    if (entry == null) return const [];
    final present = lots.where(
      (l) => l.quantity > 0 && dateStatus(l, now) != DateStatus.expired,
    );
    return [
      for (final name in entry.use)
        if (present.where((l) => sameFood(l.name, name)).firstOrNull
            case final lot?)
          Substitute(lot, entry.note),
    ];
  }
}
