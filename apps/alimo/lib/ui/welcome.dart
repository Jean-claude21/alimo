import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

/// Planche 01.1 · Bienvenue.
class WelcomeView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final action = AppScope.of(context).action;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'alimo.',
                style: AlimoText.group.copyWith(color: AlimoColors.forest),
              ),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Image.asset(
                      'assets/images/alimo-clair-personnage.png',
                      height: 330,
                      fit: BoxFit.contain,
                      semanticLabel: 'Une personne avec un sac de courses',
                    ),
                  ],
                ),
              ),
              Text('Cuisine avec ce que tu as.', style: AlimoText.welcome),
              const SizedBox(height: 13),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 318),
                child: Text(
                  'Alimo retient ce qu’il y a chez toi, te propose quoi cuisiner ce soir et garde la trace des restes.',
                  style: AlimoText.subtitle.copyWith(fontSize: 15, height: 1.5),
                ),
              ),
              const SizedBox(height: 17),
              PrimaryButton('Commencer', onPressed: action.start),
              const SizedBox(height: 4),
              Center(
                child: QuietLink(
                  'J’ai déjà un compte',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AccountView(signIn: true),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
