import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/planning.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

String fitCaption(RecipeFit f) => f.feasible
    ? '${f.recipe.minutes} min · avec ce que tu as'
    : '${f.recipe.minutes} min · ${f.missing.length} ingrédient${f.missing.length > 1 ? 's' : ''} à compléter';

/// Planche 08.1 · Menu Repas.
class MealsMenuView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final best = scope.suggested.firstOrNull ?? scope.ranked.first;
    return AlimoScreen(
      header: 'Repas',
      title: 'Repas',
      subtitle: 'Trouve une idée ou prépare ta semaine.',
      showBack: false,
      leading: const SearchButton(),
      bottomBar: const AlimoTabBar(),
      children: [
        HeroPhoto(asset: best.recipe.image, short: true),
        RowList(
          children: [
            AlimoRow(
              leading: PhotoThumb(best.recipe.image),
              title: 'Cuisiner avec ce que j’ai',
              subtitle:
                  '${best.recipe.title} · ${fitCaption(best).split(' · ').last}',
              onTap: () => push<void>(context, RecipeView(recipe: best.recipe)),
            ),
            AlimoRow(
              leading: const RowMark(Icons.schedule),
              title: 'Cette semaine',
              subtitle: 'Prévoir les repas',
              onTap: () => push<void>(context, const PlanningView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.ramen_dining_outlined),
              title: 'Mon équilibre',
              subtitle: 'Voir les repas déclarés',
              onTap: () => push<void>(context, const BalanceView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.shopping_basket_outlined),
              title: 'Découvrir',
              subtitle: 'Choisir une autre recette',
              onTap: () => push<void>(context, const DiscoverView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.check),
              title: 'Techniques de cuisine',
              subtitle: 'Voir les gestes',
              onTap: () => push<void>(context, const TechniquesView()),
            ),
          ],
        ),
      ],
    );
  }
}

/// Fiche d'une recette avant de cuisiner.
class RecipeView extends StatelessWidget {
  const new({required this.recipe, super.key});
  final Recipe recipe;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final f = fit(recipe, scope.state.lots, scope.now);
    return AlimoScreen(
      header: 'Repas',
      title: recipe.title,
      subtitle: '${recipe.minutes} min · Pour ${recipe.servings} personnes',
      actions: [
        PrimaryButton(
          'Cuisiner',
          onPressed: () => push<void>(context, CookView(recipe: recipe)),
        ),
        OutlineAction(
          'Mettre au planning',
          onPressed: () => planRecipe(context, recipe),
        ),
      ],
      children: [
        HeroPhoto(asset: recipe.image),
        ConstraintNotice(scope.checkRecipeFor(recipe), showOk: true),
        const GroupTitle('Ingrédients'),
        _IngredientList(recipe: recipe, fit: f),
        if (f.missing.isNotEmpty) ...[
          const SizedBox(height: 8),
          OutlineAction(
            'Ajouter les manquants aux courses',
            onPressed: () async {
              final n = await scope.action.addMissingToShopping(f.missing);
              if (context.mounted) {
                toast(
                  context,
                  n == 0
                      ? 'Déjà dans ta liste'
                      : '$n article${n > 1 ? 's' : ''} ajouté${n > 1 ? 's' : ''} aux courses',
                );
              }
            },
          ),
        ],
      ],
    );
  }
}

class _IngredientList extends StatelessWidget {
  const new({required this.recipe, this.fit});
  final Recipe recipe;
  final RecipeFit? fit;

  @override
  Widget build(BuildContext context) => RowList(
    children: [
      for (final i in recipe.ingredients)
        AlimoRow(
          title: i.name,
          subtitle:
              '${fmtQty(i.quantity, i.unit)}${i.optional ? ' · facultatif' : ''}',
          trailing: fit == null
              ? null
              : Text(
                  fit!.available.contains(i)
                      ? 'Dans ta cuisine'
                      : (i.optional ? '' : 'À acheter'),
                  style: AlimoText.rowSub.copyWith(
                    color: fit!.available.contains(i)
                        ? AlimoColors.sageText
                        : AlimoColors.peachText,
                  ),
                ),
        ),
    ],
  );
}

