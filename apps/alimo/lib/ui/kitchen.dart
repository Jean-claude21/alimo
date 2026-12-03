import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

final ValueNotifier<Zone> _zone = ValueNotifier(Zone.frigo);

Widget confidenceDot(Confidence c) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
  decoration: BoxDecoration(
    color: c == Confidence.check ? AlimoColors.peach : AlimoColors.sage,
    borderRadius: BorderRadius.circular(20),
  ),
  child: Text(
    c.label,
    style: AlimoText.label.copyWith(
      fontSize: 10,
      color: c == Confidence.check
          ? AlimoColors.peachText
          : AlimoColors.sageText,
    ),
  ),
);

/// Planche 05 · Ma cuisine (Frigo, Placard, Congélateur).
class KitchenView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ValueListenableBuilder<Zone>(
      valueListenable: _zone,
      builder: (context, zone, _) {
        final lots = scope.state.lots.where((l) => l.zone == zone).toList()
          ..sort((a, b) {
            final c = confidence(
              b,
              scope.now,
            ).index.compareTo(confidence(a, scope.now).index);
            if (c != 0) return c;
            final ea = effectiveExpiry(a);
            final eb = effectiveExpiry(b);
            if (ea == null || eb == null) return ea == null ? 1 : -1;
            return ea.compareTo(eb);
          });
        final toCheck = lots
            .where((l) => confidence(l, scope.now) == Confidence.check)
            .length;
        return AlimoScreen(
          header: 'Cuisine',
          title: 'Ma cuisine',
          subtitle:
              '${scope.state.lots.length} aliment${scope.state.lots.length > 1 ? 's' : ''} chez toi.',
          showBack: false,
          trailing: RoundIconButton(
            icon: Icons.add,
            label: 'Ajouter des courses',
            onTap: () => push<void>(context, const CaptureView()),
          ),
          bottomBar: const AlimoTabBar(),
          actions: [
            PrimaryButton(
              toCheck > 0
                  ? 'Vérifier cette zone · $toCheck à revoir'
                  : 'Vérifier cette zone',
              onPressed: lots.isEmpty
                  ? null
                  : () => push<void>(context, ReconcileView(zone: zone)),
            ),
          ],
          children: [
            Segmented<Zone>(
              values: Zone.values,
              selected: zone,
              label: (z) => z.label,
              onChanged: (z) => _zone.value = z,
            ),
            if (lots.isEmpty)
              Note('Rien au ${zone.label.toLowerCase()} pour l’instant.')
            else
              RowList(
                children: [
                  for (final l in lots)
                    AlimoRow(
                      tone:
                          dateStatus(l, scope.now) == DateStatus.ok ||
                              dateStatus(l, scope.now) == DateStatus.none
                          ? RowTone.plain
                          : RowTone.alert,
                      leading: RowMark(
                        _iconFor(l.name),
                        peach: dateStatus(l, scope.now) == DateStatus.expired,
                      ),
                      title: l.name,
                      subtitle: lotSubtitle(l, scope.now),
                      trailing: confidenceDot(confidence(l, scope.now)),
                      onTap: () =>
                          push<void>(context, LotDetailView(lotId: l.id)),
                    ),
                ],
              ),
            const SizedBox(height: 4),
            QuietLink(
              'Dates et alertes',
              onTap: () => push<void>(context, const AlertsView()),
            ),
          ],
        );
      },
    );
  }
}

IconData _iconFor(String name) {
  final n = normalize(name);
  if (n.contains('reste')) return Icons.takeout_dining_outlined;
  if (n.contains('oeuf')) return Icons.egg_outlined;
  if (n.contains('lait') || n.contains('yaourt') || n.contains('fromage')) {
    return Icons.local_drink_outlined;
  }
  if (n.contains('pain')) return Icons.bakery_dining_outlined;
  if (n.contains('pate') || n.contains('riz') || n.contains('lentille')) {
    return Icons.grain_outlined;
  }
  return Icons.eco_outlined;
}

/// Planche 05.4 · Réconcilier : seulement ce qui demande une vérification.
class ReconcileView extends StatelessWidget {
  const new({required this.zone, super.key});
  final Zone zone;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final lots = scope.state.lots.where((l) => l.zone == zone).toList()
      ..sort(
        (a, b) => confidence(
          b,
          scope.now,
        ).index.compareTo(confidence(a, scope.now).index),
      );
    final pending = lots
        .where((l) => confidence(l, scope.now) != Confidence.seen)
        .toList();
    return AlimoScreen(
      header: 'Réconcilier · ${zone.label}',
      title: 'Vérifier le ${zone.label.toLowerCase()}',
      subtitle: pending.isEmpty
          ? 'Tout a été vu récemment. Rien à revoir.'
          : 'Dis-nous seulement ce qui est encore là. ${pending.length} aliment${pending.length > 1 ? 's' : ''} à revoir.',
      actions: [
        OutlineAction(
          'Vérifier avec la caméra',
          icon: Icons.photo_camera_outlined,
          onPressed: () =>
              push<void>(context, const CaptureView(mode: CaptureMode.photo)),
        ),
      ],
      children: [
        RowList(
          children: [
            for (final l in pending)
              AlimoRow(
                title: l.name,
                subtitle:
                    '${fmtQty(l.quantity, l.unit)} · ${confidence(l, scope.now).label}',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Mini('Plus là', () async {
                      await scope.action.verifyLot(l.id, present: false);
                      if (context.mounted) toast(context, '${l.name} retiré');
                    }),
                    const SizedBox(width: 5),
                    _Mini(
                      'Là',
                      () => scope.action.verifyLot(l.id, present: true),
                      filled: true,
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (pending.isEmpty) const Note('Ta cuisine est à jour.'),
      ],
    );
  }
}

class _Mini extends StatelessWidget {
  const new(this.label, this.onTap, {this.filled = false});
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: filled
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: AlimoColors.forest,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
              textStyle: AlimoText.label,
            ),
            child: Text(label),
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: AlimoColors.forest,
              side: const BorderSide(color: AlimoColors.forest),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
              textStyle: AlimoText.label,
            ),
            child: Text(label),
          ),
  );
}

