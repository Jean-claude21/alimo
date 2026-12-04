import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// Spec 016 · Mon équipement : ce que le foyer a pour cuisiner. Les idées, la
// semaine, Magic Budget, le compagnon et l'IA connectée (MCP) en tiennent
// compte : pas de gratin sans four.

IconData equipmentIcon(String id) => switch (id) {
  'plaques' => Icons.local_fire_department_outlined,
  'four' => Icons.bakery_dining_outlined,
  'micro-ondes' => Icons.microwave_outlined,
  'mixeur' => Icons.blender_outlined,
  'batteur' => Icons.egg_alt_outlined,
  'autocuiseur' => Icons.soup_kitchen_outlined,
  'vapeur' => Icons.water_drop_outlined,
  'grill' => Icons.outdoor_grill_outlined,
  'friteuse' => Icons.fastfood_outlined,
  'wok' => Icons.ramen_dining_outlined,
  _ => Icons.kitchen_outlined,
};

class EquipmentView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final owned = scope.state.equipment;
    final blocked = owned.isEmpty
        ? 0
        : scope.content.recipes
              .where((r) => missingEquipment(r, owned).isNotEmpty)
              .length;
    return AlimoScreen(
      header: 'Profil',
      title: 'Mon équipement',
      subtitle: 'Ce que tu as pour cuisiner : Alimo ne te propose pas de gratin sans four.',
      children: [
        if (owned.isEmpty)
          const Note(
            'Rien de coché pour l’instant : Alimo propose toutes les recettes. Coche ce que tu as, et les idées suivront.',
          )
        else
          Note(
            blocked == 0
                ? 'Toutes les recettes se font avec ton équipement.'
                : '$blocked recette${blocked > 1 ? 's demandent' : ' demande'} un appareil que tu n’as pas coché : ${blocked > 1 ? 'elles passent' : 'elle passe'} après les autres et ne sont plus proposées d’elles-mêmes.',
          ),
        RowList(
          children: [
            for (final e in kEquipment)
              AlimoRow(
                leading: RowMark(equipmentIcon(e.id)),
                title: e.label,
                subtitle: e.hint,
                chevron: false,
                trailing: Icon(
                  owned.contains(e.id)
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: owned.contains(e.id)
                      ? AlimoColors.forest
                      : AlimoColors.iconSage,
                ),
                onTap: () async {
                  final next = {...owned};
                  if (!next.remove(e.id)) next.add(e.id);
                  await scope.action.setEquipment(next);
                  if (context.mounted && owned.isEmpty) {
                    toast(
                      context,
                      'Coche tout ce que tu as : le reste sera écarté',
                    );
                  }
                },
              ),
          ],
        ),
      ],
    );
  }
}
