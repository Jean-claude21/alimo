import 'dart:convert';
import 'dart:io';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

/// Rejoue les cas partagés de engine-spec/cases (décision 0008).
void main() {
  final dir = Directory('../../engine-spec/cases');
  for (final file in dir.listSync().whereType<File>()) {
    final spec = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final today = DateTime.parse(spec['today']! as String);
    if (spec['rule'] == 'constraints') {
      _constraints(spec);
      continue;
    }
    group(spec['rule'], () {
      for (final c in spec['cases']! as List<Object?>) {
        final m = (c! as Map).cast<String, Object?>();
        test(m['name'], () {
          final lot = Lot.fromJson({
            'id': 'x',
            'name': 'aliment',
            'quantity': 1,
            'added': '2026-11-01',
            ...(m['lot']! as Map).cast<String, Object?>(),
          });
          final got = switch (spec['rule']) {
            'dateStatus' => dateStatus(lot, today).name,
            'confidence' => confidence(lot, today).name,
            'deadline' => switch (deadline(lot)) {
              null => 'none',
              final d =>
                '${d.kind.name} ${d.date.toIso8601String().substring(0, 10)}',
            },
            _ => throw StateError('règle inconnue'),
          };
          expect(got, m['expect']);
        });
      }
    });
  }

  test('correspondance lot ↔ ingrédient', () {
    expect(sameFood('Tomates en grappe', 'tomate'), isTrue);
    expect(sameFood('Œufs', 'oeuf'), isTrue);
    expect(sameFood('Pâtes', 'tomate'), isFalse);
    expect(sameFood('Pâtes', 'Pâte brisée'), isFalse);
    expect(sameFood('Pommes', 'Pommes de terre'), isFalse);
    expect(sameFood('Lait demi-écrémé', 'Lait de coco'), isFalse);
    expect(sameFood('Steak haché', 'Viande hachée'), isTrue);
    expect(sameFood('Emmental', 'Emmental râpé'), isTrue);
  });
}

void _constraints(Map<String, Object?> spec) {
  final rules = ConstraintRules.fromJson(
    (jsonDecode(
      File('../../apps/alimo/assets/content/contraintes.json')
          .readAsStringSync(),
    ) as Map).cast<String, Object?>(),
  );
  List<String> l(Object? v) => [
    for (final e in (v as List<Object?>? ?? const [])) e! as String,
  ];
  group('constraints', () {
    for (final c in spec['cases']! as List<Object?>) {
      final m = (c! as Map).cast<String, Object?>();
      test(m['name'], () {
        final r = checkFood(
          rules,
          names: l(m['names']),
          members: [
            Member(
              id: 'x',
              name: 'X',
              profile: FoodProfile.fromJson(
                (m['profile']! as Map).cast<String, Object?>(),
              ),
            ),
          ],
          declared: l(m['declared']).toSet(),
          traces: l(m['traces']).toSet(),
          known: m['known'] as bool? ?? true,
        );
        final got = !r.checked
            ? 'none'
            : r.hits.isEmpty
            ? 'ok'
            : ([
                for (final h in r.hits) '${h.verdict.name}:${h.id}',
              ]..sort()).join(',');
        expect(got, m['expect']);
      });
    }
  });
}
