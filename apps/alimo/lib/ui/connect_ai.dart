import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _mono = ['Menlo', 'Courier New', 'Courier'];

// Spec 025 · Connecter mon IA : un jeton personnel donne à l'IA de la
// personne (client MCP) l'accès au foyer : stock, dates, liste, semaine,
// équipement, profils. En lecture seule, ou en lecture et écriture.

/// Profil › Connecter mon IA.
class ConnectAiView extends StatefulWidget {
  const new({super.key});

  @override
  State<ConnectAiView> createState() => _ConnectAiViewState();
}

class _ConnectAiViewState extends State<ConnectAiView> {
  Future<List<AiToken>>? _tokens;
  AiToken? _fresh;

  void _load(AccountService account) {
    _tokens = account.aiTokens();
  }

  Future<void> _create(AccountService account) async {
    final name = TextEditingController(text: 'Mon IA');
    var write = true;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Nouveau jeton',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Nom (pour le reconnaître)',
            TextField(controller: name, maxLength: 40),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: write,
            activeTrackColor: AlimoColors.forest,
            title: Text('Peut modifier le foyer', style: AlimoText.label),
            subtitle: Text(
              write
                  ? 'Ajouter des aliments, des courses, un achat, prévoir un repas'
                  : 'Lecture seule : l’IA consulte sans rien changer',
              style: AlimoText.small,
            ),
            onChanged: (v) => setState(() => write = v),
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            'Créer le jeton',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    final label = name.text.trim();
    name.dispose();
    if (ok != true || !mounted) return;
    try {
      final t = await account.createAiToken(
        label.isEmpty ? 'Mon IA' : label,
        write: write,
      );
      if (!mounted) return;
      setState(() {
        _fresh = t;
        _load(account);
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      toast(
        context,
        e.code == 'too_many'
            ? '10 jetons au plus : révoque-en un d’abord.'
            : 'Connexion impossible. Réessaie plus tard.',
      );
    }
  }

  Future<void> _revoke(AccountService account, AiToken t) async {
    final yes = await showAlimoSheet<bool>(
      context,
      title: 'Révoquer « ${t.name} » ?',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'L’IA qui utilise ce jeton perd l’accès au foyer tout de suite. Ce qu’elle a déjà fait reste.',
            style: AlimoText.body.copyWith(fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            'Révoquer',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 8),
          OutlineAction(
            'Annuler',
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      await account.revokeAiToken(t.id);
      if (!mounted) return;
      setState(() {
        if (_fresh?.id == t.id) _fresh = null;
        _load(account);
      });
      toast(context, 'Jeton « ${t.name} » révoqué');
    } on ApiError {
      if (mounted) toast(context, 'Connexion impossible. Réessaie plus tard.');
    }
  }

  void _copy(String text, String what) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    toast(context, '$what copié');
  }

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).account;
    if (account.signedIn && _tokens == null) _load(account);
    return AlimoScreen(
      header: 'Profil',
      title: 'Connecter mon IA',
      subtitle: 'Ton assistant lit et met à jour ta cuisine.',
      children: [
        const Note(
          'Avec un jeton, une IA compatible MCP (Claude Code, Claude Desktop, Cursor…) voit ce que '
          'tu as en cuisine, les dates, la liste, la semaine, l’équipement et les allergies du foyer, '
          'pour proposer des repas faisables. Avec l’écriture, elle peut aussi ranger des aliments, '
          'remplir la liste, noter un achat et ses prix ou prévoir un repas : l’app le reprend en '
          'moins d’une minute.',
        ),
        if (!account.signedIn) ...[
          const Note(
            'La connexion passe par ton compte : connecte-toi d’abord.',
            warm: true,
          ),
          OutlineAction(
            'Créer un compte ou me connecter',
            onPressed: () => push<void>(context, const AccountView()),
          ),
        ] else ...[
          if (_fresh case final t?) ...[
            const GroupTitle('Ton nouveau jeton'),
            _Secret(
              token: t.token ?? '',
              onCopy: () => _copy(t.token ?? '', 'Jeton'),
            ),
            const Note(
              'Copie-le maintenant : il ne sera plus jamais affiché. Garde-le comme un mot de passe.',
              warm: true,
            ),
          ],
          const GroupTitle('Adresse du serveur'),
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.link),
                title: account.mcpUrl,
                subtitle: 'Serveur MCP d’Alimo · Streamable HTTP',
                trailing: IconButton(
                  tooltip: 'Copier l’adresse',
                  icon: const Icon(Icons.copy_outlined, size: 20),
                  onPressed: () => _copy(account.mcpUrl, 'Adresse'),
                ),
                chevron: false,
              ),
            ],
          ),
          const GroupTitle('Mes jetons'),
          FutureBuilder<List<AiToken>>(
            future: _tokens,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Note('Chargement…');
              }
              if (snap.hasError) {
                return const Note(
                  'Connexion impossible. Réessaie plus tard.',
                  warm: true,
                );
              }
              final tokens = snap.data ?? const <AiToken>[];
              if (tokens.isEmpty) {
                return const Note('Aucun jeton pour l’instant.');
              }
              return RowList(
                children: [
                  for (final t in tokens)
                    AlimoRow(
                      leading: RowMark(
                        t.write ? Icons.edit_note : Icons.visibility_outlined,
                      ),
                      title: t.name,
                      subtitle: [
                        '${t.prefix}…',
                        if (t.write) 'lecture et écriture' else 'lecture',
                        if (t.lastUsedAt case final d?)
                          'utilisé le ${fmtDate(d)}'
                        else
                          'jamais utilisé',
                      ].join(' · '),
                      trailing: TextButton(
                        onPressed: () => _revoke(account, t),
                        child: Text(
                          'Révoquer',
                          style: AlimoText.label.copyWith(
                            color: AlimoColors.peachText,
                          ),
                        ),
                      ),
                      chevron: false,
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          PrimaryButton('Créer un jeton', onPressed: () => _create(account)),
          const GroupTitle('Brancher Claude Code'),
          _Snippet(
            'claude mcp add --transport http alimo ${account.mcpUrl} '
            '--header "Authorization: Bearer <ton jeton>"',
            onCopy: _copy,
          ),
          const GroupTitle('Autres clients MCP'),
          _Snippet(
            '{\n  "mcpServers": {\n    "alimo": {\n      "type": "http",\n'
            '      "url": "${account.mcpUrl}",\n'
            '      "headers": { "Authorization": "Bearer <ton jeton>" }\n'
            '    }\n  }\n}',
            onCopy: _copy,
          ),
          Text(
            'Le jeton agit avec ton rôle dans le foyer : en lecture seule dans le foyer, il ne modifie '
            'rien. Valable un an, révocable ici à tout moment. Les connecteurs qui exigent une '
            'connexion OAuth (comme ceux du site claude.ai) ne sont pas encore pris en charge.',
            style: AlimoText.small,
          ),
        ],
      ],
    );
  }
}

class _Secret extends StatelessWidget {
  const new({required this.token, required this.onCopy});
  final String token;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: AlimoColors.surface,
      borderRadius: BorderRadius.circular(AlimoRadius.list),
      border: Border.all(color: AlimoColors.forest, width: 1.2),
    ),
    child: Row(
      children: [
        Expanded(
          child: SelectableText(
            token,
            style: AlimoText.label.copyWith(
              fontFamily: 'monospace',
              fontFamilyFallback: _mono,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Copier le jeton',
          icon: const Icon(Icons.copy_outlined),
          onPressed: onCopy,
        ),
      ],
    ),
  );
}

class _Snippet extends StatelessWidget {
  const new(this.code, {required this.onCopy});
  final String code;
  final void Function(String text, String what) onCopy;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: AlimoColors.sage,
      borderRadius: BorderRadius.circular(AlimoRadius.note),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SelectableText(
            code,
            style: AlimoText.small.copyWith(
              fontFamily: 'monospace',
              fontFamilyFallback: _mono,
              color: AlimoColors.sageText,
              height: 1.4,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Copier',
          icon: const Icon(Icons.copy_outlined, size: 18),
          onPressed: () => onCopy(code, 'Exemple'),
        ),
      ],
    ),
  );
}
