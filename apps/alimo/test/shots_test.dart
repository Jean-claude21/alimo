// Captures d'écran de vérification visuelle (hors CI) :
//   ALIMO_FONTS=<dossier des TTF Manrope> fvm flutter test test/shots_test.dart --update-goldens
@Tags(['shots'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/balance.dart';
import 'package:alimo/ui/calendar.dart';
import 'package:alimo/ui/companion.dart';
import 'package:alimo/ui/connect_ai.dart';
import 'package:alimo/ui/equipment.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/magic_budget.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/my_recipes.dart';
import 'package:alimo/ui/planning.dart';
import 'package:alimo/ui/preparation.dart';
import 'package:alimo/ui/prices.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo/ui/shopping.dart';
import 'package:alimo/ui/today.dart';
import 'package:alimo/ui/use.dart';
import 'package:alimo/ui/zone_prices.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _fonts(String dir) async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final icons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (flutterRoot != null && icons.existsSync()) {
    await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
        .load();
  }
  for (final w in [400, 500, 600, 700, 800]) {
    final bytes = File('$dir/manrope-$w.ttf').readAsBytesSync();
    final names = [
      'Manrope_$w',
      if (w == 400) 'Manrope_regular',
      if (w == 400) 'Manrope',
    ];
    for (final n in names) {
      await (FontLoader(
        n,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  final dir = Platform.environment['ALIMO_FONTS'];
  testWidgets('détail du lot', (tester) async {
    if (dir == null) return;
    await _fonts(dir);
    await initializeDateFormatting('fr_FR');
    final guide = CareGuide.parse(
      File('assets/content/conservation.json').readAsStringSync(),
    );
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4),
    )..guide = guide;
    await a.init();
    await a.addLots([
      LotDraft(
        name: 'Crème fraîche épaisse',
        dateKind: DateKind.dlc,
        expiry: DateTime(2026, 12, 20),
        spot: 'Étagère du milieu',
      ),
      const LotDraft(name: 'Bananes', quantity: 5, zone: Zone.placard),
      LotDraft(
        name: 'Steak haché',
        quantity: 2,
        dateKind: DateKind.dlc,
        expiry: DateTime(2026, 11, 28),
      ),
      const LotDraft(name: 'Pain de campagne'),
    ]);
    final ids = [for (final l in a.state.lots) l.id];
    await a.logLotEvent(ids[0], LotEventType.ouverture, DateTime(2026, 12, 3));
    await a.logLotEvent(
      ids[2],
      LotEventType.congelation,
      DateTime(2026, 11, 26),
    );
    await a.logLotEvent(
      ids[2],
      LotEventType.decongelation,
      DateTime(2026, 12, 4),
    );

    tester.view.physicalSize = const Size(390 * 2, 2300 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    for (final (i, name) in [
      (0, 'creme'),
      (1, 'banane'),
      (2, 'steak'),
      (3, 'pain'),
    ]) {
      await tester.pumpWidget(
        AppScope(
          action: a,
          account: AccountService(a, apiUrl: 'http://localhost'),
          content: const Content([], []),
          catalog: ProductCatalog(),
          recalls: RecallService(),
          child: MaterialApp(
            theme: alimoTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: LotDetailView(lotId: ids[i]),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await expectLater(
        find.byType(LotDetailView),
        matchesGoldenFile('shots/$name.png'),
      );
    }
  });

  testWidgets('profils alimentaires', (tester) async {
    if (dir == null) return;
    await _fonts(dir);
    await initializeDateFormatting('fr_FR');
    final rules = ConstraintRules.fromJson(
      (jsonDecode(
        File('assets/content/contraintes.json').readAsStringSync(),
      ) as Map).cast<String, Object?>(),
    );
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4),
    )..rules = rules;
    await a.init();
    await a.addMember('Léa');
    final me = a.state.members.first.id;
    final lea = a.state.members.last.id;
    await a.saveProfile(
      me,
      const FoodProfile(diets: {'halal'}, avoid: ['coriandre'], reviewed: true),
    );
    await a.saveProfile(
      lea,
      FoodProfile(
        allergies: const {'oeufs', 'fruits-a-coque'},
        consentAt: DateTime(2026, 12, 4),
        reviewed: true,
      ),
    );
    await a.addLots([
      const LotDraft(
        name: 'Biscuits sablés',
        unit: 'paquets',
        zone: Zone.placard,
        allergens: ['gluten', 'lait'],
        traces: ['fruits-a-coque'],
      ),
    ]);
    final content = await Content.load();
    tester.view.physicalSize = const Size(390 * 2, 1700 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final omelette = content.recipes.firstWhere(
      (r) => r.ingredients.any((i) => i.name.toLowerCase().contains('œuf')),
    );
    for (final (name, home) in <(String, Widget)>[
      ('profil-lea', FoodProfileView(memberId: lea)),
      ('profil-moi', FoodProfileView(memberId: me)),
      ('lot-biscuits', LotDetailView(lotId: a.state.lots.single.id)),
      ('recette-oeufs', RecipeView(recipe: omelette)),
      ('decouvrir', const RecipesView()),
    ]) {
      await tester.pumpWidget(
        AppScope(
          action: a,
          account: AccountService(a, apiUrl: 'http://localhost'),
          content: content,
          catalog: ProductCatalog(),
          recalls: RecallService(),
          child: MaterialApp(
            theme: alimoTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: home,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await expectLater(
        find.byType(home.runtimeType),
        matchesGoldenFile('shots/$name.png'),
      );
    }
  });

  testWidgets('navigation et images', (tester) async {
    if (dir == null) return;
    await _fonts(dir);
    await initializeDateFormatting('fr_FR');
    final guide = CareGuide.parse(
      File('assets/content/conservation.json').readAsStringSync(),
    );
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4, 19),
    )..guide = guide;
    await a.init();
    await a.addLots([
      LotDraft(
        name: 'Lait demi-écrémé',
        unit: 'L',
        dateKind: DateKind.dlc,
        expiry: DateTime(2026, 12, 6),
      ),
      const LotDraft(name: 'Yaourts nature', quantity: 4, unit: 'pots'),
      const LotDraft(name: 'Tomates', quantity: 6, zone: Zone.placard),
      const LotDraft(name: 'Œufs', quantity: 6),
      LotDraft(
        name: 'Steak haché',
        quantity: 2,
        dateKind: DateKind.dlc,
        expiry: DateTime(2026, 12, 5),
      ),
      const LotDraft(
        name: 'Pâtes',
        quantity: 500,
        unit: 'g',
        zone: Zone.placard,
      ),
      const LotDraft(name: 'Beurre', quantity: 250, unit: 'g'),
      const LotDraft(name: 'Pain de campagne', zone: Zone.placard),
    ]);
    final content = await Content.load();
    tester.view.physicalSize = const Size(390 * 2, 1300 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    for (final (name, home) in <(String, Widget)>[
      ('aujourdhui', const TodayView()),
      ('loupe', const SearchView()),
      ('loupe-lait', const SearchView()),
      ('cuisine', const KitchenView()),
      ('utilise', const UseView()),
      ('repas', const MealsMenuView()),
      ('conseils', const TechniquesView()),
      ('recettes-avec', const RecipesView(mode: RecipeMode.have)),
      ('recettes-achats', const RecipesView(mode: RecipeMode.few)),
      (
        'recette-quiche',
        RecipeView(
          recipe: content.recipes.firstWhere((r) => r.id == 'quiche-lorraine'),
        ),
      ),
      (
        'lot-steak',
        LotDetailView(
          lotId: a.state.lots.firstWhere((l) => l.name == 'Steak haché').id,
        ),
      ),
      (
        'recette-reste',
        RecipeView(
          recipe: content.recipes.firstWhere((r) => r.id == 'omelette-herbes'),
        ),
      ),
    ]) {
      await tester.pumpWidget(
        AppScope(
          action: a,
          account: AccountService(a, apiUrl: 'http://localhost'),
          content: content,
          catalog: ProductCatalog(),
          recalls: RecallService(),
          child: MaterialApp(
            theme: alimoTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: home,
          ),
        ),
      );
      if (name == 'loupe-lait') {
        await tester.enterText(find.byType(TextField), 'lait');
      }
      if (name == 'utilise') {
        await tester.enterText(
          find.byType(TextField),
          "J'ai fini le lait, mangé deux yaourts et jeté le pain",
        );
      }
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await expectLater(
        find.byType(home.runtimeType),
        matchesGoldenFile('shots/$name.png'),
      );
    }
  });

  testWidgets('achats et budget', (tester) async {
    if (dir == null) return;
    await _fonts(dir);
    await initializeDateFormatting('fr_FR');
    var day = DateTime(2026, 11, 28);
    final a = FoodAction(MemoryHouseholdStore(), clock: () => day)
      ..guide = CareGuide.parse(
        File('assets/content/conservation.json').readAsStringSync(),
      );
    await a.init();
    Future<void> buy(
      List<(String, double, String, int)> items, {
      String store = 'Marché de quartier',
    }) async {
      for (final (n, q, u, _) in items) {
        await a.saveShoppingItem(
          ShoppingItem(id: n, name: n, quantity: q, unit: u, checked: true),
        );
      }
      final drafts = await a.recordPurchase(
        items.fold(0, (s, i) => s + i.$4) - 40,
        prices: {for (final (n, _, _, c) in items) n: c},
        store: store,
      );
      await a.addLots(drafts);
    }

    await buy([
      ('Œufs', 6, 'pièces', 240),
      ('Beurre', 250, 'g', 265),
      ('Salade', 1, 'pièces', 150),
      ('Lait', 1, 'L', 119),
    ]);
    day = DateTime(2026, 12, 3);
    await buy([
      ('Pâtes', 500, 'g', 99),
      ('Tomates', 1, 'kg', 349),
      ('Riz', 1, 'kg', 210),
    ]);
    await buy([
      ('Lait', 1, 'L', 99),
      ('Œufs', 6, 'pièces', 220),
    ], store: 'Lidl');
    final salade = a.state.lots.firstWhere((l) => l.name == 'Salade');
    await a.logLotEvent(salade.id, LotEventType.perte, a.now);
    final lait = a.state.lots.firstWhere((l) => l.name == 'Lait');
    await a.useSome(lait.id, 0.5);
    await a.saveShoppingItem(
      const ShoppingItem(id: 'x', name: 'Œufs', quantity: 6, unit: 'pièces'),
    );
    await a.saveShoppingItem(
      const ShoppingItem(
        id: 'y',
        name: 'Fromage râpé',
        quantity: 1,
        unit: 'sachet',
      ),
    );
    final content = await Content.load();
    await a.planMeal(null, 'pates-tomates', day, 2, slot: 'midi');
    await a.planMeal(null, 'gratin-pates', day.add(const Duration(days: 1)), 2);
    await a.planMeal(null, 'mafe', day.add(const Duration(days: 4)), 4);
    await a.setEquipment({'plaques', 'micro-ondes'});
    tester.view.physicalSize = const Size(390 * 2, 2400 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    for (final (name, home) in <(String, Widget)>[
      ('courses', const ShoppingView()),
      ('budget', const BudgetView()),
      ('prix', const PricesView()),
      ('semaine', const PlanningView()),
      ('calendrier', const CalendarView()),
      ('equipement', const EquipmentView()),
      ('prix-zone', const ZonePricesView()),
      ('connecter-ia', const ConnectAiView()),
      ('magic-budget', const MagicBudgetView()),
      ('prix-detail', const PriceDetailView(name: 'Lait')),
      ('achat', PurchaseView(purchase: a.state.purchases.first)),
      (
        'recette-cout',
        RecipeView(
          recipe: content.recipes.firstWhere((r) => r.id == 'omelette-herbes'),
        ),
      ),
    ]) {
      await tester.pumpWidget(
        AppScope(
          action: a,
          account: AccountService(a, apiUrl: 'http://localhost'),
          content: content,
          catalog: ProductCatalog(),
          recalls: RecallService(),
          child: MaterialApp(
            theme: alimoTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: home,
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await expectLater(
        find.byType(home.runtimeType),
        matchesGoldenFile('shots/$name.png'),
      );
    }
    // Connecter mon IA, compte connecté (serveur simulé).
    SharedPreferences.setMockInitialValues({
      'alimo.account.session': 's',
      'alimo.account.user': jsonEncode({'id': 'u', 'name': 'Awa'}),
    });
    final signed = AccountService(
      a,
      apiUrl: 'https://alimo-staging.kete.digital',
      client: MockClient((req) async {
        final body = switch (req.url.path) {
          '/v1/auth/token' => {'token': 'x.e30.y'},
          '/v1/me/tokens' => {
            'tokens': [
              {
                'id': 't1',
                'name': 'Claude Code',
                'prefix': 'alimo_k3Fq',
                'write': true,
                'createdAt': '2026-12-01T10:00:00Z',
                'lastUsedAt': '2026-12-03T19:12:00Z',
              },
              {
                'id': 't2',
                'name': 'Cursor',
                'prefix': 'alimo_Zp8w',
                'write': false,
                'createdAt': '2026-12-02T10:00:00Z',
              },
            ],
          },
          _ => null,
        };
        return http.Response(
          jsonEncode(body ?? {'error': 'not_found'}),
          body == null ? 404 : 200,
        );
      }),
    );
    await tester.runAsync(signed.init);
    await tester.pumpWidget(
      AppScope(
        action: a,
        account: signed,
        content: content,
        catalog: ProductCatalog(),
        recalls: RecallService(),
        child: MaterialApp(
          theme: alimoTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('fr', 'FR'),
          supportedLocales: const [Locale('fr', 'FR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const ConnectAiView(),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(
      find.byType(ConnectAiView),
      matchesGoldenFile('shots/connecter-ia-compte.png'),
    );

    // Le compagnon : une question, sa réponse.
    await tester.pumpWidget(
      AppScope(
        action: a,
        account: AccountService(a, apiUrl: 'http://localhost'),
        content: content,
        catalog: ProductCatalog(),
        recalls: RecallService(),
        child: MaterialApp(
          theme: alimoTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('fr', 'FR'),
          supportedLocales: const [Locale('fr', 'FR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const CompanionView(),
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Le lait est encore bon ?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.tap(find.text('Qu’est-ce qui doit partir ?'));
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(
      find.byType(CompanionView),
      matchesGoldenFile('shots/compagnon.png'),
    );
  });

  testWidgets('recettes du foyer', (tester) async {
    if (dir == null) return;
    await _fonts(dir);
    await initializeDateFormatting('fr_FR');
    final a = FoodAction(
      MemoryHouseholdStore(),
      clock: () => DateTime(2026, 12, 4),
    );
    await a.init();
    final photo = base64Encode(
      File('assets/images/recipes/accras-niebe.jpg').readAsBytesSync(),
    );
    final mine = parseRecipeText('''
Accras de tata Awa
Pour 6 personnes
Ingrédients
- 500 g de haricots niébé
- 1 oignon
- 1 piment (facultatif)
- Sel
Préparation
1. Fais tremper les haricots une nuit, retire les peaux.
2. Mixe avec l’oignon et le piment, fouette la pâte 3 min.
3. Fais frire des cuillerées de pâte 15 min en tout.
''', id: 'perso-1');
    await a.saveRecipe(
      Recipe.fromJson({
        ...mine.toJson(),
        'image': 'data:image/jpeg;base64,$photo',
        'tags': ['monde', 'petit budget'],
        'note': 'Sa version, plus croustillante : la pâte bien fouettée.',
        'personal': true,
      }),
    );
    final content = await Content.load();
    tester.view.physicalSize = const Size(390 * 2, 1800 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    Future<void> shot(String name, Widget home, {String? type}) async {
      await tester.pumpWidget(
        AppScope(
          action: a,
          account: AccountService(a, apiUrl: 'http://localhost'),
          content: content,
          catalog: ProductCatalog(),
          recalls: RecallService(),
          child: MaterialApp(
            theme: alimoTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('fr', 'FR'),
            supportedLocales: const [Locale('fr', 'FR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: home,
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await expectLater(
        find.byType(home.runtimeType),
        matchesGoldenFile('shots/$name.png'),
      );
    }

    final r = a.state.recipes.single;
    await shot('mes-recettes', const MyRecipesView());
    await shot('recette-perso', RecipeView(recipe: r));
    await shot('recette-editeur', RecipeEditorView(recipe: r));
    await shot('recette-nouvelle', RecipeEditorView(key: UniqueKey()));
    await shot(
      'thieboudienne',
      RecipeView(recipe: content.recipe('thieboudienne')!),
    );
    // Spec 016 · préparation maison et sa filiation.
    await a.addLots([
      LotDraft(
        name: 'Tomates concassées',
        quantity: 2,
        unit: 'boîtes',
        zone: Zone.placard,
        lotNumber: 'L123',
        expiry: DateTime(2027, 6),
        priceCents: 180,
      ),
      const LotDraft(
        name: 'Beurre',
        quantity: 250,
        unit: 'g',
        allergens: ['lait'],
        priceCents: 250,
      ),
      const LotDraft(name: 'Oignon', quantity: 3),
    ]);
    final tom = a.state.lots.firstWhere((l) => l.name == 'Tomates concassées');
    await shot('preparation', PreparationView(start: tom.id));
    final prep = await a.makePreparation(
      name: 'Sauce tomate maison',
      quantity: 4,
      unit: 'portions',
      zone: Zone.frigo,
      uses: {
        tom.id: 2,
        a.state.lots.firstWhere((l) => l.name == 'Beurre').id: 30,
      },
    );
    await shot('preparation-lot', LotDetailView(lotId: prep));
    // Spec 011 · Mon équilibre.
    for (final id in ['carbonara', 'poulet-dg', 'riz-jollof', 'mafe']) {
      await a.logMeal(
        content.recipe(id)!,
        eaten: 2,
        left: 0,
        leftoversZone: Zone.frigo,
        deductStock: false,
      );
    }
    await shot('equilibre', const BalanceView());
  });
}
