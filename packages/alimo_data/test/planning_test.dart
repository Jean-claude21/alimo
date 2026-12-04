import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2026, 12, 4);

  Future<FoodAction> fresh() async {
    final a = FoodAction(MemoryHouseholdStore(), clock: () => day);
    await a.init();
    return a;
  }

  test('créneaux : midi avant soir, un repas se remplace', () async {
    final a = await fresh();
    await a.planMeal('s', 'gratin', day, 2);
    await a.planMeal('m', 'omelette', day, 1, slot: 'midi');
    expect(a.state.plan.map((p) => p.id), ['m', 's']);
    await a.planMeal('s', 'mafe', day, 4);
    expect(a.state.plan, hasLength(2));
    expect(a.state.plan.last.recipeId, 'mafe');
    final back = Household.fromJson(a.state.toJson());
    expect(back.plan.first.slot, 'midi');
  });

  test('les besoins du planning vont dans la liste, sans doublon', () async {
    final a = await fresh();
    await a.saveShoppingItem(
      const ShoppingItem(id: 'x', name: 'Œufs', quantity: 2, unit: 'pièces'),
    );
    final needs = [
      PlanNeed('Œufs', 6, 'pièces', NeedLevel.essential, const ['Gratin'], day),
      PlanNeed('Lait', 500, 'mL', NeedLevel.recommended, const ['Gratin'], day),
    ];
    expect(await a.addPlanNeeds(needs), 2);
    final oeufs = a.state.shopping.firstWhere((s) => s.name == 'Œufs');
    expect(oeufs.quantity, 6);
    expect(oeufs.need, 'essential');
    expect(oeufs.forMeals, 'Gratin');
    expect(a.state.shopping, hasLength(2));
    expect(await a.addPlanNeeds(needs), 0);
  });

  test('adopter un plan remplace le repas du même créneau', () async {
    final a = await fresh();
    await a.planMeal('vieux', 'gratin', day, 2);
    await a.planMeal('midi', 'omelette', day, 2, slot: 'midi');
    await a.adoptPlan([
      PlannedMeal(id: 'n', recipeId: 'mafe', day: day, servings: 3),
    ]);
    expect(a.state.plan.map((p) => p.id), ['midi', 'n']);
  });
}
