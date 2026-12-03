// Captures d'écran de vérification visuelle (hors CI) :
//   ALIMO_FONTS=<dossier des TTF Manrope> fvm flutter test test/shots_test.dart --update-goldens
@Tags(['shots'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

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
      ('decouvrir', const DiscoverView()),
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
}
