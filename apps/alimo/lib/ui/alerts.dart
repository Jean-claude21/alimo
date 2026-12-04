import 'package:alimo/app/phone_alerts.dart';
import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/calendar.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Planche 07.1 · Centre Alertes.
class AlertsView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final soon = scope.soon;
    final reminders = [
      for (final l in scope.state.lots)
        for (final e in l.events)
          if (e.reminder != null) (l, e),
    ]..sort((a, b) => a.$2.reminder!.compareTo(b.$2.reminder!));
    return AlimoScreen(
      header: 'Alertes',
      title: 'Alertes et rappels',
      subtitle: 'Retrouve les dates de tes lots et les fiches publiques.',
      children: [
        const GroupTitle('Dates alimentaires'),
        if (soon.isEmpty)
          const Note('Aucune date proche dans ta cuisine.')
        else
          RowList(
            children: [
              for (final l in soon)
                AlimoRow(
                  tone: RowTone.alert,
                  leading: FoodThumb.lot(l),
                  title: l.name,
                  subtitle:
                      '${dateStatus(l, scope.now) == DateStatus.expired ? 'Dépassée · ' : ''}${deadlineShort(l)} · ${l.spot.isEmpty ? l.zone.label : l.spot}',
                  onTap: () => push<void>(context, LotDetailView(lotId: l.id)),
                ),
            ],
          ),
        const GroupTitle('Rappels personnels'),
        RowList(
          children: [
            for (final (l, e) in reminders)
              AlimoRow(
                leading: FoodThumb.lot(l),
                title: l.name,
                subtitle:
                    '${fmtDate(e.reminder)} · Vérifier le lot après l’opération « ${e.type.label.toLowerCase()} »',
                onTap: () => push<void>(context, LotDetailView(lotId: l.id)),
              ),
            AlimoRow(
              leading: const RowMark(Icons.tune),
              title: 'Réglages des alertes',
              subtitle: 'Anticipation et heure',
              onTap: () => push<void>(context, const AlertSettingsView()),
            ),
          ],
        ),
        if (scope.state.alerts.showRecalls) ...[
          const GroupTitle('Rappels sanitaires'),
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.qr_code_scanner),
                title: 'RappelConso',
                subtitle: 'Avis officiels et recherche par code-barres',
                onTap: () => push<void>(context, const RecallsView()),
              ),
            ],
          ),
        ],
        const SizedBox(height: 4),
        QuietLink(
          'Voir les dates dans le calendrier',
          onTap: () => push<void>(context, const CalendarView()),
        ),
        QuietLink(
          'Comprendre DLC et DDM',
          onTap: () => showAlimoSheet<void>(
            context,
            title: 'DLC et DDM',
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'DLC, « à consommer jusqu’au » : au-delà, le produit peut être dangereux. On ne le consomme pas.',
                  style: AlimoText.body,
                ),
                const SizedBox(height: 8),
                Text(
                  'DDM, « à consommer de préférence avant » : au-delà, le goût ou la texture peuvent changer, mais le produit reste consommable si l’emballage est intact.',
                  style: AlimoText.body,
                ),
                const SizedBox(height: 8),
                Text('Source : DGCCRF.', style: AlimoText.small),
                const SizedBox(height: 12),
                PrimaryButton(
                  'Fermer',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Planche 07.2 · Réglages. Les notifications système arrivent avec la
/// spec 006 ; ces réglages pilotent déjà les alertes dans l'app.
class AlertSettingsView extends StatefulWidget {
  const new({super.key});
  @override
  State<AlertSettingsView> createState() => _AlertSettingsViewState();
}

class _AlertSettingsViewState extends State<AlertSettingsView> {
  AlertSettings? s;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final v = s ??= scope.state.alerts;
    return AlimoScreen(
      header: 'Alertes',
      title: 'Réglages',
      subtitle: 'Choisis quand une date devient « à utiliser bientôt ».',
      actions: [
        PrimaryButton(
          'Enregistrer',
          onPressed: () async {
            await scope.action.saveAlertSettings(v);
            if (context.mounted) {
              toast(context, 'Réglages enregistrés');
              Navigator.of(context).pop();
            }
          },
        ),
      ],
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: v.dateReminders,
          title: Text('Rappels de DLC et DDM', style: AlimoText.rowTitle),
          onChanged: (b) {
            if (b ?? false) {
              PhoneAlerts.instance.requestPermission().ignore();
            }
            setState(
              () => s = AlertSettings(
                dateReminders: b ?? true,
                daysBefore: v.daysBefore,
                hour: v.hour,
                minute: v.minute,
                showRecalls: v.showRecalls,
              ),
            );
          },
        ),
        FieldLabel(
          'Combien de jours avant la date ?',
          AlimoDropdown<int>(
            value: v.daysBefore,
            items: const [1, 2, 3, 5, 7],
            label: (d) => d == 1 ? '1 jour avant' : '$d jours avant',
            onChanged: (d) => setState(
              () => s = AlertSettings(
                dateReminders: v.dateReminders,
                daysBefore: d,
                hour: v.hour,
                minute: v.minute,
                showRecalls: v.showRecalls,
              ),
            ),
          ),
        ),
        FieldLabel(
          'Heure locale du rappel',
          InkWell(
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: v.hour, minute: v.minute),
              );
              if (t != null) {
                setState(
                  () => s = AlertSettings(
                    dateReminders: v.dateReminders,
                    daysBefore: v.daysBefore,
                    hour: t.hour,
                    minute: t.minute,
                    showRecalls: v.showRecalls,
                  ),
                );
              }
            },
            child: InputDecorator(
              decoration: const InputDecoration(
                suffixIcon: Icon(Icons.schedule, size: 17),
              ),
              child: Text(
                '${v.hour.toString().padLeft(2, '0')}:${v.minute.toString().padLeft(2, '0')}',
                style: AlimoText.body.copyWith(fontSize: 13),
              ),
            ),
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: v.showRecalls,
          title: Text(
            'Afficher le volet des rappels publics',
            style: AlimoText.rowTitle,
          ),
          onChanged: (b) => setState(
            () => s = AlertSettings(
              dateReminders: v.dateReminders,
              daysBefore: v.daysBefore,
              hour: v.hour,
              minute: v.minute,
              showRecalls: b ?? true,
            ),
          ),
        ),
        Note(
          PhoneAlerts.instance.supported
              ? 'Sur ce téléphone : un seul message par jour, à cette heure, qui regroupe les aliments à utiliser. Un rappel de produit qui touche ton foyer est signalé tout de suite.'
              : 'Dans le navigateur, les alertes restent dans l’app (Aujourd’hui et Alertes). Installe l’app sur ton téléphone pour recevoir les messages.',
        ),
      ],
    );
  }
}

