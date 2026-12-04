import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:test/test.dart';

void main() {
  test('échéances, rappels, repas et achats au bon jour', () {
    final d = DateTime(2026, 12, 4);
    final h = Household(
      lots: [
        Lot(
          id: 'yaourt',
          name: 'Yaourts',
          quantity: 4,
          unit: 'pots',
          zone: Zone.frigo,
          added: d,
          lastSeen: d,
          dateKind: DateKind.dlc,
          expiry: DateTime(2026, 12, 6),
          events: [
            LotEvent(
              type: LotEventType.achat,
              date: d,
              note: 'Pour le goûter',
              reminder: DateTime(2026, 12, 5),
            ),
          ],
        ),
        Lot(
          id: 'pates',
          name: 'Pâtes',
          quantity: 500,
          unit: 'g',
          zone: Zone.placard,
          added: d,
          lastSeen: d,
          dateKind: DateKind.ddm,
          expiry: DateTime(2027, 6),
        ),
      ],
      plan: [
        PlannedMeal(
          id: 'p',
          recipeId: 'mafe',
          day: DateTime(2026, 12, 6),
          servings: 4,
        ),
      ],
      purchases: [
        Purchase(
          id: 'a',
          date: d,
          totalCents: 1200,
          items: const ['Yaourts'],
          store: 'Lidl',
        ),
      ],
    );
    final items = calendarItems(
      h,
      from: DateTime(2026, 12),
      to: DateTime(2026, 12, 31),
      recipeTitle: (id) => id == 'mafe' ? 'Mafé de bœuf' : null,
    );
    expect(items.map((i) => (i.day.day, i.kind)), [
      (4, CalendarKind.purchase),
      (5, CalendarKind.reminder),
      (6, CalendarKind.deadline),
      (6, CalendarKind.planned),
    ]);
    expect(items[2].safety, isTrue);
    expect(items[2].detail, contains('DLC'));
    expect(items[3].title, 'Mafé de bœuf');
    expect(items.first.title, 'Courses · Lidl');
  });
}
