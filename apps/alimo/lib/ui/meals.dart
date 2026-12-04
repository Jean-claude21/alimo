import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/magic_budget.dart';
import 'package:alimo/ui/my_recipes.dart';
import 'package:alimo/ui/planning.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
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
              leading: const RowMark(Icons.kitchen_outlined),
              title: 'Avec ce que j’ai',
              subtitle: switch (scope.recipesIn(RecipeMode.have).length) {
                0 => 'Rien de complet pour l’instant',
                final n => '$n recette${n > 1 ? 's' : ''} sans rien acheter',
              },
              onTap: () =>
                  push<void>(context, const RecipesView(mode: RecipeMode.have)),
            ),
            AlimoRow(
              leading: const RowMark(Icons.add_shopping_cart_outlined),
              title: 'Quelques achats',
              subtitle: 'Un à trois ingrédients pour un plat plus complet',
              onTap: () =>
                  push<void>(context, const RecipesView(mode: RecipeMode.few)),
            ),
            AlimoRow(
              leading: const RowMark(Icons.auto_awesome_outlined),
              title: 'Magic Budget',
              subtitle: 'Un budget, une durée : Alimo compose les repas',
              onTap: () => push<void>(context, const MagicBudgetView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.schedule),
              title: 'Ma semaine',
              subtitle: 'Midi et soir, et ce qu’il faut acheter',
              onTap: () => push<void>(context, const PlanningView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.menu_book_outlined),
              title: 'Mes recettes',
              subtitle: switch (scope.state.recipes.length) {
                0 => 'Ajoute les plats du foyer',
                final n => '$n recette${n > 1 ? 's' : ''} du foyer',
              },
              onTap: () => push<void>(context, const MyRecipesView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.ramen_dining_outlined),
              title: 'Mon équilibre',
              subtitle: 'Voir les repas déclarés',
              onTap: () => push<void>(context, const BalanceView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.explore_outlined),
              title: 'Découvrir',
              subtitle: 'Varier : ce que tu n’as pas mangé récemment',
              onTap: () => push<void>(context, const RecipesView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.lightbulb_outline),
              title: 'Conseils et gestes',
              subtitle: 'Conserver, congeler, cuisiner sans risque',
              onTap: () => push<void>(context, const TechniquesView()),
            ),
          ],
        ),
      ],
    );
  }
}

/// Fiche d'une recette avant de cuisiner.
class RecipeView extends StatefulWidget {
  const new({required this.recipe, super.key});
  final Recipe recipe;

  @override
  State<RecipeView> createState() => _RecipeViewState();
}

