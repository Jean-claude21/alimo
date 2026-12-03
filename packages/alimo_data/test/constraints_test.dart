import 'dart:convert';
import 'dart:io';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter_test/flutter_test.dart';

// Spec 017 · profils alimentaires dans le foyer.
void main() {
  final rules = ConstraintRules.fromJson(
    (jsonDecode(
              File(
                '../../apps/alimo/assets/content/contraintes.json',
              ).readAsStringSync(),
            )
            as Map)
        .cast<String, Object?>(),
  );

  Future<FoodAction> action() async {
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 3, 12),
    )..rules = rules;
    await a.init();
    return a;
  }

  test('chaque allergène a une étiquette Open Food Facts et des mots', () {
    expect(rules.allergens, hasLength(14));
    for (final a in rules.allergens) {
      expect(a.off, isNotEmpty, reason: a.id);
      expect(a.words, isNotEmpty, reason: a.id);
      expect(rules.fromOff(a.off.first), a.id);
    }
    expect(rules.fromOff('en:none'), isNull);
  });

  test('le profil est enregistré, relu et vérifie les lots', () async {
    final a = await action();
    final me = a.state.members.first.id;
    await a.saveProfile(
      me,
      FoodProfile(
        allergies: const {'lait'},
        consentAt: DateTime(2026, 12, 3),
        reviewed: true,
      ),
    );
    final back = Household.fromJson(
      (jsonDecode(jsonEncode(a.state.toJson())) as Map)
          .cast<String, Object?>(),
    );
    expect(back.members.first.profile.allergies, {'lait'});
    expect(back.members.first.profile.consentAt, isNotNull);

    await a.addLots([
      const LotDraft(name: 'Biscuits', unit: 'paquets', traces: ['lait']),
      const LotDraft(name: 'Yaourt nature', unit: 'pots'),
    ]);
    final biscuits = a.state.lots.firstWhere((l) => l.name == 'Biscuits');
    expect(biscuits.traces, ['lait']);
    expect(a.checkLotFor(biscuits)!.verdict, Verdict.traces);
    final yaourt = a.state.lots.firstWhere((l) => l.name == 'Yaourt nature');
    expect(a.checkLotFor(yaourt)!.verdict, Verdict.blocked);
  });

  test('« rien à signaler » est retenu sans rien vérifier', () async {
    final a = await action();
    await a.saveProfile(
      a.state.members.first.id,
      const FoodProfile(reviewed: true),
    );
    expect(a.state.members.first.profile.reviewed, isTrue);
    await a.addLots([const LotDraft(name: 'Beurre')]);
    final lot = a.state.lots.single;
    expect(a.checkLotFor(lot)!.checked, isFalse);
  });
}
