import 'package:alimo_capture/alimo_capture.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('consommation dictée', () {
    final l = parseUse(
      "J'ai mangé deux yaourts et une pomme, fini le lait et jeté la salade",
    );
    expect(
      [for (final x in l) (x.name, x.kind, x.quantity)],
      [
        ('yaourts', UseKind.used, 2.0),
        ('pomme', UseKind.used, 1.0),
        ('lait', UseKind.finished, null),
        ('salade', UseKind.thrown, null),
      ],
    );
  });

  test('la moitié, et un verbe sans aliment est ignoré', () {
    final l = parseUse('utilisé la moitié du beurre. donné');
    expect(l.single.name, 'beurre');
    expect(l.single.quantity, 0.5);
  });
}
