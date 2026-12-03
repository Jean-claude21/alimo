import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2026, 12, 3);
  Lot lot(
    String id,
    String name, {
    double q = 2,
    Zone zone = Zone.frigo,
    DateTime? expiry,
    bool opened = false,
    int added = 1,
  }) => Lot(
    id: id,
    name: name,
    quantity: q,
    unit: 'pièces',
    zone: zone,
    added: DateTime(2026, 11, added),
    lastSeen: DateTime(2026, 11, added),
    dateKind: expiry == null ? DateKind.none : DateKind.dlc,
    expiry: expiry,
    opened: opened,
  );

  Future<FoodAction> action(List<Lot> lots) async {
    final a = FoodAction(
      MemoryHouseholdStore(Household(lots: lots)),
      clock: () => day,
    );
    await a.init();
    return a;
  }

  test('doublons : même aliment et même date seulement, jamais ouverts', () {
    final d = DateTime(2026, 12, 10);
    final groups = duplicateGroups([
      lot('a', 'Tomates'),
      lot('b', ' tomates '),
      lot('c', 'Yaourts', expiry: d),
      lot('d', 'Yaourts', expiry: DateTime(2026, 12, 20)),
      lot('e', 'Œufs', opened: true),
      lot('f', 'Œufs'),
      lot('g', 'Tomates', zone: Zone.placard),
    ]);
    expect(groups.map((g) => g.map((l) => l.id).toList()), [
      ['a', 'b'],
    ]);
  });

  test('Magic Reset applique le relevé et laisse le reste intact', () async {
    final a = await action([
      lot('a', 'Tomates', added: 2),
      lot('b', 'Tomates', q: 4),
      lot('c', 'Lait'),
      lot('d', 'Beurre'),
      lot('e', 'Riz', zone: Zone.placard),
    ]);
    final s = await a.resetZone(
      Zone.frigo,
      {
        'a': const ResetEntry(present: true),
        'b': const ResetEntry(present: true, quantity: 3),
        'c': const ResetEntry(present: false),
      },
      merge: [
        ['a', 'b'],
      ],
    );
    expect(s, (confirmed: 1, corrected: 1, removed: 1, merged: 1));
    final lots = {for (final l in a.state.lots) l.id: l};
    expect(lots.keys, {'b', 'd', 'e'});
    expect(lots['b']!.quantity, 5);
    expect(lots['b']!.lastSeen, day);
    expect(lots['b']!.events.last.note, 'Regroupé (2 lots)');
    expect(lots['d']!.lastSeen, DateTime(2026, 11));
    expect(lots['e']!.lastSeen, DateTime(2026, 11));
  });
}