class _RecipeViewState extends State<RecipeView> {
  late int servings = widget.recipe.servings;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    // Une recette du foyer peut avoir été modifiée depuis : on relit.
    final recipe = widget.recipe.personal
        ? scope.content.recipe(widget.recipe.id) ?? widget.recipe
        : widget.recipe;
    final f = fit(recipe, scope.state.lots, scope.now);
    final ratio = servings / recipe.servings;
    final missing = [
      for (final i in f.missing) Ingredient(i.name, i.quantity * ratio, i.unit),
    ];
    return AlimoScreen(
      header: 'Repas',
      title: recipe.title,
      subtitle: '${recipe.minutes} min · Pour ${recipe.servings} personnes',
      actions: [
        PrimaryButton(
          'Cuisiner pour $servings',
          onPressed: () =>
              push<void>(context, CookView(recipe: recipe, servings: servings)),
        ),
        OutlineAction(
          'Mettre au planning',
          onPressed: () => planRecipe(context, recipe),
        ),
        if (recipe.personal)
          OutlineAction(
            'Modifier la recette',
            icon: Icons.edit_outlined,
            onPressed: () =>
                push<void>(context, RecipeEditorView(recipe: recipe)),
          ),
      ],
      children: [
        HeroPhoto(asset: recipe.image),
        if (recipe.personal && recipe.note.isNotEmpty) Note(recipe.note),
        ConstraintNotice(scope.checkRecipeFor(recipe), showOk: true),
        _Servings(
          servings: servings,
          base: recipe.servings,
          onChanged: (n) => setState(() => servings = n),
        ),
        if (recipeCost(recipe, servings, scope.state.lots, scope.priceBook)
            case final c when c.reliable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${c.complete ? '' : 'env. '}${fmtEuro(c.cents)} · ${fmtEuro(c.perServing)} la portion'
              '${c.complete ? '' : ' · ${c.priced} ingrédients sur ${c.total} chiffrés'}',
              style: AlimoText.small,
            ),
          ),
        const GroupTitle('Ingrédients'),
        _IngredientList(
          recipe: recipe,
          fit: f,
          ratio: ratio,
          substitutes: (i) => [
            for (final sub in scope.content.substitutions.inStock(
              i,
              scope.state.lots,
              scope.now,
            ))
              // Jamais un remplaçant qui contient l'allergène d'un membre.
              if (!_risky(scope.action.checkLotFor(sub.lot))) sub,
          ],
        ),
        if (leftoversAfter(recipe, servings, scope.state.lots, scope.now)
            case final left when left.isNotEmpty) ...[
          const GroupTitle('Ce qu’il restera'),
          RowList(
            children: [
              for (final l in left)
                AlimoRow(
                  leading: FoodThumb.lot(l.lot),
                  title: l.lot.name,
                  subtitle: !l.known
                      ? 'Entamé · tu diras ce qu’il reste'
                      : l.finished
                      ? 'Fini'
                      : 'Il restera ${fmtQty(l.left, l.lot.unit)}',
                ),
            ],
          ),
        ],
        if (missing.isNotEmpty) ...[
          const SizedBox(height: 8),
          OutlineAction(
            'Ajouter les manquants aux courses',
            onPressed: () async {
              final n = await scope.action.addMissingToShopping(missing);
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

  static bool _risky(ConstraintCheck? c) => switch (c?.verdict) {
    Verdict.blocked || Verdict.traces => true,
    _ => false,
  };
}

/// Spec 016 · Portions : moins, plus, ou le double pour congeler.
class _Servings extends StatelessWidget {
  const new({
    required this.servings,
    required this.base,
    required this.onChanged,
  });
  final int servings;
  final int base;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            servings == base * 2
                ? '$servings portions · de quoi congeler'
                : '$servings portion${servings > 1 ? 's' : ''}',
            style: AlimoText.label,
          ),
        ),
        IconButton.outlined(
          tooltip: 'Une portion de moins',
          onPressed: servings > 1 ? () => onChanged(servings - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        const SizedBox(width: 8),
        IconButton.outlined(
          tooltip: 'Une portion de plus',
          onPressed: servings < 24 ? () => onChanged(servings + 1) : null,
          icon: const Icon(Icons.add),
        ),
        const SizedBox(width: 8),
        ChoicePill(
          'Batch ×2',
          selected: servings == base * 2,
          onTap: () => onChanged(servings == base * 2 ? base : base * 2),
        ),
      ],
    ),
  );
}

class _IngredientList extends StatelessWidget {
  const new({required this.recipe, this.fit, this.ratio = 1, this.substitutes});
  final Recipe recipe;
  final RecipeFit? fit;
  final double ratio;
  final List<Substitute> Function(Ingredient)? substitutes;

  @override
  Widget build(BuildContext context) => RowList(
    children: [
      for (final i in recipe.ingredients)
        () {
          final have = fit?.available.contains(i) ?? false;
          final subs = fit != null && !have && !i.optional
              ? substitutes?.call(i) ?? const <Substitute>[]
              : const <Substitute>[];
          return AlimoRow(
            title: i.name,
            subtitle: [
              '${fmtQty(i.quantity * ratio, i.unit)}${i.optional ? ' · facultatif' : ''}',
              if (subs.isNotEmpty)
                'ou ${subs.first.lot.name} (dans ta cuisine) · ${subs.first.note}',
            ].join('\n'),
            trailing: fit == null
                ? null
                : Text(
                    have
                        ? 'Dans ta cuisine'
                        : subs.isNotEmpty
                        ? 'Remplaçable'
                        : (i.optional ? '' : 'À acheter'),
                    style: AlimoText.rowSub.copyWith(
                      color: have || subs.isNotEmpty
                          ? AlimoColors.sageText
                          : AlimoColors.peachText,
                    ),
                  ),
          );
        }(),
    ],
  );
}

/// Planches 08.2 à 08.4 · Cuisine guidée, minuteur, repas et restes.
class CookView extends StatefulWidget {
  const new({required this.recipe, this.servings, super.key});
  final Recipe recipe;

  /// Portions choisies sur la fiche (sinon celles de la recette).
  final int? servings;
  @override
  State<CookView> createState() => _CookViewState();
}

class _CookViewState extends State<CookView> {
  int step = 0;
  Timer? timer;
  int remaining = 0;

