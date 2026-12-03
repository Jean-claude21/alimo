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
import 'package:alimo/ui/search.dart';
import 'package:alimo/ui/visuals.dart';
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
    final s = scope.state;
    final hasStock = s.lots.isNotEmpty;
    final hour = scope.now.hour;
    final title = hour < 11
        ? 'Bonjour, on prévoit quoi ?'
        : hour < 15
        ? 'Ce midi, on cuisine.'
        : 'Ce soir, on cuisine.';
    final expired = soon
        .where((l) => dateStatus(l, scope.now) == DateStatus.expired)
        .toList();

    return AlimoScreen(
      header: "Aujourd'hui",
      title: title,
      subtitle: best != null
          ? 'Une idée ${hour < 15 ? 'de repas' : 'de dîner'} avec ce que tu as déjà.'
          : null,
      showBack: false,
      trailing: RoundIconButton(
        icon: Icons.person_outline,
        label: 'Profil',
        onTap: () => push<void>(context, const ProfileView()),
      ),
      bottomBar: const AlimoTabBar(),
      children: [
        const SearchField(),
        const SizedBox(height: 10),
        if (expired.isNotEmpty) ...[
          RowList(
            children: [
              AlimoRow(
                tone: RowTone.alert,
                leading: FoodThumb.lot(expired.first),
                title: expired.length > 1
                    ? '${expired.length} dates dépassées'
                    : 'Date dépassée',
                subtitle: expired.map((l) => l.name).join(', '),
                onTap: () => expired.length == 1
                    ? push<void>(
                        context,
                        LotDetailView(lotId: expired.first.id),
                      )
                    : push<void>(context, const AlertsView()),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (profilesToAsk(s) && scope.rules != null) ...[
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.no_food_outlined),
                title: 'Des allergies dans le foyer ?',
                subtitle:
                    'Alimo signalera les recettes et les produits à éviter',
                onTap: () => push<void>(
                  context,
                  s.members.length > 1
                      ? const HouseholdView()
                      : FoodProfileView(memberId: s.members.first.id),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (best != null)
          TonightCard(fit: best)
        else ...[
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
        const SizedBox(height: 10),
        SizedBox(
          height: 128,
          child: Row(
            children: [
              Expanded(
                child: PhotoTile(
                  'Ajouter',
                  'assets/images/groceries.jpg',
                  () => push<void>(context, const CaptureView()),
                  caption: 'Scanner, photo, ticket',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PhotoTile(
                  'Ma cuisine',
                  'assets/images/foods/legumes-frigo.jpg',
                  () => goTab(context, 1),
                  caption: hasStock
                      ? '${s.lots.length} aliment${s.lots.length > 1 ? 's' : ''}'
                      : 'Vide pour l’instant',
                ),
              ),
            ],
          ),
        ),
        if (soon.isNotEmpty) ...[
          const GroupTitle('À utiliser bientôt'),
          RowList(
            children: [
              for (final l in soon.take(4))
                AlimoRow(
                  tone: RowTone.alert,
                  leading: FoodThumb.lot(l),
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

/// Planche 01.3 · le plat du moment : photo ronde, temps, Cuisiner.
class TonightCard extends StatelessWidget {
  const new({required this.fit, super.key});
  final RecipeFit fit;

  @override
  Widget build(BuildContext context) {
    final r = fit.recipe;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AlimoRadius.hero),
        border: Border.all(color: AlimoColors.line),
      ),
      child: Column(
        children: [
          Material(
            color: AlimoColors.sage,
            child: InkWell(
              onTap: () => push<void>(context, RecipeView(recipe: r)),
              child: SizedBox(
                height: 182,
                width: double.infinity,
                child: Stack(
                  children: [
                    Positioned(
                      right: -34,
                      top: 10,
                      bottom: 10,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x33152720),
                                blurRadius: 18,
                                offset: Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: r.image == null
                                ? const ColoredBox(color: Colors.white)
                                : Image.asset(
                                    r.image!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const ColoredBox(color: Colors.white),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 0, 14),
                      child: SizedBox(
                        width: 170,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.schedule, size: 13),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${r.minutes} min',
                                    style: AlimoText.label.copyWith(
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              r.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: AlimoText.screenTitle.copyWith(
                                fontSize: 24,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Pour ${r.servings} personnes',
                              style: AlimoText.small,
                            ),
                            const Spacer(),
                            SizedBox(
                              height: 38,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AlimoColors.forest,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AlimoRadius.control,
                                    ),
                                  ),
                                ),
                                onPressed: () =>
                                    push<void>(context, CookView(recipe: r)),
                                iconAlignment: IconAlignment.end,
                                icon: const Icon(Icons.arrow_forward, size: 16),
                                label: const Text('Cuisiner'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          InkWell(
            onTap: () => push<void>(context, const DiscoverView()),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.check,
                    size: 15,
                    color: AlimoColors.sageText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      fit.feasible
                          ? 'Ingrédients disponibles'
                          : '${fit.missing.length} à compléter · ${fit.available.length} chez toi',
                      style: AlimoText.label.copyWith(
                        fontSize: 11,
                        color: AlimoColors.sageText,
                      ),
                    ),
                  ),
                  Text(
                    'Autres idées',
                    style: AlimoText.label.copyWith(fontSize: 11),
                  ),
                  const Icon(Icons.chevron_right, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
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
