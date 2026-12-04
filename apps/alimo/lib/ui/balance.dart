import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

// Spec 011 · Mon équilibre (planche 09.1) : des repères en phrases, tirés des
// repas déclarés et de la table Ciqual. Pas de grille de chiffres, pas de
// diagnostic, pas de jugement : ce qui revient, ce qui manque, une idée.

String _g(double v) => v >= 10
    ? '${v.round()} g'
    : '${v.toStringAsFixed(1).replaceAll('.', ',')} g';

/// Repères d'une portion, sous la fiche d'une recette.
class RecipeNutritionLine extends StatelessWidget {
  const new(this.recipe, {super.key});
  final Recipe recipe;

  @override
  Widget build(BuildContext context) => FutureBuilder<FoodTable>(
    future: loadFoods(),
    builder: (context, snap) {
      final table = snap.data;
      if (table == null) return const SizedBox.shrink();
      final n = nutritionOf(recipe, table);
      final v = n.perServing;
      if (!n.reliable || n.kcal == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          [
            '≈ ${n.kcal!.round()} kcal la portion',
            if (v['proteins'] case final p?) '${_g(p)} de protéines',
            if (v['fiber'] case final f?) '${_g(f)} de fibres',
            if (v['salt'] case final s?) '${_g(s)} de sel',
          ].join(' · '),
          style: AlimoText.small,
        ),
      );
    },
  );
}

/// Planche 09.1 · Mon équilibre.
class BalanceView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final meals = scope.state.meals.reversed.toList();
    return FutureBuilder<FoodTable>(
      future: loadFoods(),
      builder: (context, snap) {
        final table = snap.data;
        final week = table == null
            ? null
            : weekBalance(
                scope.state.meals,
                scope.content.recipe,
                table,
                scope.now,
              );
        return AlimoScreen(
          header: 'Repas',
          title: 'Mon équilibre',
          subtitle: 'Ce qui revient dans tes repas, en repères.',
          actions: [
            OutlineAction(
              'Voir les recettes',
              onPressed: () => push<void>(context, const RecipesView()),
            ),
          ],
          children: [
            if (week == null)
              const SizedBox(height: 40)
            else if (week.meals == 0)
              const Note(
                'Aucun repas déclaré ces 7 derniers jours. À la fin de la cuisine guidée, dis ce que vous avez mangé : Alimo en tire des repères, en phrases.',
              )
            else ...[
              MeasureCard(
                label: 'Ces 7 derniers jours',
                value: '${week.meals} repas',
                caption: switch (week.kcalPerPortion) {
                  final k? => 'Environ ${k.round()} kcal par portion mangée',
                  null => 'Recettes trop peu connues pour estimer l’énergie',
                },
              ),
              const GroupTitle('Ce qui revient'),
              _Facts(week),
              if (_ideas(context, week, table!) case final ideas
                  when ideas.isNotEmpty) ...[
                const GroupTitle('Pour varier'),
                RowList(children: ideas),
              ],
              Note(
                'Repères estimés avec la table Ciqual 2020 (Anses) sur ${week.counted} repas dont la recette est connue. Une indication pour t’organiser, pas un bilan nutritionnel.',
              ),
            ],
            if (meals.isNotEmpty) ...[
              const GroupTitle('Repas déclarés'),
              RowList(
                children: [
                  for (final m in meals.take(20))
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
          ],
        );
      },
    );
  }

  /// Une idée par famille absente (poisson, légumineuses) ou rare
  /// (légumes), prise parmi les recettes les plus faisables.
  static List<Widget> _ideas(
    BuildContext context,
    WeekBalance week,
    FoodTable table,
  ) {
    final scope = AppScope.of(context);
    final wanted = [
      if ((week.withFamily[FoodFamily.legumes] ?? 0) * 2 < week.counted)
        (FoodFamily.legumes, 'Plus de légumes'),
      if ((week.withFamily[FoodFamily.legumineuses] ?? 0) == 0)
        (FoodFamily.legumineuses, 'Des légumineuses'),
      if ((week.withFamily[FoodFamily.poisson] ?? 0) == 0)
        (FoodFamily.poisson, 'Du poisson'),
    ];
    final used = <String>{};
    return [
      for (final (family, label) in wanted.take(2))
        if (scope.ranked
                .where(
                  (f) =>
                      !used.contains(f.recipe.id) &&
                      nutritionOf(f.recipe, table).families.contains(family),
                )
                .firstOrNull
            case final f?)
          if (used.add(f.recipe.id))
            AlimoRow(
              leading: PhotoThumb(f.recipe.image),
              title: '$label : ${f.recipe.title}',
              subtitle: fitCaption(f),
              onTap: () => push<void>(context, RecipeView(recipe: f.recipe)),
            ),
    ];
  }
}

class _Facts extends StatelessWidget {
  const new(this.week);
  final WeekBalance week;

  @override
  Widget build(BuildContext context) {
    final n = week.counted;
    int of(FoodFamily f) => week.withFamily[f] ?? 0;
    String times(int k) => k == 1 ? 'une fois' : '$k fois';
    final facts = <(IconData, String)>[
      (
        Icons.eco_outlined,
        of(FoodFamily.legumes) == 0
            ? 'Pas de légumes dans les repas connus'
            : 'Des légumes dans ${of(FoodFamily.legumes)} repas sur $n',
      ),
      (
        Icons.set_meal_outlined,
        of(FoodFamily.poisson) == 0
            ? 'Pas de poisson cette semaine'
            : 'Du poisson ${times(of(FoodFamily.poisson))}',
      ),
      (
        Icons.grain_outlined,
        of(FoodFamily.legumineuses) == 0
            ? 'Pas de légumineuses (lentilles, pois chiches, haricots)'
            : 'Des légumineuses ${times(of(FoodFamily.legumineuses))}',
      ),
      if (of(FoodFamily.viande) > 0)
        (
          Icons.lunch_dining_outlined,
          'De la viande dans ${of(FoodFamily.viande)} repas sur $n',
        ),
      if (of(FoodFamily.oeufs) > 0)
        (Icons.egg_outlined, 'Des œufs ${times(of(FoodFamily.oeufs))}'),
    ];
    return RowList(
      children: [
        for (final (icon, text) in facts)
          AlimoRow(leading: RowMark(icon), title: text, chevron: false),
      ],
    );
  }
}
