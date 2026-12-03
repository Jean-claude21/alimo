import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

/// Planches 12.3 et 12.4 · Mon foyer. En ligne (compte), on invite par un
/// code de 8 caractères (spec 013) ; sans compte, membres sur ce téléphone.
class HouseholdView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    final account = scope.account;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => _build(context, scope, s, account),
    );
  }

  Widget _build(
    BuildContext context,
    AppScope scope,
    Household s,
    AccountService account,
  ) {
    final online = account.signedIn && account.householdId != null;
    return AlimoScreen(
      header: 'Mon foyer',
      title: 'Mon foyer',
      subtitle: online
          ? '${account.members} personne${account.members > 1 ? 's' : ''} partagent ce foyer en ligne.'
          : 'Les membres sont enregistrés sur ce téléphone.',
      actions: online
          ? [
              ActionPair(
                OutlineAction('Rejoindre', onPressed: () => _join(context)),
                PrimaryButton('Inviter', onPressed: () => _invite(context)),
              ),
            ]
          : [
              PrimaryButton(
                'Ajouter un membre',
                onPressed: () => _add(context),
              ),
            ],
      children: [
        if (!online) ...[
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.cloud_outlined),
                title: 'Partager en ligne',
                subtitle: 'Crée un compte pour inviter les membres du foyer',
                onTap: () => push<void>(context, const AccountView()),
              ),
            ],
          ),
        ],
        const GroupTitle('Membres et allergies'),
        RowList(
          children: [
            for (final m in s.members)
              AlimoRow(
                leading: const RowMark(Icons.person_outline),
                title: m.name,
                subtitle:
                    '${m.organizer ? 'Organisateur' : 'Membre'} · ${profileSummary(m.profile, scope.rules)}',
                onTap: () =>
                    push<void>(context, FoodProfileView(memberId: m.id)),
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

  Future<void> _invite(BuildContext context) async {
    final account = AppScope.of(context).account;
    String code;
    try {
      code = await account.invite();
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
      return;
    }
    if (!context.mounted) return;
    await showAlimoSheet<void>(
      context,
      title: 'Code d’invitation',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(
            '${code.substring(0, 4)} ${code.substring(4)}',
            textAlign: TextAlign.center,
            style: AlimoText.screenTitle.copyWith(letterSpacing: 4),
          ),
          const SizedBox(height: 10),
          Text(
            'Donne ce code à la personne. Elle le saisit dans Mon foyer › Rejoindre. Valable 7 jours, une seule fois.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 12),
          PrimaryButton('Fermer', onPressed: () => Navigator.of(context).pop()),
        ],
      ),
    );
  }

  Future<void> _join(BuildContext context) async {
    final account = AppScope.of(context).account;
    final code = TextEditingController();
    String? error;
    var busy = false;
    await showAlimoSheet<void>(
      context,
      title: 'Rejoindre un foyer',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Code reçu',
            TextField(
              controller: code,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
            ),
          ),
          Text(
            'Ce que tu as noté ici rejoint le foyer partagé.',
            style: AlimoText.small,
          ),
          if (error != null) Note(error!, warm: true),
          sheetButtons(
            context,
            save: busy ? 'Un instant…' : 'Rejoindre',
            onSave: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    try {
                      await account.join(code.text.replaceAll(' ', ''));
                      if (context.mounted) Navigator.of(context).pop();
                    } on ApiError catch (e) {
                      setState(() {
                        busy = false;
                        error = e.message;
                      });
                    }
                  },
          ),
        ],
      ),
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
