import 'dart:io';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final guide = CareGuide.parse(
    File('../../apps/alimo/assets/content/conservation.json')
        .readAsStringSync(),
  );

  test(
    'le registre se lit et chaque catégorie a des conseils et une source',
    () {
      expect(guide.categories.length, greaterThan(25));
      for (final c in guide.categories) {
        expect(c.tips.where, isNotNull, reason: c.id);
        expect(c.sources, isNotEmpty, reason: c.id);
        for (final s in c.sources) {
          expect(guide.sources.containsKey(s), isTrue, reason: '${c.id} $s');
        }
      }
    },
  );

  test('correspondance prudente des noms', () {
    String? id(String name) => guide.match(name)?.id;
    expect(id('Pâté de campagne'), 'charcuterie');
    expect(id('Pâtes complètes'), 'epicerie-seche');
    expect(id('Pâte feuilletée'), 'pate-tarte');
    expect(id('Steak haché 5 %'), 'viande-hachee');
    expect(id('Pommes de terre'), 'tubercules');
    expect(id('Pommes Golden'), 'fruits-ambiants');
    expect(id('Fromage blanc'), 'yaourt');
    expect(id('Comté 18 mois'), 'fromage-dur');
    expect(id('Œufs plein air'), 'oeufs');
    expect(id('Petits pois surgelés'), 'surgele');
    expect(id('Lait demi-écrémé'), 'lait');
    expect(id('Bananes'), 'banane');
    expect(id('Baguette tradition'), 'pain');
    expect(id('Pain de mie'), 'pain-mie');
    expect(id('Restes · Omelette'), 'reste');
    expect(id('Bidule inconnu'), isNull);
  });

  test('banane : l’état fixe l’estimation, sans inventer de date', () async {
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 3),
    )..guide = guide;
    await a.init();
    await a.addLots([const LotDraft(name: 'Bananes', zone: Zone.placard)]);
    final b = a.state.lots.single;
    expect(b.care!.id, 'banane');
    expect(deadline(b)!.kind, DeadlineKind.estimate);
    await a.setLotState(b.id, 'tachetee');
    final t = a.lot(b.id)!;
    expect(t.care!.state, 'tachetee');
    expect(deadline(t)!.date, DateTime(2026, 12, 4));
    expect(Lot.fromJson(t.toJson()).care!.days[Zone.placard], 1);
  });

  test('gestes : ouvrir, congeler, décongeler, annuler', () async {
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 3),
    )..guide = guide;
    await a.init();
    await a.addLots([
      LotDraft(
        name: 'Crème fraîche',
        dateKind: DateKind.dlc,
        expiry: DateTime(2026, 12, 20),
      ),
    ]);
    final c = a.state.lots.single;
    final before = a.lot(c.id)!;
    await a.logLotEvent(c.id, LotEventType.ouverture, DateTime(2026, 12, 3));
    expect(deadline(a.lot(c.id)!)!.kind, DeadlineKind.opened);
    await a.restoreLot(before);
    expect(a.lot(c.id)!.opened, isFalse);

    await a.logLotEvent(c.id, LotEventType.congelation, DateTime(2026, 12, 3));
    await a.logLotEvent(
      c.id,
      LotEventType.decongelation,
      DateTime(2026, 12, 5),
    );
    final thawed = a.lot(c.id)!;
    expect(thawed.zone, Zone.frigo);
    expect(thawed.expiry, DateTime(2026, 12, 20), reason: 'jamais effacée');
    expect(deadline(thawed)!.kind, DeadlineKind.thawed);

    await a.useSome(c.id, 0.5);
    expect(a.lot(c.id)!.quantity, 0.5);
    await a.logLotEvent(c.id, LotEventType.don, DateTime(2026, 12, 5));
    expect(a.lot(c.id), isNull);
  });
}
