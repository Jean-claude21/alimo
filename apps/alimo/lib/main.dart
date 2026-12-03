import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/welcome.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  final action = FoodAction(PrefsHouseholdStore());
  final content = await Content.load();
  action
    ..guide = await loadCareGuide()
    ..rules = await loadConstraintRules();
  await action.init();
  await action.applyCareToAll();
  final account = AccountService(action, apiUrl: apiUrl());
  await account.init();
  runApp(
    AlimoApp(
      action: action,
      account: account,
      content: content,
      catalog: ProductCatalog(),
      recalls: RecallService(),
    ),
  );
}

/// Adresse de l'API : `--dart-define=ALIMO_API_URL=…`, sinon la même origine
/// sur le web (l'API sert l'app), sinon le staging.
String apiUrl() {
  const defined = String.fromEnvironment('ALIMO_API_URL');
  if (defined.isNotEmpty) return defined;
  if (kIsWeb) return Uri.base.origin;
  return 'https://alimo-staging.kete.digital';
}

/// L'application Alimo.
class AlimoApp extends StatelessWidget {
  const new({
    required this.action,
    required this.account,
    required this.content,
    required this.catalog,
    required this.recalls,
    super.key,
  });

  final FoodAction action;
  final AccountService account;
  final Content content;
  final ProductCatalog catalog;
  final RecallService recalls;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      action: action,
      account: account,
      content: content,
      catalog: catalog,
      recalls: recalls,
      child: MaterialApp(
        title: 'Alimo',
        debugShowCheckedModeBanner: false,
        theme: alimoTheme(),
        locale: const Locale('fr', 'FR'),
        supportedLocales: const [Locale('fr', 'FR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MobileFrame(child: child!),
        home: ListenableBuilder(
          listenable: action,
          builder: (context, _) =>
              action.state.started ? const Shell() : const WelcomeView(),
        ),
      ),
    );
  }
}