/// Planche 06 · Conservation et vie d'un lot.
class LotDetailView extends StatelessWidget {
  const new({required this.lotId, super.key});
  final String lotId;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = scope.action.lot(lotId);
    if (l == null) {
      return const AlimoScreen(
        header: 'Détail du lot',
        children: [Note('Ce lot n’est plus dans ta cuisine.')],
      );
    }
    final status = dateStatus(l, scope.now);
    final ops = l.events
        .where((e) => e.type != LotEventType.achat)
        .toList()
        .reversed
        .toList();
    final reminders = l.events.where((e) => e.reminder != null).toList();
    return AlimoScreen(
      header: 'Détail du lot',
      title: l.name,
      subtitle: '${fmtQty(l.quantity, l.unit)} · ${l.zone.label}',
      actions: [
        PrimaryButton(
          'Enregistrer une opération',
          onPressed: () => _operation(context, l),
        ),
        OutlineAction(
          'Modifier le lot ou sa date',
          onPressed: () async {
            final d = await showLotForm(
              context,
              title: 'Modifier le lot',
              initial: LotDraft(
                name: l.name,
                quantity: l.quantity,
                unit: l.unit,
                zone: l.zone,
                dateKind: l.dateKind,
                expiry: l.expiry,
                lotNumber: l.lotNumber,
                gtin: l.gtin,
              ),
            );
            if (d != null) await scope.action.editLot(l.id, d);
          },
        ),
      ],
      children: [
        if (effectiveExpiry(l) != null)
          Note(switch (status) {
            DateStatus.expired =>
              'Date dépassée · ${fmtDate(effectiveExpiry(l))}. Ne le consomme pas.',
            DateStatus.soon when l.dateKind == DateKind.ddm =>
              'DDM · ${fmtDate(effectiveExpiry(l))}. Encore consommable si l’emballage est intact.',
            _ =>
              '${l.opened ? 'Ouvert · à consommer avant le' : l.dateKind.label} ${fmtDate(effectiveExpiry(l))}',
          }, warm: status == DateStatus.soon || status == DateStatus.expired),
        Row(
          children: [
            Text('Confiance : ', style: AlimoText.small),
            confidenceDot(confidence(l, scope.now)),
            const SizedBox(width: 6),
            Text('vu le ${fmtDate(l.lastSeen)}', style: AlimoText.small),
          ],
        ),
        const GroupTitle('Dates du lot'),
        RowList(
          children: [
            AlimoRow(
              title: 'Date sur l’emballage',
              subtitle: l.expiry == null
                  ? 'Non renseignée'
                  : '${l.dateKind.label} · ${fmtDate(l.expiry)}',
            ),
            AlimoRow(
              title: 'Numéro de lot',
              subtitle: l.lotNumber.isEmpty ? 'Non renseigné' : l.lotNumber,
            ),
            AlimoRow(title: 'Ajouté', subtitle: fmtDate(l.added)),
          ],
        ),
        const GroupTitle('Dates d’opération'),
        if (ops.isEmpty)
          const Note('Aucune opération enregistrée.')
        else
          RowList(
            children: [
              for (final e in ops)
                AlimoRow(title: e.type.label, subtitle: fmtDate(e.date)),
            ],
          ),
        for (final r in reminders)
          Note(
            'Rappel personnel : ${fmtDate(r.reminder)} · Vérifier le lot après l’opération « ${r.type.label.toLowerCase()} »',
          ),
      ],
    );
  }

  Future<void> _operation(BuildContext context, Lot l) async {
    final scope = AppScope.of(context);
    var type = LotEventType.ouverture;
    DateTime? day = scope.now;
    DateTime? reminder;
    const types = [
      LotEventType.ouverture,
      LotEventType.congelation,
      LotEventType.decongelation,
      LotEventType.consommation,
      LotEventType.perte,
    ];
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Date d’opération',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Opération',
            AlimoDropdown<LotEventType>(
              value: type,
              items: types,
              label: (t) => t.label,
              onChanged: (t) => type = t,
            ),
          ),
          FieldLabel(
            'Date réelle de l’opération',
            DateField(value: day, onChanged: (v) => setState(() => day = v)),
          ),
          FieldLabel(
            'Rappel personnel (facultatif)',
            DateField(
              value: reminder,
              onChanged: (v) => setState(() => reminder = v),
            ),
          ),
          Text(
            'Le rappel personnel utilise la date que tu choisis.',
            style: AlimoText.small,
          ),
          sheetButtons(context, onSave: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (ok != true) return;
    await scope.action.logLotEvent(
      l.id,
      type,
      day ?? scope.now,
      reminder: reminder,
    );
    if (context.mounted && scope.action.lot(l.id) == null) {
      Navigator.of(context).pop();
    }
  }
}
