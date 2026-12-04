import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/zone_prices.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

// Spec 023 · Consentements et transparence : ce qu'Alimo garde, où, combien
// de temps, et ce qui demande l'accord de la personne. Détail complet :
// docs/operations/REGISTRE.md.

/// Demande, la première fois, l'accord pour la lecture par IA (texte dicté,
/// ticket, photo d'étiquette). Sans accord, l'app garde ses règles locales.
Future<bool> ensureAiConsent(BuildContext context) async {
  final account = AppScope.of(context).account;
  if (!account.signedIn) return false;
  if (account.aiConsent case final answer?) return answer;
  final yes = await showAlimoSheet<bool>(
    context,
    title: 'Lire avec l’IA ?',
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pour lire ce texte ou cette photo, Alimo l’envoie à son serveur, qui le transmet au '
          'service d’IA de Cloudflare (Workers AI) le temps de la lecture. Alimo ne garde ni '
          'le texte ni la photo. Sans IA, l’app utilise ses propres règles, un peu moins '
          'précises.',
          style: AlimoText.body.copyWith(fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 6),
        Text(
          'Ce choix se change dans Profil › Confidentialité.',
          style: AlimoText.small,
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          'Accepter',
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 8),
        OutlineAction(
          'Non merci',
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  );
  if (yes == null) return false;
  await account.setAiConsent(on: yes);
  return yes;
}

/// Profil › Confidentialité : l'accord pour l'IA, modifiable à tout moment.
class AiConsentRow extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final account = AppScope.of(context).account;
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) => AlimoRow(
        leading: const RowMark(Icons.auto_awesome_outlined),
        title: 'Lecture par IA',
        subtitle: !account.signedIn
            ? 'Avec un compte : tickets, dictées et étiquettes lus par l’IA'
            : account.aiConsent == true
            ? 'Acceptée le ${fmtDate(account.aiConsentAt)} · rien n’est conservé'
            : 'Refusée ou pas encore demandée · règles locales',
        chevron: false,
        trailing: Switch(
          value: account.aiConsent ?? false,
          activeTrackColor: AlimoColors.forest,
          onChanged: account.signedIn
              ? (on) => account.setAiConsent(on: on)
              : null,
        ),
      ),
    );
  }
}

/// Ce qu'Alimo garde, où et combien de temps.
class PrivacyView extends StatelessWidget {
  const new({super.key});

  static const List<(IconData, String, String)> _rows = [
    (
      Icons.phone_iphone_outlined,
      'Sur ce téléphone',
      'Stock, listes, repas, prix, profils alimentaires. Tant que tu gardes l’app ; « Supprimer mon compte » efface tout.',
    ),
    (
      Icons.cloud_outlined,
      'Sur le serveur, avec un compte',
      'La mémoire du foyer pour la partager et la sauvegarder (hébergée en Europe chez Neon), et le journal des changements, gardé 12 mois.',
    ),
    (
      Icons.lock_outline,
      'Profils privés',
      'L’objectif et ce qu’une personne évite restent sur le téléphone. Les allergies sont partagées avec le foyer, pour des repas sûrs.',
    ),
    (
      Icons.health_and_safety_outlined,
      'Allergies et régimes',
      'Enregistrés seulement après ton accord sur le profil ; « Effacer ces informations » les retire.',
    ),
    (
      Icons.insights_outlined,
      'Statistiques anonymes',
      'Des compteurs par jour, sans nom ni contenu, gardés 400 jours ; les erreurs de l’app, 90 jours. Désactivables.',
    ),
    (
      Icons.auto_awesome_outlined,
      'Lecture par IA',
      'Seulement avec ton accord : le texte ou la photo est lu puis oublié.',
    ),
    (
      Icons.place_outlined,
      'Prix de ma zone',
      'Seulement si tu l’acceptes : les prix de tes tickets, la date, le magasin et ton département, sans nom. Gardés 24 mois, retirables à tout moment.',
    ),
    (
      Icons.public,
      'Sources publiques',
      'Open Food Facts, Open Prices et RappelConso sont consultés avec un code-barres, jamais avec ce qui te concerne.',
    ),
  ];

  @override
  Widget build(BuildContext context) => AlimoScreen(
    header: 'Confidentialité',
    title: 'Tes données',
    subtitle: 'Ce qu’Alimo garde, où, et combien de temps.',
    children: [
      RowList(
        children: [
          for (final (icon, title, text) in _rows)
            AlimoRow(
              leading: RowMark(icon),
              title: title,
              subtitle: text,
              chevron: false,
            ),
        ],
      ),
      const SizedBox(height: 10),
      RowList(
        children: [
          AlimoRow(
            leading: const RowMark(Icons.place_outlined),
            title: 'Prix de ma zone',
            subtitle: 'Partager mes prix, ou les retirer',
            onTap: () => push<void>(context, const ZonePricesView()),
          ),
          AlimoRow(
            leading: const RowMark(Icons.download_outlined),
            title: 'Récupérer ou supprimer mes données',
            subtitle: 'Dans Mon compte',
            onTap: () => push<void>(context, const AccountView()),
          ),
        ],
      ),
    ],
  );
}
