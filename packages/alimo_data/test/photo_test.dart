import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la photo suit le lot : ajout, JSON, changement', () async {
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4),
    );
    await a.init();
    await a.addLots([
      const LotDraft(
        name: 'Yaourt saveur abricot',
        gtin: '3033490004743',
        photo: 'https://images.example/yaourt.jpg',
      ),
      const LotDraft(name: 'Tomates'),
    ]);
    final y = a.state.lots.first;
    expect(y.photo, 'https://images.example/yaourt.jpg');
    expect(Lot.fromJson(y.toJson()).photo, y.photo);
    expect(a.state.lots.last.toJson().containsKey('photo'), isFalse);
    await a.setLotPhoto(y.id, 'data:image/jpeg;base64,AAAA');
    expect(a.lot(y.id)!.photo, 'data:image/jpeg;base64,AAAA');
  });
}
