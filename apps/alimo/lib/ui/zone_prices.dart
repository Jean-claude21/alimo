import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

// Spec 018 · Prix de ma zone : partager les prix de ses tickets pour son
// département, et voir ce que paient les autres foyers autour. Accord
// explicite, retrait à tout moment, rien de nominatif.

/// Profil › Confidentialité › Prix de ma zone.
class ZonePricesView extends StatefulWidget {
  const new({super.key});

  @override
  State<ZonePricesView> createState() => _ZonePricesViewState();
}

class _ZonePricesViewState extends State<ZonePricesView> {
  final _postal = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _postal.dispose();
    super.dispose();
  }

  Future<void> _turnOn(AccountService account) async {
    final zone = _postal.text.trim().isEmpty && account.priceZone != null
        ? account.priceZone
        : departementOf(_postal.text);
    if (zone == null) {
      return setState(
        () => _error = 'Indique un code postal français, par exemple 93200.',
      );
    }
    setState(() => _error = null);
    await account.setPriceSharing(on: true, zone: zone);
    // Les achats chiffrés des 30 derniers jours partent aussi.
    if (!mounted) return;
    final scope = AppScope.of(context);
    final since = scope.now.subtract(const Duration(days: 30));
    for (final p in scope.state.purchases.where((p) => p.date.isAfter(since))) {
      unawaited(account.contributePurchase(p));
    }
  }

  Future<void> _withdraw(AccountService account) async {
    final yes = await showAlimoSheet<bool>(
      context,
      title: 'Retirer mes prix ?',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tous les prix que tu as partagés sont effacés du serveur. Le partage s’arrête aussi.',
            style: AlimoText.body.copyWith(fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            'Retirer mes prix',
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
    setState(() => _busy = true);
    try {
      final n = await account.withdrawPrices();
      await account.setPriceSharing(on: false);
      if (!mounted) return;
      toast(
        context,
        n == 0
            ? 'Aucun prix partagé à retirer'
            : '$n prix retiré${n > 1 ? 's' : ''}',
      );
    } on ApiError {
      if (mounted) toast(context, 'Connexion impossible. Réessaie plus tard.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).account;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => AlimoScreen(
        header: 'Confidentialité',
        title: 'Prix de ma zone',
        subtitle: 'Ce que paient les foyers de ton département.',
        children: [
          const Note(
            'Quand tu valides des courses ou un ticket chiffré, Alimo peut envoyer les prix '
            'des articles, la date, le magasin et ton département. Ni ton nom, ni ton adresse, '
            'ni ce que tu as en cuisine. Un prix n’est montré qu’une fois relevé par 3 foyers '
            'différents, pour que personne ne soit reconnaissable.',
          ),
          if (!account.signedIn) ...[
            const Note(
              'Le partage demande un compte : c’est lui qui permet de retirer tes prix plus tard.',
              warm: true,
            ),
            OutlineAction(
              'Créer un compte ou me connecter',
              onPressed: () => push<void>(context, const AccountView()),
            ),
          ] else ...[
            RowList(
              children: [
                AlimoRow(
                  leading: const RowMark(Icons.place_outlined),
                  title: account.priceSharing
                      ? 'Partage actif · département ${account.priceZone}'
                      : 'Partage arrêté',
                  subtitle: account.priceSharing
                      ? 'Accepté le ${fmtDate(account.priceSharingAt)} · prix gardés 24 mois'
                      : 'Tes prix restent sur ton téléphone',
                  chevron: false,
                  trailing: Switch(
                    value: account.priceSharing,
                    activeTrackColor: AlimoColors.forest,
                    onChanged: _busy
                        ? null
                        : (on) => on
                              ? _turnOn(account)
                              : account.setPriceSharing(on: false),
                  ),
                ),
              ],
            ),
            if (!account.priceSharing)
              FieldLabel(
                account.priceZone == null
                    ? 'Ton code postal'
                    : 'Ton code postal (département ${account.priceZone})',
                TextField(
                  controller: _postal,
                  keyboardType: TextInputType.number,
                  maxLength: 5,
                  autofillHints: const [AutofillHints.postalCode],
                  decoration: InputDecoration(
                    errorText: _error,
                    counterText: '',
                  ),
                  onSubmitted: (_) => _turnOn(account),
                ),
              ),
            if (!account.priceSharing) ...[
              const SizedBox(height: 6),
              PrimaryButton(
                'Partager mes prix',
                onPressed: () => _turnOn(account),
              ),
            ],
            const SizedBox(height: 10),
            OutlineAction(
              _busy ? 'Retrait…' : 'Retirer tous mes prix partagés',
              onPressed: _busy ? null : () => _withdraw(account),
            ),
            Text(
              'Seul le département est gardé, jamais le code postal. Arrêter le partage '
              'n’efface pas ce qui a été envoyé : « Retirer » le fait.',
              style: AlimoText.small,
            ),
          ],
        ],
      ),
    );
  }
}

/// Dans la fiche d'un prix : la médiane de la zone, si 3 foyers l'ont
/// relevée.
class ZonePriceSection extends StatefulWidget {
  const new({required this.name, super.key});
  final String name;

  @override
  State<ZonePriceSection> createState() => _ZonePriceSectionState();
}

class _ZonePriceSectionState extends State<ZonePriceSection> {
  late final Future<List<ZonePrice>?> _prices = AppScope.of(context).account
      .zonePrices(widget.name);

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).account;
    if (!account.signedIn || account.priceZone == null) {
      return RowList(
        children: [
          AlimoRow(
            leading: const RowMark(Icons.place_outlined),
            title: 'Voir les prix de ma zone',
            subtitle: 'En partageant les tiens, sans nom ni adresse',
            onTap: () => push<void>(context, const ZonePricesView()),
          ),
        ],
      );
    }
    return FutureBuilder(
      future: _prices,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Note('Recherche des prix de ta zone…');
        }
        final prices = snap.data;
        if (prices == null) {
          return const Note(
            'Les prix de ta zone ne sont pas joignables pour l’instant.',
          );
        }
        if (prices.isEmpty) {
          return Note(
            'Pas encore assez de foyers du ${account.priceZone} pour ce produit : il en faut 3.',
          );
        }
        return RowList(
          children: [
            for (final p in prices)
              AlimoRow(
                leading: const RowMark(Icons.place_outlined),
                title:
                    '${fmtEuro(p.medianCents)} / ${p.per} · département ${account.priceZone}',
                subtitle:
                    'La moitié des prix entre ${fmtEuro(p.lowCents)} et ${fmtEuro(p.highCents)} · ${p.contributors} foyers${p.stores > 1 ? ', ${p.stores} magasins' : ''} · 90 jours',
                chevron: false,
              ),
          ],
        );
      },
    );
  }
}
