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
              if (account.organizer)
                ActionPair(
                  OutlineAction('Rejoindre', onPressed: () => _join(context)),
                  PrimaryButton('Inviter', onPressed: () => _invite(context)),
                )
              else
                OutlineAction(
                  'Rejoindre un autre foyer',
                  onPressed: () => _join(context),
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
        if (online) ...[
          if (account.readOnly)
            const Note(
              'Tu as un accès en lecture : tu vois le stock et les listes du foyer, sans les modifier.',
              warm: true,
            ),
          const GroupTitle('Comptes du foyer'),
          const _Roster(),
        ],
        const GroupTitle('Personnes et allergies'),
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
    final readOnly = await showAlimoSheet<bool>(
      context,
      title: 'Inviter quelqu’un',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.edit_outlined),
                title: 'Membre',
                subtitle:
                    'Ajoute, utilise et range les aliments, fait les courses',
                onTap: () => Navigator.of(context).pop(false),
              ),
              AlimoRow(
                leading: const RowMark(Icons.visibility_outlined),
                title: 'Lecture seule',
                subtitle: 'Voit le stock et les listes, sans rien modifier',
                onTap: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ],
      ),
    );
    if (readOnly == null || !context.mounted) return;
    String code;
    try {
      code = await account.invite(readOnly: readOnly);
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
            'Donne ce code à la personne. Elle le saisit dans Mon foyer › Rejoindre. Valable 7 jours, une seule fois${readOnly ? ', en lecture seule' : ''}.',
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

/// Les comptes qui partagent le foyer, avec leur rôle (spec 013).
class _Roster extends StatefulWidget {
  const new();

  @override
  State<_Roster> createState() => _RosterState();
}

class _RosterState extends State<_Roster> {
  late Future<List<HouseholdMember>> _members = AppScope.of(context).account
      .roster();

  void _reload() =>
      setState(() => _members = AppScope.of(context).account.roster());

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _members,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Note('Chargement des membres…');
      }
      if (snap.hasError) {
        return Note(
          snap.error is ApiError
              ? (snap.error! as ApiError).message
              : 'Les membres ne sont pas disponibles pour l’instant.',
        );
      }
      final members = snap.data!;
      final account = AppScope.of(context).account;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowList(
            children: [
              for (final m in members)
                AlimoRow(
                  leading: RowMark(
                    m.role == 'organisateur'
                        ? Icons.star_outline
                        : m.role == 'lecture'
                        ? Icons.visibility_outlined
                        : Icons.person_outline,
                  ),
                  title: [
                    if (m.name.isEmpty) 'Sans nom' else m.name,
                    if (m.me) '(toi)',
                  ].join(' '),
                  subtitle: m.me
                      ? '${m.roleLabel} · touche pour changer ton nom'
                      : m.roleLabel,
                  onTap: m.me
                      ? () => _rename(context, m)
                      : account.organizer
                      ? () => _manage(context, m, members)
                      : null,
                ),
            ],
          ),
          if (members.length > 1)
            QuietLink('Quitter ce foyer', onTap: () => _leave(context)),
        ],
      );
    },
  );

  Future<void> _run(Future<void> Function() f, String done) async {
    try {
      await f();
      if (mounted) toast(context, done);
      _reload();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _rename(BuildContext context, HouseholdMember m) async {
    final account = AppScope.of(context).account;
    final name = TextEditingController(text: m.name);
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Ton nom dans le foyer',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Nom affiché',
            TextField(
              controller: name,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
            ),
          ),
          Text(
            'Les autres membres voient ce nom, jamais ton adresse e-mail.',
            style: AlimoText.small,
          ),
          sheetButtons(context, onSave: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (ok == true) {
      await _run(() => account.setMyName(name.text), 'Nom enregistré');
    }
  }

  Future<void> _manage(
    BuildContext context,
    HouseholdMember m,
    List<HouseholdMember> all,
  ) async {
    final account = AppScope.of(context).account;
    final choice = await showAlimoSheet<String>(
      context,
      title: m.name.isEmpty ? 'Ce membre' : m.name,
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowList(
            children: [
              for (final (role, label, hint) in const [
                ('organisateur', 'Organisateur', 'Invite, gère les rôles'),
                ('membre', 'Membre', 'Modifie le stock et les listes'),
                ('lecture', 'Lecture seule', 'Voit sans modifier'),
              ])
                AlimoRow(
                  title: label,
                  subtitle: hint,
                  trailing: m.role == role
                      ? const Icon(Icons.check, color: AlimoColors.forest)
                      : null,
                  chevron: false,
                  onTap: () => Navigator.of(context).pop(role),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.of(context).pop('remove'),
            child: Text(
              'Retirer du foyer',
              style: AlimoText.label.copyWith(color: AlimoColors.peachText),
            ),
          ),
        ],
      ),
    );
    if (choice == null || choice == m.role || !context.mounted) return;
    if (choice == 'remove') {
      await _run(() => account.removeMember(m.id), 'Membre retiré du foyer');
    } else {
      await _run(() => account.setRole(m.id, choice), 'Rôle mis à jour');
    }
  }

  Future<void> _leave(BuildContext context) async {
    final account = AppScope.of(context).account;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Quitter ce foyer ?',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tu ne verras plus le stock ni les listes de ce foyer. Ce téléphone garde ce qu’il contient et repart dans un foyer à toi.',
            style: AlimoText.small,
          ),
          sheetButtons(
            context,
            save: 'Quitter',
            onSave: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok == true) await _run(account.leave, 'Tu as quitté le foyer');
  }
}
