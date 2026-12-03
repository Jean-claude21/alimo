import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

/// Planches 12.3 et 12.4 · Mon foyer. Le partage en ligne et les
/// invitations arrivent avec la spec 013 (comptes Neon Auth).
class HouseholdView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    return AlimoScreen(
      header: 'Mon foyer',
      title: 'Mon foyer',
      subtitle: 'Les membres sont enregistrés sur ce téléphone.',
      actions: [
        PrimaryButton('Ajouter un membre', onPressed: () => _add(context)),
      ],
      children: [
        const GroupTitle('Membres'),
        RowList(
          children: [
            for (final m in s.members)
              AlimoRow(
                leading: const RowMark(Icons.person_outline),
                title: m.name,
                subtitle: m.organizer ? 'Organisateur' : 'Membre',
              ),
          ],
        ),
        const GroupTitle('Espaces du foyer'),
        RowList(
          children: [
            AlimoRow(
              leading: const RowMark(Icons.kitchen_outlined),
              title: 'Inventaire',
              subtitle:
                  '${s.lots.length} aliment${s.lots.length > 1 ? 's' : ''}',
              onTap: () => goTab(context, 1),
            ),
            AlimoRow(
              leading: const RowMark(Icons.shopping_basket_outlined),
              title: 'Liste de courses',
              subtitle:
                  '${s.shopping.length} article${s.shopping.length > 1 ? 's' : ''}',
              onTap: () => goTab(context, 3),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _add(BuildContext context) async {
    final scope = AppScope.of(context);
    final name = TextEditingController();
    String? error;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Ajouter un membre local',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Nom affiché',
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
            ),
          ),
          if (error != null) Note(error!, warm: true),
          sheetButtons(
            context,
            onSave: () {
              if (name.text.trim().isEmpty) {
                return setState(() => error = 'Indique un nom.');
              }
              Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
    );
    if (ok == true) await scope.action.addMember(name.text);
  }
}
