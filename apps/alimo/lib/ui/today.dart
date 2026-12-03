import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/companion.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/household.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

/// Planche 01.3 · Aujourd'hui.
class TodayView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    // Une proposition n'a de sens que si elle utilise au moins un aliment
    // présent : sinon on invite à ajouter des courses.
    final best = scope.suggested
        .where((f) => f.available.isNotEmpty)
        .firstOrNull;
    final soon = scope.soon;
    final hasStock = scope.state.lots.isNotEmpty;
    final hour = scope.now.hour;
    final title = hour < 11
        ? 'Bonjour, on prévoit quoi ?'
        : hour < 15
        ? 'Ce midi, on cuisine.'
        : 'Ce soir, on cuisine.';

    return AlimoScreen(
      header: "Aujourd'hui",
      title: title,
      showBack: false,
      trailing: RoundIconButton(
        icon: Icons.person_outline,
        label: 'Profil',
        onTap: () => push<void>(context, const ProfileView()),
      ),
      bottomBar: const AlimoTabBar(),
      children: [
        if (soon.any((l) => dateStatus(l, scope.now) == DateStatus.expired))
          RowList(
            children: [
              AlimoRow(
                tone: RowTone.alert,
                leading: const RowMark(Icons.schedule, peach: true),
                title: 'Date dépassée',
                subtitle: soon
                    .where(
                      (l) => dateStatus(l, scope.now) == DateStatus.expired,
                    )
                    .map((l) => l.name)
                    .join(', '),
                onTap: () => push<void>(context, const AlertsView()),
              ),
            ],
          ),
        if (profilesToAsk(scope.state) && scope.rules != null) ...[
          const SizedBox(height: 8),
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.no_food_outlined),
                title: 'Des allergies dans le foyer ?',
                subtitle:
                    'Alimo signalera les recettes et les produits à éviter',
                onTap: () => push<void>(
                  context,
                  scope.state.members.length > 1
                      ? const HouseholdView()
                      : FoodProfileView(memberId: scope.state.members.first.id),
                ),
              ),
            ],
          ),
        ],
        if (best != null) ...[
          const SizedBox(height: 8),
          RecipeCard(
            title: best.recipe.title,
            image: best.recipe.image,
            caption: best.feasible
                ? '${best.recipe.minutes} min · avec ce que tu as'
                : '${best.recipe.minutes} min · ${best.missing.length} ingrédient${best.missing.length > 1 ? 's' : ''} à compléter',
            onTap: () => push<void>(context, RecipeView(recipe: best.recipe)),
          ),
          PrimaryButton(
            'Cuisiner',
            onPressed: () => push<void>(context, CookView(recipe: best.recipe)),
          ),
          if (best.available.isNotEmpty) ...[
            const GroupTitle('Ingrédients disponibles'),
            Text(
              best.available.map((i) => i.name).join(' · '),
              style: AlimoText.small,
            ),
          ],
        ] else ...[
          Note(
            hasStock
                ? 'Aucune recette de la bibliothèque n’utilise encore ce que tu as. Ajoute tes courses pour avoir des idées.'
                : 'Ta cuisine est vide pour l’instant. Ajoute tes courses : Alimo te proposera quoi cuisiner avec.',
          ),
          PrimaryButton(
            'Ajouter des courses',
            icon: Icons.add,
            onPressed: () => push<void>(context, const CaptureView()),
          ),
        ],
        const SizedBox(height: 12),
        ActionPair(
          _Tile(
            icon: Icons.qr_code_scanner,
            label: 'Scanner',
            onTap: () => push<void>(context, const CaptureView()),
          ),
          _Tile(
            icon: Icons.kitchen_outlined,
            label: 'Ma cuisine',
            onTap: () => goTab(context, 1),
          ),
        ),
        if (soon.isNotEmpty) ...[
          const GroupTitle('À utiliser bientôt'),
          RowList(
            children: [
              for (final l in soon.take(4))
                AlimoRow(
                  tone: RowTone.alert,
                  leading: const RowMark(Icons.schedule, peach: true),
                  title: l.name,
                  subtitle: lotSubtitle(l, scope.now),
                  onTap: () => push<void>(context, LotDetailView(lotId: l.id)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const new({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AlimoRadius.list),
      side: const BorderSide(color: AlimoColors.line),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AlimoRadius.list),
      child: SizedBox(
        height: 68,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RowMark(icon),
            const SizedBox(width: 8),
            Text(label, style: AlimoText.rowTitle),
          ],
        ),
      ),
    ),
  );
}

/// Planche 01.4 · Profil.
class ProfileView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    final account = scope.account;
    return AlimoScreen(
      header: 'Profil',
      title: 'Profil',
      subtitle:
          '${s.members.length} membre${s.members.length > 1 ? 's' : ''} dans ton foyer.',
      children: [
        RowList(
          children: [
            ListenableBuilder(
              listenable: account,
              builder: (context, _) => AlimoRow(
                leading: const RowMark(Icons.person_outline),
                title: account.signedIn ? 'Mon compte' : 'Créer un compte',
                subtitle: account.signedIn
                    ? (account.user!.email ?? 'Connecté')
                    : 'Sauvegarder et partager ton foyer',
                onTap: () => push<void>(context, const AccountView()),
              ),
            ),
            AlimoRow(
              leading: const RowMark(Icons.group_outlined),
              title: 'Mon foyer',
              subtitle: 'Membres et espaces partagés',
              onTap: () => push<void>(context, const HouseholdView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.notifications_none),
              title: 'Alertes et rappels',
              subtitle: 'Dates, rappels personnels, RappelConso',
              onTap: () => push<void>(context, const AlertsView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.chat_bubble_outline),
              title: 'Demander à Alimo',
              subtitle: 'Une idée de repas avec ton stock',
              onTap: () => push<void>(context, const CompanionView()),
            ),
          ],
        ),
      ],
    );
  }
}
