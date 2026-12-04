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
  const new(
    this.recipes,
    this.techniques, {
    this.substitutions = const SubstitutionTable([]),
  });

  static Future<Content> load() async {
    final r = jsonDecode(
      await rootBundle.loadString('assets/content/recipes.json'),
    ) as List;
    final t = jsonDecode(
      await rootBundle.loadString('assets/content/techniques.json'),
    ) as List;
    final subs = jsonDecode(
      await rootBundle.loadString('assets/content/substitutions.json'),
    ) as List;
    return Content(
      [for (final e in r) Recipe.fromJson((e as Map).cast<String, Object?>())],
      [
        for (final e in t)
          Technique.fromJson((e as Map).cast<String, Object?>()),
      ],
      substitutions: SubstitutionTable.fromJson(subs),
    );
  }

  final List<Recipe> recipes;
  final List<Technique> techniques;

  /// Remplaçants d'ingrédients (spec 016).
  final SubstitutionTable substitutions;

  Recipe? recipe(String id) => recipes.where((r) => r.id == id).firstOrNull;

  /// La bibliothèque plus les recettes du foyer (spec 007), les siennes
  /// d'abord. Gardé tant que la liste du foyer ne change pas.
  Content withPersonal(List<Recipe> mine) {
    if (mine.isEmpty) return this;
    return _withMine[mine] ??= Content(
      [...mine, ...recipes.where((r) => !mine.any((m) => m.id == r.id))],
      techniques,
      substitutions: substitutions,
    );
  }

  Technique? technique(String id) =>
      techniques.where((t) => t.id == id).firstOrNull;
}

final _withMine = Expando<Content>();

Future<FoodTable>? _foods;
Future<CareGuide>? _guide;
Future<ConstraintRules>? _rules;

/// Allergènes et régimes (spec 017).
Future<ConstraintRules> loadConstraintRules() => _rules ??= rootBundle
    .loadString('assets/content/contraintes.json')
    .then(
      (s) => ConstraintRules.fromJson(
        (jsonDecode(s) as Map).cast<String, Object?>(),
      ),
    );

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
    required Content content,
    required this.catalog,
    required this.recalls,
    required this.account,
    required super.child,
    super.key,
  }) : _library = content,
       super(notifier: action);

  final AccountService account;
  final Content _library;
  final ProductCatalog catalog;

  /// Recettes et gestes : la bibliothèque d'Alimo et celles du foyer.
  Content get content => _library.withPersonal(state.recipes);
  final RecallService recalls;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  FoodAction get action => notifier!;
  Household get state => notifier!.state;
  DateTime get now => notifier!.now;

  ConstraintRules? get rules => notifier!.rules;

  /// Vérification d'une recette pour le foyer (spec 017) ; null si personne
  /// n'a rien déclaré ou sans règles.
  ConstraintCheck? checkRecipeFor(Recipe r) {
    final x = rules;
    if (x == null || state.members.every((m) => m.profile.isEmpty)) return null;
    return checkRecipe(x, r, state.members, lots: state.lots);
  }

  bool _risky(RecipeFit f) => switch (checkRecipeFor(f.recipe)?.verdict) {
    Verdict.blocked || Verdict.traces => true,
    _ => false,
  };

  /// Toutes les recettes, les plus faisables d'abord ; celles qui contiennent
  /// un allergène d'un membre passent en dernier.
  List<RecipeFit> get ranked =>
      _order(rankRecipes(content.recipes, state.lots, now));

  /// Appareils qui manquent au foyer pour une recette (spec 016).
  Set<String> missingFor(Recipe r) => missingEquipment(r, state.equipment);

  /// Faisables d'abord ; puis celles qui demandent un appareil absent ;
  /// celles à allergène d'un membre tout à la fin.
  List<RecipeFit> _order(List<RecipeFit> all) {
    final risky = all.where(_risky).toSet();
    final noTool = all
        .where((f) => !risky.contains(f) && missingFor(f.recipe).isNotEmpty)
        .toSet();
    return [
      ...all.where((f) => !risky.contains(f) && !noTool.contains(f)),
      ...noTool,
      ...risky,
    ];
  }

  /// Les recettes d'un mode (spec 007), allergènes d'un membre en dernier.
  List<RecipeFit> recipesIn(RecipeMode mode) {
    final all = recipesFor(
      mode,
      content.recipes,
      state.lots,
      now,
      meals: state.meals,
    );
    return _order(all);
  }

  /// Le carnet des prix payés par le foyer (specs 009, 018).
  PriceBook get priceBook =>
      PriceBook.from(purchases: state.purchases, lots: state.lots);

  /// Prix d'un article de courses : celui indiqué, sinon le dernier payé.
  ({int cents, bool estimated})? priceOf(ShoppingItem i) {
    if (i.priceCents case final c?) return (cents: c, estimated: false);
    final c = priceBook.lastFor(i.name)?.costOf(i.quantity, i.unit);
    return c == null ? null : (cents: c, estimated: true);
  }

  /// Ce qu'Alimo propose de lui-même : jamais une recette à allergène.
  /// Jamais une recette à allergène, ni une qui demande un appareil absent.
  List<RecipeFit> get suggested =>
      ranked.where((f) => !_risky(f) && missingFor(f.recipe).isEmpty).toList();
  List<Lot> get soon =>
      useSoon(state.lots, now, daysBefore: state.alerts.daysBefore);
}

// --- Formats ---------------------------------------------------------------

final _day = DateFormat('dd/MM/yyyy', 'fr_FR');
final _short = DateFormat('EEE d MMM', 'fr_FR');
final _euro = NumberFormat.currency(locale: 'fr_FR', symbol: '€');
final _num = NumberFormat('#,##0.##', 'fr_FR');

/// « décembre »
String fmtMonth(DateTime d) => DateFormat('MMMM', 'fr_FR').format(d);

String fmtDate(DateTime? d) => d == null ? 'Non renseignée' : _day.format(d);
String fmtShort(DateTime d) => _short.format(d);
String fmtEuro(int cents) => _euro.format(cents / 100);
String fmtQty(double q, String unit) {
  if (unit == 'au goût') return unit;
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
