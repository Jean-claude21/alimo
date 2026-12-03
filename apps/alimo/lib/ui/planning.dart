import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

/// Planche 10.2 · Planifier un repas.
Future<void> planRecipe(
  BuildContext context,
  Recipe? recipe, {
  PlannedMeal? existing,
}) async {
  final scope = AppScope.of(context);
  final recipes = scope.content.recipes;
  DateTime? day = existing?.day ?? scope.now;
  var recipeId = existing?.recipeId ?? recipe?.id ?? recipes.first.id;
  final servings = TextEditingController(text: '${existing?.servings ?? 2}');
  String? error;
  final ok = await showAlimoSheet<bool>(
    context,
    title: 'Planifier un repas',
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(
          'Jour',
          DateField(value: day, onChanged: (v) => setState(() => day = v)),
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
  );
  if (context.mounted) {
    toast(context, 'Repas planifié le ${fmtShort(day ?? scope.now)}');
  }
}

/// Planche 10.1 · Cette semaine.
class PlanningView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final plan = scope.state.plan
        .where((p) => !p.day.isBefore(dayOf(scope.now)))
        .toList();
    final missing = missingForPlan(
      plan,
      scope.content.recipes,
      scope.state.lots,
      scope.now,
    );
    return AlimoScreen(
      header: 'Repas',
      title: 'Cette semaine',
      subtitle: 'Planifie un repas par créneau.',
      actions: [
        PrimaryButton(
          'Planifier un repas',
          onPressed: () => planRecipe(context, null),
        ),
        OutlineAction(
          missing.isEmpty
              ? 'Rien ne manque pour ces repas'
              : 'Ajouter les ${missing.length} manquants aux courses',
          onPressed: missing.isEmpty
              ? null
              : () async {
                  final n = await scope.action.addMissingToShopping(missing);
                  if (!context.mounted) return;
                  toast(
                    context,
                    n == 0
                        ? 'Déjà dans ta liste'
                        : '$n article${n > 1 ? 's' : ''} ajouté${n > 1 ? 's' : ''} aux courses',
                  );
                  goTab(context, 3);
                },
        ),
      ],
      children: [
        if (plan.isEmpty)
          const Note(
            'Aucun repas prévu. Planifie un repas pour remplir ta liste de courses.',
          )
        else
          RowList(
            children: [
              for (final p in plan)
                if (scope.content.recipe(p.recipeId) case final r?)
                  AlimoRow(
                    leading: PhotoThumb(r.image),
                    title: r.title,
                    subtitle: '${fmtShort(p.day)} · ${p.servings} portions',
                    trailing: OutlineAction(
                      'Modifier',
                      expand: false,
                      onPressed: () => planRecipe(context, r, existing: p),
                    ),
                  ),
            ],
          ),
      ],
    );
  }
}