/// Planches 08.2 à 08.4 · Cuisine guidée, minuteur, repas et restes.
class CookView extends StatefulWidget {
  const new({required this.recipe, super.key});
  final Recipe recipe;
  @override
  State<CookView> createState() => _CookViewState();
}

class _CookViewState extends State<CookView> {
  int step = 0;
  Timer? timer;
  int remaining = 0;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _startTimer(int minutes) {
    timer?.cancel();
    setState(() => remaining = minutes * 60);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (remaining <= 1) {
        t.cancel();
        setState(() => remaining = 0);
        toast(context, 'Minuteur terminé');
      } else {
        setState(() => remaining--);
      }
    });
  }

  Future<void> _finish() async {
    final scope = AppScope.of(context);
    final eaten = TextEditingController(text: '${widget.recipe.servings}');
    final left = TextEditingController(text: '0');
    var zone = Zone.frigo;
    var deductStock = true;
    String? error;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Repas et restes',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Portions mangées',
            TextField(controller: eaten, keyboardType: TextInputType.number),
          ),
          FieldLabel(
            'Portions restantes',
            TextField(controller: left, keyboardType: TextInputType.number),
          ),
          FieldLabel(
            'Rangement des restes',
            AlimoDropdown<Zone>(
              value: zone,
              items: Zone.values,
              label: (z) => z.label,
              onChanged: (z) => zone = z,
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: deductStock,
            title: Text(
              'Déduire les ingrédients de cette recette du stock',
              style: AlimoText.label,
            ),
            onChanged: (v) => setState(() => deductStock = v ?? true),
          ),
          if (error != null) Note(error!, warm: true),
          sheetButtons(
            context,
            onSave: () {
              final e = int.tryParse(eaten.text.trim());
              final l = int.tryParse(left.text.trim());
              if (e == null || l == null || e < 0 || l < 0 || e + l == 0) {
                return setState(
                  () => error = 'Indique des portions en nombres entiers.',
                );
              }
              Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final l = int.parse(left.text.trim());
    await scope.action.logMeal(
      widget.recipe,
      eaten: int.parse(eaten.text.trim()),
      left: l,
      leftoversZone: zone,
      deductStock: deductStock,
    );
    if (!mounted) return;
    toast(
      context,
      l > 0
          ? 'Repas enregistré · $l portion${l > 1 ? 's' : ''} au ${zone.label.toLowerCase()}'
          : 'Repas enregistré',
    );
    goTab(context, 0);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.recipe;
    final s = r.steps[step];
    final last = step == r.steps.length - 1;
    final content = AppScope.of(context).content;
    return AlimoScreen(
      header: 'Cuisine guidée',
      title: r.title,
      subtitle: '${r.minutes} min · Pour ${r.servings} personnes',
      actions: [
        PrimaryButton(
          last ? 'Enregistrer le repas et les restes' : 'Étape suivante',
          onPressed: last ? _finish : () => setState(() => step++),
        ),
        OutlineAction(
          'Mettre au planning',
          onPressed: () => planRecipe(context, r),
        ),
      ],
      children: [
        HeroPhoto(asset: r.image, short: true),
        Text('Étape ${step + 1} sur ${r.steps.length}', style: AlimoText.group),
        const SizedBox(height: 4),
        Text(s.text, style: AlimoText.body),
        const SizedBox(height: 12),
        ActionPair(
          step == 0
              ? OutlineAction(
                  'Techniques',
                  onPressed: () => push<void>(context, const TechniquesView()),
                )
              : OutlineAction(
                  'Précédente',
                  onPressed: () => setState(() => step--),
                ),
          s.timerMinutes != null
              ? OutlineAction(
                  'Minuteur ${s.timerMinutes} min',
                  onPressed: () => _startTimer(s.timerMinutes!),
                )
              : s.technique != null && content.technique(s.technique!) != null
              ? OutlineAction(
                  'Voir le geste',
                  onPressed: () => push<void>(
                    context,
                    TechniqueView(technique: content.technique(s.technique!)!),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        if (remaining > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Minuteur : ${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}',
              style: AlimoText.rowTitle,
            ),
          ),
        const GroupTitle('Ingrédients'),
        _IngredientList(recipe: r),
      ],
    );
  }
}

/// Planche 09.1 · Mon équilibre (en phrases, jamais en grille de chiffres).
class BalanceView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final meals = scope.state.meals.reversed.toList();
    final kcal = meals.fold<int>(0, (sum, m) {
      final r = scope.content.recipe(m.recipeId);
      return sum + (r == null ? 0 : r.kcalPerServing * m.portionsEaten);
    });
    final week = meals
        .where((m) => scope.now.difference(m.date).inDays < 7)
        .length;
    return AlimoScreen(
      header: 'Repas',
      title: 'Mon équilibre',
      subtitle: 'Énergie indicative des repas que tu as déclarés.',
      actions: [
        OutlineAction(
          'Voir les recettes',
          onPressed: () => push<void>(context, const DiscoverView()),
        ),
      ],
      children: [
        MeasureCard(
          label: 'Repas déclarés',
          value: '${meals.length}',
          caption: meals.isEmpty
              ? 'Déclare un repas à la fin de la cuisine guidée.'
              : 'Dont $week cette semaine. Énergie estimée : $kcal kcal sur ces repas.',
        ),
        RowList(
          children: [
            for (final m in meals)
              if (scope.content.recipe(m.recipeId) case final r?)
                AlimoRow(
                  leading: PhotoThumb(r.image),
                  title: r.title,
                  subtitle:
                      '${m.portionsEaten} portion${m.portionsEaten > 1 ? 's' : ''} · ${fmtDate(m.date)}',
                  onTap: () => push<void>(context, RecipeView(recipe: r)),
                ),
          ],
        ),
      ],
    );
  }
}

/// Liste des techniques.
class TechniquesView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return AlimoScreen(
      header: 'Techniques',
      title: 'Techniques',
      subtitle:
          '${scope.state.techniquesSeen.length} geste${scope.state.techniquesSeen.length > 1 ? 's' : ''} appris sur ${scope.content.techniques.length}.',
      children: [
        RowList(
          children: [
            for (final t in scope.content.techniques)
              AlimoRow(
                leading: RowMark(
                  scope.state.techniquesSeen.contains(t.id)
                      ? Icons.check
                      : Icons.front_hand_outlined,
                ),
                title: t.title,
                subtitle: scope.state.techniquesSeen.contains(t.id)
                    ? 'Geste vu'
                    : '${t.steps.length} étapes',
                onTap: () => push<void>(context, TechniqueView(technique: t)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Planches 09.2 et 09.3 · Apprendre un geste.
class TechniqueView extends StatelessWidget {
  const new({required this.technique, super.key});
  final Technique technique;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final seen = scope.state.techniquesSeen.contains(technique.id);
    return AlimoScreen(
      header: 'Techniques',
      title: technique.title,
      actions: [
        PrimaryButton(
          'Revenir à la recette',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      children: [
        if (technique.image != null)
          HeroPhoto(asset: technique.image, short: true),
        RowList(
          children: [
            for (final (i, (title, detail)) in technique.steps.indexed)
              AlimoRow(title: '${i + 1}. $title', subtitle: detail),
          ],
        ),
        const SizedBox(height: 8),
        if (seen)
          const Note('Geste enregistré.')
        else
          Align(
            alignment: Alignment.centerLeft,
            child: OutlineAction(
              'Marquer le geste comme vu',
              expand: false,
              onPressed: () => scope.action.markTechniqueSeen(technique.id),
            ),
          ),
      ],
    );
  }
}

/// Planche 09.4 · Découvrir.
class DiscoverView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final ranked = scope.ranked;
    final named = scope.state.members.where((m) => !m.profile.isEmpty).length;
    return AlimoScreen(
      header: 'Repas',
      title: 'Découvrir',
      subtitle: '${ranked.length} recettes, les plus faisables d’abord.',
      children: [
        for (final f in ranked)
          RecipeCard(
            title: f.recipe.title,
            image: f.recipe.image,
            caption: switch (constraintCaption(
              scope.checkRecipeFor(f.recipe),
              named,
            )) {
              final w? => '${fitCaption(f)} · $w',
              null => fitCaption(f),
            },
            onTap: () => push<void>(context, RecipeView(recipe: f.recipe)),
          ),
      ],
    );
  }
}