/// Planche 07.4 · Avis publics RappelConso, en direct.
class RecallsView extends StatefulWidget {
  const new({super.key});
  @override
  State<RecallsView> createState() => _RecallsViewState();
}

class _RecallsViewState extends State<RecallsView> {
  final code = TextEditingController();
  Future<List<Recall>>? recent;
  Future<List<Recall>>? search;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    recent ??= AppScope.of(context).recalls.recent();
  }

  @override
  Widget build(BuildContext context) {
    final service = AppScope.of(context).recalls;
    final lots = AppScope.of(context).state.lots;
    return AlimoScreen(
      header: 'Rappels sanitaires',
      title: 'RappelConso',
      subtitle: 'Les résultats proviennent de la DGCCRF. Vérifie le lot et les consignes sur chaque fiche.',
      children: [
        FieldLabel(
          'Code-barres',
          TextField(controller: code, keyboardType: TextInputType.number),
        ),
        PrimaryButton(
          'Chercher les fiches associées',
          onPressed: () => setState(() => search = service.byGtin(code.text)),
        ),
        if (search != null) ...[
          const GroupTitle('Fiches pour ce code-barres'),
          _list(
            search!,
            empty: 'Aucun rappel pour ce code-barres.',
            lots: lots,
          ),
        ],
        const GroupTitle('Avis alimentaires récents'),
        _list(recent!, empty: 'Aucun avis récent.', lots: lots),
        const SizedBox(height: 6),
        Text('Source : ${RecallService.source}.', style: AlimoText.small),
      ],
    );
  }

  Widget _list(
    Future<List<Recall>> f, {
    required String empty,
    required List<Lot> lots,
  }) => FutureBuilder<List<Recall>>(
    future: f,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Center(
            child: CircularProgressIndicator(
              color: AlimoColors.forest,
              strokeWidth: 2,
            ),
          ),
        );
      }
      if (snap.hasError) {
        return const Note(
          'RappelConso ne répond pas pour l’instant. Réessaie plus tard.',
          warm: true,
        );
      }
      final list = snap.data!;
      if (list.isEmpty) return Note(empty);
      return RowList(
        children: [
          for (final r in list)
            AlimoRow(
              tone: lots.any((l) => l.gtin.isNotEmpty && l.gtin == r.gtin)
                  ? RowTone.alert
                  : RowTone.plain,
              title: r.title,
              subtitle: '${r.brand} · ${fmtDate(r.published)}',
              onTap: () => _detail(context, r),
            ),
        ],
      );
    },
  );

  void _detail(BuildContext context, Recall r) => showAlimoSheet<void>(
    context,
    title: r.title,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(r.brand, style: AlimoText.rowTitle),
        const SizedBox(height: 6),
        Text('Motif : ${r.reason}', style: AlimoText.body),
        const SizedBox(height: 6),
        for (final lot in r.lots) Text(lot, style: AlimoText.small),
        const SizedBox(height: 6),
        Text(
          'Publié le ${fmtDate(r.published)} · fiche ${r.id}',
          style: AlimoText.small,
        ),
        const SizedBox(height: 12),
        PrimaryButton(
          'Ouvrir la fiche officielle',
          onPressed: r.url.isEmpty ? null : () => launchUrl(Uri.parse(r.url)),
        ),
        const SizedBox(height: 6),
        OutlineAction('Fermer', onPressed: () => Navigator.of(context).pop()),
      ],
    ),
  );
}

