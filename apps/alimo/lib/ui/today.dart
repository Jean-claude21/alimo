import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/calendar.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/companion.dart';
import 'package:alimo/ui/connect_ai.dart';
import 'package:alimo/ui/equipment.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/household.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/privacy.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Planche 01.3 · Aujourd'hui.
class TodayView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    // Une proposition n'a de sens que si elle utilise au moins un aliment
    // présent : sinon on invite à ajouter des courses.
    final suggestion = scope.suggested
        .where((f) => f.available.isNotEmpty)
        .firstOrNull;
    // Le repas prévu pour ce créneau passe avant l'idée du moment (spec 008).
    final slot = scope.now.hour < 15 ? 'midi' : 'soir';
    final planned = scope.state.plan
        .where((p) => dayOf(p.day) == dayOf(scope.now) && p.slot == slot)
        .map((p) => scope.content.recipe(p.recipeId))
        .nonNulls
        .firstOrNull;
    final best = planned != null
        ? fit(planned, scope.state.lots, scope.now)
        : suggestion;
    final people = scope.state.members.length.clamp(1, 12);
    final autonomy = scope.state.lots.isEmpty
        ? 0
        : mealsFromStock(
            [for (final f in scope.suggested) f.recipe],
            scope.state.lots,
            scope.now,
            people: people,
          );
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
      subtitle: planned != null
          ? 'Prévu ${slot == 'midi' ? 'ce midi' : 'ce soir'} dans ta semaine.'
          : best != null
          ? 'Une idée ${hour < 15 ? 'de repas' : 'de dîner'} avec ce que tu as déjà.'
          : null,
      showBack: false,
      leading: RoundIconButton(
        icon: Icons.calendar_month_outlined,
        label: 'Calendrier',
        onTap: () => push<void>(context, const CalendarView()),
      ),
      trailing: RoundIconButton(
        icon: Icons.person_outline,
        label: 'Profil',
        onTap: () => push<void>(context, const ProfileView()),
      ),
      bottomBar: const AlimoTabBar(),
      children: [
        if (best != null) ...[
          TonightCard(fit: best),
          const SizedBox(height: 14),
        ],
        const WelcomeBack(),
        const RecallRows(),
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
        if (best == null) ...[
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
        ActionPair(
          ActionTile(
            icon: Icons.qr_code_scanner,
            label: 'Scanner',
            caption: 'Code-barres, ticket',
            peach: true,
            onTap: () => push<void>(context, const CaptureView()),
          ),
          ActionTile(
            icon: Icons.kitchen_outlined,
            label: 'Ma cuisine',
            caption: hasStock
                ? '${s.lots.length} aliment${s.lots.length > 1 ? 's' : ''}'
                : 'Voir ce qu’il reste',
            onTap: () => goTab(context, 1),
          ),
        ),
        if (autonomy > 0) ...[
          const SizedBox(height: 10),
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.inventory_2_outlined),
                title: autonomy >= 28
                    ? 'Plus de 28 repas sans courses'
                    : 'De quoi faire $autonomy repas sans courses',
                subtitle:
                    'Pour ${people > 1 ? '$people personnes' : 'une personne'}, d’après les recettes d’Alimo et ce qu’il y a dans ta cuisine',
                onTap: () => push<void>(
                  context,
                  const RecipesView(mode: RecipeMode.have),
                ),
              ),
            ],
          ),
        ],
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
        if (adviceFor(
              scope.content.techniques,
              s.lots,
              scope.now,
              seen: s.techniquesSeen,
            )
            case final tip?) ...[
          const GroupTitle('Le conseil du moment'),
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.lightbulb_outline),
                title: tip.title,
                subtitle: tip.summary,
                onTap: () => push<void>(context, TechniqueView(technique: tip)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Planche 01.3 · le plat du moment, en grand : la photo couvre toute la
/// largeur de l'écran, le titre et « Cuisiner » posés dessus.
class TonightCard extends StatelessWidget {
  const new({required this.fit, super.key});
  final RecipeFit fit;

  @override
  Widget build(BuildContext context) {
    final r = fit.recipe;
    final white = AlimoText.label.copyWith(color: Colors.white);
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        height: 380,
        child: OverflowBox(
          // Déborde des marges de l'écran (20 px de chaque côté).
          maxWidth: c.maxWidth + 40,
          minWidth: c.maxWidth + 40,
          maxHeight: 380,
          minHeight: 380,
          child: SizedBox(
            height: 380,
            child: Material(
              color: AlimoColors.forest,
              child: InkWell(
                onTap: () => push<void>(context, RecipeView(recipe: r)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (r.image != null)
                      localImage(
                        r.image!,
                        fallback: const ColoredBox(color: AlimoColors.sageText),
                      ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.35, 1],
                          colors: [Color(0x00152720), Color(0xE6152720)],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      top: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              '${r.minutes} min',
                              style: AlimoText.label.copyWith(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AlimoText.screenTitle.copyWith(
                              color: Colors.white,
                              fontSize: 34,
                              height: 1.02,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              'Pour ${r.servings} personnes',
                              if (fit.feasible)
                                'tout est dans ta cuisine'
                              else
                                '${fit.missing.length} à compléter',
                            ].join(' · '),
                            style: white,
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              SizedBox(
                                height: 44,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: AlimoColors.forest,
                                    textStyle: AlimoText.label.copyWith(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        AlimoRadius.control,
                                      ),
                                    ),
                                  ),
                                  onPressed: () =>
                                      push<void>(context, CookView(recipe: r)),
                                  iconAlignment: IconAlignment.end,
                                  icon: const Icon(
                                    Icons.arrow_forward,
                                    size: 17,
                                  ),
                                  label: const Text('Cuisiner'),
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: () => push<void>(
                                  context,
                                  const RecipesView(mode: RecipeMode.have),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Autres idées', style: white),
                                    const Icon(
                                      Icons.chevron_right,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
              leading: const RowMark(Icons.blender_outlined),
              title: 'Mon équipement',
              subtitle: switch (s.equipment.length) {
                0 => 'Four, mixeur, autocuiseur… pour des idées faisables',
                final n =>
                  '$n appareil${n > 1 ? 's' : ''} déclaré${n > 1 ? 's' : ''}',
              },
              onTap: () => push<void>(context, const EquipmentView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.hub_outlined),
              title: 'Connecter mon IA',
              subtitle:
                  'Claude ou un autre assistant lit et met à jour ta cuisine',
              onTap: () => push<void>(context, const ConnectAiView()),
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
        const GroupTitle('Confidentialité'),
        const _SharingRow(),
        const SizedBox(height: 8),
        RowList(
          children: [
            const AiConsentRow(),
            AlimoRow(
              leading: const RowMark(Icons.shield_outlined),
              title: 'Tes données',
              subtitle: 'Ce qu’Alimo garde, où, et combien de temps',
              onTap: () => push<void>(context, const PrivacyView()),
            ),
          ],
        ),
      ],
    );
  }
}

/// Statistiques anonymes (spec 027) : désactivables à tout moment.
class _SharingRow extends StatefulWidget {
  const new();

  @override
  State<_SharingRow> createState() => _SharingRowState();
}

class _SharingRowState extends State<_SharingRow> {
  @override
  Widget build(BuildContext context) => RowList(
    children: [
      AlimoRow(
        leading: const RowMark(Icons.insights_outlined),
        title: 'Statistiques anonymes',
        subtitle: 'Des compteurs sans nom ni contenu (« un aliment ajouté ») et les erreurs de l’app, pour l’améliorer',
        trailing: Switch(
          value: Ops.instance.sharing,
          activeTrackColor: AlimoColors.forest,
          onChanged: (on) async {
            await Ops.instance.setSharing(on: on);
            if (mounted) setState(() {});
          },
        ),
      ),
    ],
  );
}

/// Spec 014 · Retour après une absence : ce qui a changé pendant ce temps,
/// et faire le point de la cuisine.
class WelcomeBack extends StatefulWidget {
  const new({super.key});

  static const _key = 'alimo.today.lastOpen';

  @override
  State<WelcomeBack> createState() => _WelcomeBackState();
}

class _WelcomeBackState extends State<WelcomeBack> {
  int? _away;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final SharedPreferences p;
    try {
      p = await SharedPreferences.getInstance();
    } on Object {
      return;
    }
    final now = DateTime.now();
    final last = DateTime.tryParse(p.getString(WelcomeBack._key) ?? '');
    await p.setString(WelcomeBack._key, now.toIso8601String());
    if (last == null || !mounted) return;
    final days = dayOf(now).difference(dayOf(last)).inDays;
    if (days >= 3) setState(() => _away = days);
  }

  @override
  Widget build(BuildContext context) {
    final away = _away;
    if (away == null) return const SizedBox.shrink();
    final scope = AppScope.of(context);
    final passed = scope.state.lots
        .where((l) => dateStatus(l, scope.now) == DateStatus.expired)
        .length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RowList(
        children: [
          AlimoRow(
            leading: const RowMark(Icons.waving_hand_outlined, peach: true),
            title: 'Content de te revoir',
            subtitle: [
              '$away jours depuis ta dernière visite',
              if (passed > 0)
                '$passed date${passed > 1 ? 's' : ''} à vérifier'
              else
                'aucune date dépassée',
              'faire le point de ta cuisine',
            ].join(' · '),
            onTap: () {
              setState(() => _away = null);
              goTab(context, 1);
            },
          ),
        ],
      ),
    );
  }
}
