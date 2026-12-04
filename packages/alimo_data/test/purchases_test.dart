import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<FoodAction> fresh() async {
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4),
    );
    await a.init();
    return a;
  }

  test('achats réels : prix par ligne, lots chiffrés', () async {
    final a = await fresh();
    await a.saveShoppingItem(
      const ShoppingItem(
        id: 's1',
        name: 'Riz',
        quantity: 1000,
        unit: 'g',
        checked: true,
      ),
    );
    final drafts = await a.recordPurchase(250, prices: {'s1': 200});
    expect(a.state.purchases.single.lines.single.priceCents, 200);
    expect(drafts.single.priceCents, 200);
    await a.addLots(drafts);
    final riz = a.state.lots.single;
    expect(riz.priceCents, 200);
    expect(riz.boughtQuantity, 1000);
  });

  test('ce qu’on jette est valorisé, et « Annuler » efface la trace', () async {
    final a = await fresh();
    await a.addLots([
      const LotDraft(name: 'Salade', priceCents: 150),
      const LotDraft(name: 'Lait', unit: 'L', priceCents: 120),
    ]);
    final salade = a.state.lots.first;
    await a.logLotEvent(salade.id, LotEventType.perte, a.now);
    expect(a.state.outcomes.single.kind, OutcomeKind.lost);
    expect(a.state.outcomes.single.valueCents, 150);
    await a.restoreLot(salade);
    expect(a.state.outcomes, isEmpty);
    expect(a.state.lots, hasLength(2));

    final lait = a.state.lots.firstWhere((l) => l.name == 'Lait');
    await a.useSome(lait.id, 0.25);
    expect(a.state.outcomes.single.kind, OutcomeKind.eaten);
    expect(a.state.outcomes.single.valueCents, 30);
  });

  test(
    'un ticket chiffré devient un achat, sans les lignes sans prix',
    () async {
      final a = await fresh();
      final p = await a.recordTicket([
        const LotDraft(name: 'Tomates', priceCents: 249),
        const LotDraft(name: 'Lait', quantity: 2, unit: 'L', priceCents: 230),
        const LotDraft(name: 'Pain'),
      ], store: 'Marché');
      expect(p!.totalCents, 479);
      expect(p.lines.map((l) => l.name), ['Tomates', 'Lait']);
      expect(a.state.purchases.single.store, 'Marché');
      expect(await a.recordTicket([const LotDraft(name: 'Pain')]), isNull);
    },
  );

  test('le département d’un code postal', () {
    expect(departementOf('93200'), '93');
    expect(departementOf('01000'), '01');
    expect(departementOf('20090'), '2A');
    expect(departementOf('20200'), '2B');
    expect(departementOf('97411'), '974');
    expect(departementOf('98000'), isNull);
    expect(departementOf('9320'), isNull);
    expect(departementOf('00100'), isNull);
  });
}
