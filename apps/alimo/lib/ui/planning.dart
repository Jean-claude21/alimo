import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/calendar.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

String _slotLabel(String slot) => slot == 'midi' ? 'Midi' : 'Soir';

String dayLabel(DateTime day, DateTime now) {
  final d = dayOf(day).difference(dayOf(now)).inDays;
  return switch (d) {
    0 => 'Aujourd’hui',
    1 => 'Demain',
    _ => fmtShort(day),
  };
}

/// Planche 10.2 · Planifier un repas.
Future<void> planRecipe(
  BuildContext context,
  Recipe? recipe, {
  PlannedMeal? existing,
  DateTime? onDay,
  String? slot,
}) async {
  final scope = AppScope.of(context);
  final recipes = scope.content.recipes;
  DateTime? day = existing?.day ?? onDay ?? scope.now;
  var chosenSlot = existing?.slot ?? slot ?? 'soir';
  var recipeId = existing?.recipeId ?? recipe?.id ?? recipes.first.id;
  final people = scope.state.members.length.clamp(1, 12);
  final servings = TextEditingController(
    text: '${existing?.servings ?? people}',
  );
  String? error;
  final ok = await showAlimoSheet<bool>(
    context,
    title: existing == null ? 'Planifier un repas' : 'Modifier le repas',
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(
          'Jour',
          DateField(value: day, onChanged: (v) => setState(() => day = v)),
        ),
        FieldLabel(
          'Créneau',
          Segmented<String>(
            values: const ['midi', 'soir'],
            selected: chosenSlot,
            label: _slotLabel,
            onChanged: (v) => setState(() => chosenSlot = v),
          ),
        ),
        FieldLabel(
          'Recette',
          AlimoDropdown<String>(
            value: recipeId,
            items: [for (final r in recipes) r.id],
            label: (id) => scope.content.recipe(id)!.title,
            onChanged: (id) => recipeId = id,
          ),
        ),
        FieldLabel(
          'Nombre de portions',
          TextField(controller: servings, keyboardType: TextInputType.number),
        ),
        if (error != null) Note(error!, warm: true),
        if (existing != null)
          TextButton(
            onPressed: () async {
              await scope.action.removePlanned(existing.id);
              if (context.mounted) Navigator.of(context).pop(false);
            },
            child: Text(
              'Retirer du planning',
              style: AlimoText.label.copyWith(color: AlimoColors.peachText),
            ),
          ),
        sheetButtons(
          context,
          onSave: () {
            final n = int.tryParse(servings.text.trim());
            if (n == null || n <= 0) {
              return setState(() => error = 'Indique un nombre de portions.');
            }
            Navigator.of(context).pop(true);
          },
        ),
      ],
    ),
  );
  if (ok != true) return;
  await scope.action.planMeal(
    existing?.id,
    recipeId,
    day ?? scope.now,
    int.parse(servings.text.trim()),
    slot: chosenSlot,
  );
  if (context.mounted) {
    toast(
      context,
      'Prévu ${dayLabel(day ?? scope.now, scope.now).toLowerCase()}, ${_slotLabel(chosenSlot).toLowerCase()}',
    );
  }
}

/// Planche 10.1 · Ma semaine : midi et soir sur sept jours, ce qu'il faut
/// acheter, et un repli si l'on rentre tard (spec 008).
class PlanningView extends StatelessWidget {
  const new({super.key});

