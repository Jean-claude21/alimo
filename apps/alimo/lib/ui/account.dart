import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum _Mode { create, signIn }

/// Compte et synchronisation du foyer (Neon Auth via l'API, décisions 0003 et
/// 0010). Sans compte, l'app marche sur ce téléphone seulement.
class AccountView extends StatefulWidget {
  const new({this.signIn = false, super.key});
  final bool signIn;

  @override
  State<AccountView> createState() => _AccountViewState();
}

class _AccountViewState extends State<AccountView> {
  late _Mode mode = widget.signIn ? _Mode.signIn : _Mode.create;
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit(AccountService account) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (mode == _Mode.create) {
        await account.signUp(email.text, password.text, name: name.text);
      } else {
        await account.signIn(email.text, password.text);
      }
      if (!mounted) return;
      await account.action.start();
      if (!mounted) return;
      toast(context, 'Connecté. Ton foyer est synchronisé.');
      Navigator.of(context).maybePop();
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).account;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => account.signedIn
          ? _signedIn(context, account)
          : _form(context, account),
    );
  }

  Widget _form(BuildContext context, AccountService account) {
    final create = mode == _Mode.create;
    return AlimoScreen(
      header: 'Compte',
      title: create ? 'Créer ton compte' : 'Se connecter',
      subtitle: 'Ton foyer est sauvegardé en ligne et se retrouve sur tes autres téléphones et chez les membres que tu invites.',
      actions: [
        PrimaryButton(
          busy
              ? 'Un instant…'
              : create
              ? 'Créer le compte'
              : 'Se connecter',
          onPressed: busy ? null : () => _submit(account),
        ),
      ],
      children: [
        Segmented<_Mode>(
          values: _Mode.values,
          selected: mode,
          label: (m) =>
              m == _Mode.create ? 'Créer un compte' : 'J’ai un compte',
          onChanged: (m) => setState(() {
            mode = m;
            error = null;
          }),
        ),
        const SizedBox(height: 14),
        if (create)
          FieldLabel(
            'Prénom',
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.givenName],
            ),
          ),
        FieldLabel(
          'E-mail',
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
          ),
        ),
        FieldLabel(
          'Mot de passe (8 caractères au moins)',
          TextField(
            controller: password,
            obscureText: true,
            autofillHints: [
              if (create) AutofillHints.newPassword else AutofillHints.password,
            ],
            onSubmitted: (_) => busy ? null : _submit(account),
          ),
        ),
        if (error != null) Note(error!, warm: true),
      ],
    );
  }

  Widget _signedIn(BuildContext context, AccountService account) {
    final u = account.user!;
    final status = switch (account.status) {
      SyncStatus.synced =>
        account.lastSync == null
            ? 'Synchronisé'
            : 'Synchronisé à ${TimeOfDay.fromDateTime(account.lastSync!).format(context)}',
      SyncStatus.syncing => 'Synchronisation…',
      SyncStatus.offline =>
        'Hors ligne : les changements partiront au retour du réseau',
      SyncStatus.error => 'Synchronisation interrompue, nouvel essai bientôt',
      SyncStatus.tooLarge =>
        'Mémoire du foyer trop lourde : retire quelques photos de recettes',
      SyncStatus.off => 'Pas encore synchronisé',
    };
    return AlimoScreen(
      header: 'Compte',
      title: u.name?.isNotEmpty == true ? u.name! : 'Mon compte',
      subtitle: u.email,
      actions: [
        OutlineAction('Se déconnecter', onPressed: () => _signOut(account)),
      ],
      children: [
        RowList(
          children: [
            AlimoRow(
              leading: Icon(
                account.status == SyncStatus.synced
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_sync_outlined,
              ),
              title: 'Foyer en ligne',
              subtitle: status,
              onTap: account.pull,
            ),
            AlimoRow(
              leading: const RowMark(Icons.group_outlined),
              title: 'Membres',
              subtitle:
                  '${account.members} personne${account.members > 1 ? 's' : ''} dans ce foyer',
            ),
          ],
        ),
        const GroupTitle('Mes données'),
        RowList(
          children: [
            AlimoRow(
              leading: const RowMark(Icons.download_outlined),
              title: 'Récupérer mes données',
              subtitle: 'Tout ce qu’Alimo garde sur toi, en JSON',
              onTap: () => _export(account),
            ),
            AlimoRow(
              leading: const RowMark(Icons.delete_outline, peach: true),
              tone: RowTone.alert,
              title: 'Supprimer mon compte',
              subtitle: 'Définitif : compte, foyer en ligne et ce téléphone',
              onTap: () => _delete(account),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _export(AccountService account) async {
    String json;
    try {
      json = await account.exportData();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
      return;
    }
    if (!mounted) return;
    await showAlimoSheet<void>(
      context,
      title: 'Mes données',
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ton compte, tes foyers, leur mémoire et l’historique de tes changements (${(json.length / 1024).ceil()} Ko). Copie-les pour les garder ou les transmettre.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            'Copier mes données',
            icon: Icons.copy_outlined,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (context.mounted) {
                Navigator.of(context).pop();
                toast(context, 'Données copiées');
              }
            },
          ),
          const SizedBox(height: 6),
          OutlineAction('Fermer', onPressed: () => Navigator.of(context).pop()),
        ],
      ),
    );
  }

  Future<void> _delete(AccountService account) async {
    final confirm = TextEditingController();
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Supprimer ton compte ?',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'C’est définitif. Ton compte et ton foyer en ligne sont supprimés ; si d’autres membres partagent ton foyer, ils le gardent sans toi. Ce téléphone est effacé aussi. Récupère d’abord tes données si tu veux les garder.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 10),
          FieldLabel(
            'Tape SUPPRIMER pour confirmer',
            TextField(
              controller: confirm,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
            ),
          ),
          sheetButtons(
            context,
            save: 'Supprimer définitivement',
            onSave: confirm.text.trim().toUpperCase() == 'SUPPRIMER'
                ? () => Navigator.of(context).pop(true)
                : null,
          ),
        ],
      ),
    );
    confirm.dispose();
    if (ok != true || !mounted) return;
    try {
      await account.deleteAccount();
      if (!mounted) return;
      toast(context, 'Compte supprimé. Ce téléphone est effacé.');
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _signOut(AccountService account) async {
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Se déconnecter ?',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ce téléphone garde ce qu’il connaît, mais ne se synchronise plus jusqu’à la prochaine connexion.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 12),
          sheetButtons(
            context,
            save: 'Se déconnecter',
            onSave: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok == true) await account.signOut();
  }
}
