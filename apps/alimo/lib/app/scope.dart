import 'dart:convert';

import 'package:alimo/ui/care.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Contenu éditorial Alimo (recettes et techniques en français).
class Content {
  const new(this.recipes, this.techniques);

  static Future<Content> load() async {
    final r = jsonDecode(
      await rootBundle.loadString('assets/content/recipes.json'),
    ) as List;
    final t = jsonDecode(
      await rootBundle.loadString('assets/content/techniques.json'),
    ) as List;
    return Content(
      [for (final e in r) Recipe.fromJson((e as Map).cast<String, Object?>())],
      [
        for (final e in t)
          Technique.fromJson((e as Map).cast<String, Object?>()),
      ],
    );
  }

  final List<Recipe> recipes;
  final List<Technique> techniques;

  Recipe? recipe(String id) => recipes.where((r) => r.id == id).firstOrNull;
  Technique? technique(String id) =>
      techniques.where((t) => t.id == id).firstOrNull;
}

Future<FoodTable>? _foods;
Future<CareGuide>? _guide;

/// Registre de conservation (spec 006).
Future<CareGuide> loadCareGuide() => _guide ??= rootBundle
    .loadString('assets/content/conservation.json')
    .then(CareGuide.parse);

/// Table Ciqual, chargée au premier besoin (environ 400 Ko).
Future<FoodTable> loadFoods() => _foods ??= rootBundle
    .loadString('assets/content/ciqual.json')
    .then(FoodTable.parse);

/// Accès aux services depuis n'importe quel écran.
class AppScope extends InheritedNotifier<FoodAction> {
  const new({
    required FoodAction action,
    required this.content,
    required this.catalog,
    required this.recalls,
    required this.account,
    required super.child,
    super.key,
  }) : super(notifier: action);

  final AccountService account;
  final Content content;
  final ProductCatalog catalog;
  final RecallService recalls;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  FoodAction get action => notifier!;
  Household get state => notifier!.state;
  DateTime get now => notifier!.now;

  List<RecipeFit> get ranked => rankRecipes(content.recipes, state.lots, now);
  List<Lot> get soon =>
      useSoon(state.lots, now, daysBefore: state.alerts.daysBefore);
}

// --- Formats ---------------------------------------------------------------

final _day = DateFormat('dd/MM/yyyy', 'fr_FR');
final _short = DateFormat('EEE d MMM', 'fr_FR');
final _euro = NumberFormat.currency(locale: 'fr_FR', symbol: '€');
final _num = NumberFormat('#,##0.##', 'fr_FR');

String fmtDate(DateTime? d) => d == null ? 'Non renseignée' : _day.format(d);
String fmtShort(DateTime d) => _short.format(d);
String fmtEuro(int cents) => _euro.format(cents / 100);
String fmtQty(double q, String unit) {
  final one = q <= 1 && unit.endsWith('s') && unit.length > 2;
  return '${_num.format(q)} ${one ? unit.substring(0, unit.length - 1) : unit}';
}

int? parseCents(String text) {
  final v = double.tryParse(
    text.replaceAll('€', '').replaceAll(',', '.').trim(),
  );
  return v == null ? null : (v * 100).round();
}

double? parseQty(String text) =>
    double.tryParse(text.replaceAll(',', '.').trim());

String lotSubtitle(Lot l, DateTime now) => [
  fmtQty(l.quantity, l.unit),
  if (deadlineShort(l) case final d when d.isNotEmpty) d,
  if (l.spot.isNotEmpty) l.spot else l.zone.label,
].join(' · ');
