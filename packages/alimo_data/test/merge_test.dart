import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> lot(String id, num q) => {
  'id': id,
  'name': id,
  'quantity': q,
};

void main() {
  final base = <String, Object?>{
    'lots': [lot('a', 1), lot('b', 2), lot('c', 3)],
    'techniquesSeen': ['t1'],
    'weeklyBudgetCents': 4000,
  };

  test('les changements de chaque côté se cumulent', () {
    final local = {
      ...base,
      'lots': [lot('a', 5), lot('b', 2), lot('c', 3), lot('d', 1)],
      'techniquesSeen': ['t1', 't2'],
    };
    final remote = {
      ...base,
      'lots': [lot('a', 1), lot('b', 9), lot('c', 3), lot('e', 1)],
      'weeklyBudgetCents': 5000,
    };
    final m = mergeHousehold(base, local, remote);
    expect(m['lots'], [
      lot('a', 5),
      lot('b', 9),
      lot('c', 3),
      lot('e', 1),
      lot('d', 1),
    ]);
    expect(m['techniquesSeen'], containsAll(['t1', 't2']));
    expect(m['weeklyBudgetCents'], 5000);
  });

  test('une suppression d’un côté reste une suppression', () {
    final local = {
      ...base,
      'lots': [lot('a', 1), lot('c', 3)],
    }; // b consommé ici
    final remote = {
      ...base,
      'lots': [lot('a', 1), lot('b', 2)],
    }; // c supprimé là-bas
    final m = mergeHousehold(base, local, remote);
    expect(m['lots'], [lot('a', 1)]);
  });

  test('renvoyer un état déjà accepté ne change rien', () {
    final m = mergeHousehold(base, base, base);
    expect(sameJson(m, base), isTrue);
  });

  test('premier rattachement : tout s’ajoute', () {
    final local = {
      'lots': [lot('x', 1)],
    };
    final remote = {
      'lots': [lot('y', 1)],
    };
    final m = mergeHousehold(const {}, local, remote);
    expect(m['lots'], [lot('y', 1), lot('x', 1)]);
  });

  test('ce que sont devenus les aliments se cumule des deux côtés', () {
    Map<String, Object?> out(String n, String kind) => {
      'lotId': n,
      'name': n,
      'kind': kind,
      'date': '2026-12-04',
      'quantity': 1,
      'unit': 'pièces',
    };
    final b = {
      'outcomes': [out('pain', 'eaten'), out('lait', 'lost')],
    };
    // Ici : une salade jetée, et « Annuler » sur le lait perdu.
    final local = {
      'outcomes': [out('pain', 'eaten'), out('salade', 'lost')],
    };
    // Là-bas : des yaourts mangés.
    final remote = {
      'outcomes': [
        out('pain', 'eaten'),
        out('lait', 'lost'),
        out('yaourt', 'eaten'),
      ],
    };
    final m = mergeHousehold(b, local, remote);
    expect((m['outcomes']! as List).map((e) => (e as Map)['name']), [
      'pain',
      'yaourt',
      'salade',
    ]);
  });

  test('le même lot modifié des deux côtés : champ par champ', () {
    Map<String, Object?> lait(
      num q, {
      String photo = '',
      List<String> events = const [],
    }) => {
      'id': 'lait',
      'name': 'Lait',
      'quantity': q,
      'photo': photo,
      'events': [
        for (final e in events) {'type': e},
      ],
    };
    final b = {
      'lots': [lait(1)],
    };
    final local = {
      'lots': [
        lait(0.5, events: ['ouverture']),
      ],
    };
    final remote = {
      'lots': [
        lait(1, photo: 'p.jpg', events: ['deplacement']),
      ],
    };
    final m = mergeHousehold(b, local, remote);
    final l = (m['lots']! as List).single as Map;
    expect(l['quantity'], 0.5);
    expect(l['photo'], 'p.jpg');
    expect((l['events'] as List).map((e) => (e as Map)['type']), [
      'deplacement',
      'ouverture',
    ]);
  });
}
