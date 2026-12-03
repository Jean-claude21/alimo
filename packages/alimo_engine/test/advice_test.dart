import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

Technique _c(String id, List<String> when) =>
    Technique(id: id, title: id, steps: const [], advice: true, when: when);

Lot _lot(
  String name, {
  String zone = 'frigo',
  List<Object?> events = const [],
}) => Lot.fromJson({
  'id': name,
  'name': name,
  'quantity': 1,
  'zone': zone,
  'added': '2026-11-20',
  'events': events,
});

void main() {
  final now = DateTime(2026, 12, 3);
  final capsules = [
    _c('congeler-bien', ['freezer']),
    _c('decongeler', ['thawed', 'freezer']),
    _c('viande-crue', ['raw_meat']),
  ];

  test('rien à dire : pas de conseil', () {
    expect(adviceFor(capsules, [_lot('Riz', zone: 'placard')], now), isNull);
  });

  test('un aliment décongelé passe avant le reste', () {
    final got = adviceFor(capsules, [
      _lot('Steak haché'),
      _lot(
        'Poisson',
        events: [
          {'type': 'decongelation', 'date': '2026-12-02'},
        ],
      ),
    ], now);
    expect(got?.id, 'decongeler');
  });

  test('une capsule lue laisse la place à la suivante', () {
    final got = adviceFor(
      capsules,
      [_lot('Steak haché')],
      now,
      seen: {'viande-crue'},
    );
    expect(got, isNull);
    expect(adviceFor(capsules, [_lot('Steak haché')], now)?.id, 'viande-crue');
  });
}
