import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const awa = Member(
    id: 'awa',
    name: 'Awa',
    profile: FoodProfile(
      allergies: {'arachide'},
      diets: {'vegetarien'},
      avoid: ['coriandre'],
      goal: 'perte',
      private: true,
    ),
  );
  const leo = Member(
    id: 'leo',
    name: 'Léo',
    profile: FoodProfile(avoid: ['poivron']),
  );
  final state = const Household(members: [awa, leo]).toJson();

  test(
    'un profil privé part sans objectif ni aversions, allergies gardées',
    () {
      final out = Household.fromJson(shareable(state));
      final a = out.members.firstWhere((m) => m.id == 'awa').profile;
      expect(a.allergies, {'arachide'});
      expect(a.diets, {'vegetarien'});
      expect(a.avoid, isEmpty);
      expect(a.goal, isEmpty);
      expect(a.private, isTrue);
      final l = out.members.firstWhere((m) => m.id == 'leo').profile;
      expect(l.avoid, ['poivron']);
    },
  );

  test('les champs privés reviennent après une synchronisation', () {
    final remote = shareable(state);
    final back = Household.fromJson(withPrivate(remote, state));
    final a = back.members.firstWhere((m) => m.id == 'awa').profile;
    expect(a.avoid, ['coriandre']);
    expect(a.goal, 'perte');
  });
}