/// Bandeau d'un rappel de produit sur un lot (spec 006 partie 2).
class LotRecallPanel extends StatelessWidget {
  const new(this.lotId, {super.key});
  final String lotId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: HouseholdRecalls.instance,
    builder: (context, _) {
      final h = HouseholdRecalls.instance.forLot(lotId);
      if (h == null || h.fit == RecallFit.otherLot) {
        return const SizedBox.shrink();
      }
      final yours = h.fit == RecallFit.yourLot;
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AlimoColors.peach,
          borderRadius: BorderRadius.circular(AlimoRadius.note),
          border: Border.all(color: const Color(0xFFE9B48F)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.report_gmailerrorred_outlined,
                  color: AlimoColors.peachText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    yours
                        ? 'Produit rappelé : ne le consomme pas'
                        : 'Ce produit fait l’objet d’un rappel',
                    style: AlimoText.group.copyWith(
                      fontSize: 15,
                      color: AlimoColors.peachText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              yours
                  ? 'Ton numéro de lot (ou ta date) figure dans l’avis officiel. Suis les consignes de la fiche : en général, rapporter le produit au magasin.'
                  : 'Compare le numéro de lot de l’emballage avec la fiche. Ajoute-le au lot pour qu’Alimo vérifie.',
              style: AlimoText.label.copyWith(
                color: AlimoColors.peachText,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Motif : ${h.recall.reason}',
              style: AlimoText.small.copyWith(color: AlimoColors.peachText),
            ),
            const SizedBox(height: 8),
            OutlineAction(
              'Ouvrir la fiche officielle',
              icon: Icons.open_in_new,
              onPressed: h.recall.url.isEmpty
                  ? null
                  : () => launchUrl(Uri.parse(h.recall.url)),
            ),
          ],
        ),
      );
    },
  );
}

/// Lignes « rappel de produit » d'Aujourd'hui : une par lot concerné.
class RecallRows extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: HouseholdRecalls.instance,
    builder: (context, _) {
      final hits = HouseholdRecalls.instance.alerts;
      if (hits.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: RowList(
          children: [
            for (final h in hits)
              AlimoRow(
                tone: RowTone.alert,
                leading: const RowMark(
                  Icons.report_gmailerrorred_outlined,
                  peach: true,
                ),
                title: h.fit == RecallFit.yourLot
                    ? 'Rappel : ne consomme pas ${h.lot.name}'
                    : 'Rappel de produit : ${h.lot.name}',
                subtitle: h.fit == RecallFit.yourLot
                    ? 'Ton lot figure dans l’avis officiel'
                    : 'Vérifie le numéro de lot',
                onTap: () =>
                    push<void>(context, LotDetailView(lotId: h.lot.id)),
              ),
          ],
        ),
      );
    },
  );
}
