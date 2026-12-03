import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DLC sur la même ligne', () {
    final r = readLabel('À consommer jusqu’au 12/12/2026\nL2345B');
    expect(r.best!.date, DateTime(2026, 12, 12));
    expect(r.dateKind, DateKind.dlc);
    expect(r.lotNumber, 'L2345B'.substring(1));
  });

  test('mention puis date à la ligne suivante', () {
    final r = readLabel('A consommer de préférence avant fin :\n03.2027');
    expect(r.best!.kind, LabelDateKind.ddm);
    expect(r.best!.date, DateTime(2027, 3, 31));
  });

  test('une date de fabrication n’est jamais retenue', () {
    final r = readLabel('Fabriqué le 01/11/2026\nDDM 01/11/2027');
    expect(r.dates, hasLength(2));
    expect(r.dates.first.kind, LabelDateKind.made);
    expect(r.best!.date, DateTime(2027, 11));
    final only = readLabel('Emballé le 02.12.26');
    expect(only.best, isNull);
  });

  test('date sans mention : proposée à confirmer, seulement si seule', () {
    expect(readLabel('15/12/26').best!.kind, LabelDateKind.unknown);
    expect(readLabel('15/12/26 20/12/26').best, isNull);
  });

  test('mois en lettres et numéro de lot', () {
    final r = readLabel('BEST BEFORE 14 DEC 2026\nLOT: A123-45');
    expect(r.best!.date, DateTime(2026, 12, 14));
    expect(r.dateKind, DateKind.ddm);
    expect(r.lotNumber, 'A123-45');
  });

  test('dates impossibles ignorées', () {
    expect(readLabel('DLC 31/02/2026').dates, isEmpty);
  });
}