  @override
  void initState() {
    super.initState();
    Ops.instance.count('recipe.cook');
  }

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
    final eaten = TextEditingController(
      text: '${widget.servings ?? widget.recipe.servings}',
    );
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
              // Jamais de restes au placard : frigo ou congélateur.
              items: const [Zone.frigo, Zone.congelateur],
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
          onPressed: () => push<void>(context, const RecipesView()),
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
    final seen = scope.state.techniquesSeen;
    final all = scope.content.techniques;
    final advice = all.where((t) => t.advice).toList();
    final gestures = all.where((t) => !t.advice).toList();
    final read = all.where((t) => seen.contains(t.id)).length;
    Widget row(Technique t) => AlimoRow(
      leading: RowMark(
        seen.contains(t.id)
            ? Icons.check
            : t.advice
            ? Icons.lightbulb_outline
            : Icons.front_hand_outlined,
      ),
      title: t.title,
      subtitle: t.advice
          ? t.summary
          : seen.contains(t.id)
          ? 'Geste vu'
          : '${t.steps.length} étapes',
      onTap: () => push<void>(context, TechniqueView(technique: t)),
    );
    return AlimoScreen(
      header: 'Repas',
      title: 'Conseils et gestes',
      subtitle: '$read lu${read > 1 ? 's' : ''} sur ${all.length}.',
      children: [
        if (advice.isNotEmpty) ...[
          const GroupTitle('Conserver sans risque'),
          RowList(children: [for (final t in advice) row(t)]),
        ],
        const GroupTitle('Gestes de cuisine'),
        RowList(children: [for (final t in gestures) row(t)]),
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
      header: technique.advice ? 'Conseil' : 'Techniques',
      title: technique.title,
      subtitle: technique.summary.isEmpty ? null : technique.summary,
      actions: [
        PrimaryButton('Retour', onPressed: () => Navigator.of(context).pop()),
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
          Note(technique.advice ? 'Conseil lu.' : 'Geste enregistré.')
        else
          Align(
            alignment: Alignment.centerLeft,
            child: OutlineAction(
              technique.advice ? 'J’ai lu, merci' : 'Marquer le geste comme vu',
              expand: false,
              onPressed: () => scope.action.markTechniqueSeen(technique.id),
            ),
          ),
      ],
    );
  }
}

/// Planche 09.4 · Découvrir.
class RecipesView extends StatefulWidget {
  const new({this.mode = RecipeMode.discover, super.key});
  final RecipeMode mode;

  @override
  State<RecipesView> createState() => _RecipesViewState();
}

const Map<RecipeMode, String> _modeTitles = {
  RecipeMode.have: 'Avec ce que j’ai',
  RecipeMode.few: 'Quelques achats',
  RecipeMode.discover: 'Découvrir',
};

const Map<RecipeMode, String> _modeHelp = {
  RecipeMode.have: 'Rien à acheter. Ce qui doit partir vite passe d’abord.',
  RecipeMode.few: 'Un à trois achats pour un plat plus complet.',
  RecipeMode.discover: 'Ce que tu n’as pas mangé récemment, d’autres styles.',
};

class _RecipesViewState extends State<RecipesView> {
  /// Coût des achats en plus, si tous les manquants ont un prix connu.
  int? _extra(RecipeFit f) {
    final book = AppScope.of(context).priceBook;
    var sum = 0;
    for (final i in f.missing) {
      final c = book.lastFor(i.name)?.costOf(i.quantity, i.unit);
      if (c == null) return null;
      sum += c;
    }
    return sum;
  }

  late RecipeMode mode = widget.mode;
  String? tag;

  @override
  void didUpdateWidget(RecipesView old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode) {
      mode = widget.mode;
      tag = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final all = scope.recipesIn(mode);
    final tags = {for (final f in all) ...f.recipe.tags}.toList()..sort();
    final shown = tag == null
        ? all
        : all.where((f) => f.recipe.tags.contains(tag)).toList();
    final named = scope.state.members.where((m) => !m.profile.isEmpty).length;
    return AlimoScreen(
      header: 'Repas',
      title: 'Recettes',
      subtitle: _modeHelp[mode],
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in RecipeMode.values)
              ChoicePill(
                _modeTitles[m]!,
                selected: m == mode,
                onTap: () => setState(() {
                  mode = m;
                  tag = null;
                }),
              ),
          ],
        ),
        if (tags.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final t in tags)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoicePill(
                      t,
                      selected: t == tag,
                      onTap: () => setState(() => tag = t == tag ? null : t),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (shown.isEmpty)
          Note(switch (mode) {
            RecipeMode.have => 'Aucune recette ne se fait avec ta cuisine seule pour l’instant. Essaie « Quelques achats ».',
            _ => 'Aucune recette ici pour l’instant.',
          }),
        for (final f in shown)
          RecipeCard(
            title: f.recipe.title,
            image: f.recipe.image,
            caption: switch (constraintCaption(
              scope.checkRecipeFor(f.recipe),
              named,
            )) {
              final w? => '${_caption(f)} · $w',
              null => _caption(f),
            },
            onTap: () => push<void>(context, RecipeView(recipe: f.recipe)),
          ),
      ],
    );
  }

  String _caption(RecipeFit f) => switch (mode) {
    RecipeMode.few =>
      '${f.recipe.minutes} min · à acheter : ${f.missing.map((i) => i.name).join(', ')}'
          '${_extra(f).let((c) => c == null ? '' : ' · env. ${fmtEuro(c)} en plus')}',
    RecipeMode.have when f.usesSoon > 0 =>
      '${f.recipe.minutes} min · utilise ${f.usesSoon} aliment${f.usesSoon > 1 ? 's' : ''} à finir',
    _ => fitCaption(f),
  };
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