  static const days = 7;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final today = dayOf(scope.now);
    final plan = scope.state.plan.where((p) => !p.day.isBefore(today)).toList();
    final needs = planNeeds(
      plan,
      scope.content.recipes,
      scope.state.lots,
      scope.now,
    );
    final fallback = lateFallback(scope.suggested);
    final emptyEvenings = [
      for (var d = 0; d < days; d++)
        if (!plan.any(
          (p) =>
              p.slot == 'soir' && dayOf(p.day) == today.add(Duration(days: d)),
        ))
          today.add(Duration(days: d)),
    ];
    return AlimoScreen(
      header: 'Repas',
      title: 'Ma semaine',
      subtitle: 'Midi et soir, sur sept jours. Rien n’est figé.',
      trailing: RoundIconButton(
        icon: Icons.calendar_month_outlined,
        label: 'Calendrier',
        onTap: () => push<void>(context, const CalendarView()),
      ),
      actions: [
        if (emptyEvenings.isNotEmpty)
          PrimaryButton(
            'Proposer les soirs libres',
            onPressed: () => _fill(context, emptyEvenings, plan),
          ),
        OutlineAction(
          needs.isEmpty
              ? (plan.isEmpty
                    ? 'Prévois un repas pour voir quoi acheter'
                    : 'Tout est là pour ces repas')
              : 'Mettre ${needs.length} achat${needs.length > 1 ? 's' : ''} dans la liste',
          onPressed: needs.isEmpty
              ? null
              : () async {
                  final n = await scope.action.addPlanNeeds(needs);
                  if (!context.mounted) return;
                  toast(
                    context,
                    n == 0
                        ? 'Ta liste était déjà à jour'
                        : 'Liste de courses mise à jour',
                  );
                  goTab(context, 3);
                },
        ),
      ],
      children: [
        if (fallback != null)
          _Fallback(fallback, tonightPlanned: !emptyEvenings.contains(today)),
        for (var d = 0; d < days; d++) ...[
          GroupTitle(dayLabel(today.add(Duration(days: d)), scope.now)),
          RowList(
            children: [
              for (final slot in const ['midi', 'soir'])
                ..._slotRows(
                  context,
                  today.add(Duration(days: d)),
                  slot,
                  plan,
                  needs,
                ),
            ],
          ),
        ],
        if (needs.isNotEmpty) ...[
          const GroupTitle('À acheter pour ces repas'),
          _NeedsList(needs),
          const Note(
            'Le stock est compté repas après repas : ce qu’un plat utilise ne sert pas deux fois.',
          ),
        ],
      ],
    );
  }

  List<Widget> _slotRows(
    BuildContext context,
    DateTime day,
    String slot,
    List<PlannedMeal> plan,
    List<PlanNeed> needs,
  ) {
    final scope = AppScope.of(context);
    final meals = plan.where((p) => dayOf(p.day) == day && p.slot == slot);
    if (meals.isEmpty) {
      return [
        AlimoRow(
          leading: const RowMark(Icons.add),
          title: _slotLabel(slot),
          subtitle: 'Rien de prévu · choisir un repas',
          onTap: () => planRecipe(context, null, onDay: day, slot: slot),
        ),
      ];
    }
    return [
      for (final p in meals)
        if (scope.content.recipe(p.recipeId) case final r?)
          AlimoRow(
            leading: PhotoThumb(r.image),
            title: r.title,
            subtitle: [
              _slotLabel(slot),
              '${p.servings} portion${p.servings > 1 ? 's' : ''}',
              if (needs.where((n) => n.meals.contains(r.title)).length
                  case final n when n > 0)
                '$n à acheter'
              else
                'tout est là',
            ].join(' · '),
            onTap: () => push<void>(context, RecipeView(recipe: r)),
            trailing: TextButton(
              onPressed: () => planRecipe(context, r, existing: p),
              child: Text(
                'Modifier',
                style: AlimoText.label.copyWith(fontSize: 11),
              ),
            ),
          ),
    ];
  }

  /// Remplit les soirs libres avec des recettes faisables ou presque, qui
  /// utilisent d'abord ce qui doit partir ; jamais une recette à allergène.
  Future<void> _fill(
    BuildContext context,
    List<DateTime> evenings,
    List<PlannedMeal> plan,
  ) async {
    final scope = AppScope.of(context);
    final used = {for (final p in plan) p.recipeId};
    final pool = [
      ...scope.suggested.where((f) => f.feasible),
      ...scope.suggested.where((f) => !f.feasible && f.missing.length <= 2),
    ].where((f) => !used.contains(f.recipe.id)).toList();
    final people = scope.state.members.length.clamp(1, 12);
    final meals = [
      for (final (i, day) in evenings.indexed)
        if (i < pool.length)
          PlannedMeal(
            id: newId(),
            recipeId: pool[i].recipe.id,
            day: day,
            servings: people,
          ),
    ];
    if (meals.isEmpty) {
      toast(context, 'Pas assez de recettes à proposer pour l’instant');
      return;
    }
    await scope.action.planMeals(meals);
    if (context.mounted) {
      toast(
        context,
        '${meals.length} soir${meals.length > 1 ? 's' : ''} proposé${meals.length > 1 ? 's' : ''} : modifie ce qui ne te va pas',
      );
    }
  }
}

class _Fallback extends StatelessWidget {
  const new(this.fit, {required this.tonightPlanned});
  final RecipeFit fit;
  final bool tonightPlanned;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: RowList(
      children: [
        AlimoRow(
          leading: const RowMark(Icons.bolt_outlined),
          title: 'Si tu rentres tard : ${fit.recipe.title}',
          subtitle: [
            '${fit.recipe.minutes} min',
            'tout est dans ta cuisine',
            if (tonightPlanned) 'à la place du repas prévu',
          ].join(' · '),
          onTap: () => push<void>(context, RecipeView(recipe: fit.recipe)),
        ),
      ],
    ),
  );
}

class _NeedsList extends StatelessWidget {
  const new(this.needs);
  final List<PlanNeed> needs;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final tracks = priceTracks(scope.state.purchases, lots: scope.state.lots);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final level in NeedLevel.values)
          if (needs.where((n) => n.level == level).toList() case final group
              when group.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 6),
              child: Text(level.label, style: AlimoText.label),
            ),
            RowList(
              children: [
                for (final n in group)
                  AlimoRow(
                    leading: FoodThumb(n.name),
                    title: n.name,
                    subtitle: [
                      fmtQty(n.quantity, n.unit),
                      if (trackFor(n.name, tracks)?.last case final usual?)
                        if (packsFor(n.quantity, n.unit, usual) case final p?)
                          '${p.packs} × ${fmtQty(usual.quantity, usual.unit)}${p.leftover > 0 ? ', il en restera ${fmtQty(p.leftover, usual.unit)}' : ''}',
                      'pour ${n.meals.join(', ')}',
                    ].join(' · '),
                    chevron: false,
                  ),
              ],
            ),
          ],
      ],
    );
  }
}
