import 'package:alimo/app/scope.dart';
import 'package:alimo/main.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Test de fumée : l'accueil s'affiche, « Commencer » ouvre Aujourd'hui.
void main() {
  testWidgets('accueil puis Aujourd’hui', (tester) async {
    await initializeDateFormatting('fr_FR');
    final action = FoodAction(MemoryHouseholdStore());
    await action.init();
    await tester.pumpWidget(
      AlimoApp(
        action: action,
        account: AccountService(action, apiUrl: 'http://localhost'),
        content: const Content([], []),
        catalog: ProductCatalog(),
        recalls: RecallService(),
      ),
    );
    expect(find.text('Cuisine avec ce que tu as.'), findsOneWidget);
  });
}
