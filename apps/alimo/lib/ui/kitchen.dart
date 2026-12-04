import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/calendar.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/preparation.dart';
import 'package:alimo/ui/prices.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo/ui/use.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

final ValueNotifier<Zone> _zone = ValueNotifier(Zone.frigo);
final ValueNotifier<String> _spot = ValueNotifier('');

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
/// Ouvre Ma cuisine sur une zone (loupe, raccourcis).
void showZone(Zone z) {
  _zone.value = z;
  _spot.value = '';
}

class KitchenView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_zone, _spot]),
      builder: (context, _) {
        final zone = _zone.value;
        final inZone = scope.state.lots.where((l) => l.zone == zone).toList();
        // Filtre par emplacement précis, dès que la zone en a plusieurs.
        final spots = {
          for (final l in inZone)
            if (l.spot.isNotEmpty) l.spot,
        }.toList()..sort();
        final spot = spots.contains(_spot.value) ? _spot.value : '';
        final lots =
            inZone.where((l) => spot.isEmpty || l.spot == spot).toList()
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
          leading: const SearchButton(),
          trailing: RoundIconButton(
            icon: Icons.add,
            label: 'Ajouter des courses',
            onTap: () => push<void>(context, const CaptureView()),
          ),
          bottomBar: const AlimoTabBar(),
          actions: [
            PrimaryButton(
              toCheck > 0
                  ? 'Faire le point · $toCheck à revoir'
                  : 'Faire le point de cette zone',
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
              onChanged: (z) {
                _zone.value = z;
                _spot.value = '';
              },
            ),
            if (spots.isNotEmpty)
              ChoiceChips<String>(
                values: ['', ...spots],
                selected: spot,
                label: (s) =>
                    s.isEmpty ? 'Tout le ${zone.label.toLowerCase()}' : s,
                onChanged: (s) => _spot.value = s,
              ),
            if (scope.state.lots.isNotEmpty) ...[
              RowList(
                children: [
                  AlimoRow(
                    tone: RowTone.ink,
                    leading: const RowMark(Icons.mic_none),
                    title: 'J’ai utilisé…',
                    subtitle: '« J’ai fini le lait et mangé deux yaourts »',
                    onTap: () => push<void>(context, const UseView()),
                  ),
                  AlimoRow(
                    leading: const RowMark(Icons.soup_kitchen_outlined),
                    title: 'J’ai préparé…',
                    subtitle: 'Une sauce, un bouillon : ce qu’elle contient',
                    onTap: () => push<void>(context, const PreparationView()),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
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
                      leading: FoodThumb.lot(l),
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
            QuietLink(
              'Calendrier des dates',
              onTap: () => push<void>(context, const CalendarView()),
            ),
          ],
        );
      },
    );
  }
}

/// Planche 05.4 · Magic Reset d'une zone (spec 015) : un relevé rapide,
/// confirmé en une fois. Ce qui n'est pas relevé et les autres zones restent
/// intacts.
class ReconcileView extends StatefulWidget {
  const new({required this.zone, super.key});
  final Zone zone;

  @override
  State<ReconcileView> createState() => _ReconcileViewState();
}

class _ReconcileViewState extends State<ReconcileView> {
  final entries = <String, ResetEntry>{};
  final merges = <String>{}; // ids du premier lot de chaque groupe choisi
  bool busy = false;

  Zone get zone => widget.zone;

  void _mark(String id, {required bool present}) => setState(() {
    final e = entries[id];
    entries[id] = ResetEntry(present: present, quantity: e?.quantity);
    if (e != null && e.present == present && e.quantity == null) {
      entries.remove(id); // second appui : on annule le relevé
    }
  });

  Future<void> _quantity(Lot l) async {
    final ctrl = TextEditingController(
      text: fmtQty(entries[l.id]?.quantity ?? l.quantity, '').trim(),
    );
    final q = await showAlimoSheet<double>(
      context,
      title: 'Combien reste-t-il ?',
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            '${l.name} (${l.unit})',
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
          sheetButtons(
            context,
            save: 'Valider',
            onSave: () => Navigator.of(context)
                .pop(double.tryParse(ctrl.text.replaceAll(',', '.').trim())),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (q == null || !mounted) return;
    setState(
      () => entries[l.id] = q <= 0
          ? const ResetEntry(present: false)
          : ResetEntry(present: true, quantity: q),
    );
  }

  Future<void> _validate(List<Lot> lots, List<List<Lot>> groups) async {
    final scope = AppScope.of(context);
    final chosen = [
      for (final g in groups)
        if (merges.contains(g.first.id)) [for (final l in g) l.id],
    ];
    final here = entries.values.where((e) => e.present).length;
    final gone = entries.length - here;
    final untouched = lots.where((l) => !entries.containsKey(l.id)).length;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Valider le relevé ?',
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              if (here > 0)
                '$here aliment${here > 1 ? 's' : ''} confirmé${here > 1 ? 's' : ''}',
              if (gone > 0) '$gone retiré${gone > 1 ? 's' : ''}',
              if (chosen.isNotEmpty)
                '${chosen.length} regroupement${chosen.length > 1 ? 's' : ''}',
            ].join(' · '),
            style: AlimoText.body,
          ),
          const SizedBox(height: 6),
          Text(
            untouched == 0
                ? 'Tout le ${zone.label.toLowerCase()} a été relevé.'
                : '$untouched aliment${untouched > 1 ? 's' : ''} non relevé${untouched > 1 ? 's' : ''} : ${untouched > 1 ? 'ils restent' : 'il reste'} tel${untouched > 1 ? 's' : ''} quel${untouched > 1 ? 's' : ''}.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 12),
          sheetButtons(
            context,
            save: 'Valider',
            onSave: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    final s = await scope.action.resetZone(zone, entries, merge: chosen);
    if (!mounted) return;
    toast(
      context,
      [
        '${zone.label} à jour',
        if (s.removed > 0) '${s.removed} retiré${s.removed > 1 ? 's' : ''}',
        if (s.merged > 0)
          '${s.merged} doublon${s.merged > 1 ? 's' : ''} regroupé${s.merged > 1 ? 's' : ''}',
      ].join(' · '),
    );
    Navigator.of(context).maybePop();
  }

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
    // Un lot retiré pendant le relevé ne se regroupe plus.
    final groups = duplicateGroups(
      lots.where((l) => entries[l.id]?.present ?? true),
    );
    final count = entries.length + merges.length;
    final pending = lots
        .where((l) => confidence(l, scope.now) != Confidence.seen)
        .length;
    return AlimoScreen(
      header: 'Magic Reset · ${zone.label}',
      title: 'Faire le point du ${zone.label.toLowerCase()}',
      subtitle: pending == 0
          ? 'Tout a été vu récemment. Relève seulement ce qui a changé.'
          : 'Ouvre le ${zone.label.toLowerCase()} et dis ce qui est là. $pending aliment${pending > 1 ? 's' : ''} à revoir en premier.',
      actions: [
        PrimaryButton(
          count == 0 ? 'Valider le relevé' : 'Valider le relevé · $count',
          onPressed: count == 0 || busy ? null : () => _validate(lots, groups),
        ),
        OutlineAction(
          'Tout le reste est là',
          onPressed: lots.every((l) => entries.containsKey(l.id))
              ? null
              : () => setState(() {
                  for (final l in lots) {
                    entries.putIfAbsent(
                      l.id,
                      () => const ResetEntry(present: true),
                    );
                  }
                }),
        ),
      ],
      children: [
        if (lots.isEmpty)
          Note('Rien au ${zone.label.toLowerCase()} pour l’instant.'),
        RowList(
          children: [
            for (final l in lots)
              AlimoRow(
                title: l.name,
                subtitle: _line(l, scope.now),
                chevron: false,
                onTap: () => _quantity(l),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Mini(
                      'Plus là',
                      () => _mark(l.id, present: false),
                      filled: entries[l.id]?.present == false,
                      warm: true,
                    ),
                    const SizedBox(width: 5),
                    _Mini(
                      'Là',
                      () => _mark(l.id, present: true),
                      filled: entries[l.id]?.present ?? false,
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (groups.isNotEmpty) ...[
          const GroupTitle('Doublons à regrouper'),
          RowList(
            children: [
              for (final g in groups)
                AlimoRow(
                  leading: const RowMark(Icons.merge_type),
                  title: '${g.first.name} · ${g.length} lots',
                  subtitle:
                      '${g.first.expiry == null ? 'Sans date' : 'Même date'} : un seul lot de ${fmtQty(g.fold<double>(0, (s, l) => s + (entries[l.id]?.quantity ?? l.quantity)), g.first.unit)}',
                  chevron: false,
                  trailing: _Mini(
                    merges.contains(g.first.id) ? 'Regroupé' : 'Regrouper',
                    () => setState(() {
                      merges.contains(g.first.id)
                          ? merges.remove(g.first.id)
                          : merges.add(g.first.id);
                    }),
                    filled: merges.contains(g.first.id),
                  ),
                ),
            ],
          ),
          const Note(
            'Deux dates différentes restent deux lots : on ne mélange jamais une date courte avec une plus longue.',
          ),
        ],
        const SizedBox(height: 4),
        QuietLink(
          'Vérifier avec la caméra',
          onTap: () =>
              push<void>(context, const CaptureView(mode: CaptureMode.photo)),
        ),
      ],
    );
  }

  String _line(Lot l, DateTime now) {
    final e = entries[l.id];
    if (e == null) {
      return '${fmtQty(l.quantity, l.unit)} · ${confidence(l, now).label}';
    }
    if (!e.present) return 'Plus là : sera retiré';
    if (e.quantity != null && e.quantity != l.quantity) {
      return '${fmtQty(e.quantity!, l.unit)} (avant ${fmtQty(l.quantity, l.unit)})';
    }
    return '${fmtQty(l.quantity, l.unit)} · là';
  }
}

class _Mini extends StatelessWidget {
  const new(this.label, this.onTap, {this.filled = false, this.warm = false});
  final String label;
  final VoidCallback onTap;
  final bool filled;
  final bool warm;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: filled
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: warm
                  ? AlimoColors.peachText
                  : AlimoColors.forest,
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

/// Planche 06 · Conservation et vie d'un lot : le calendrier de conservation
/// (spec 006). En haut l'échéance qui fait foi et pourquoi, puis les gestes en
/// un appui, les dates, l'historique et « Bien le conserver ».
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
    final ops = l.events
        .where((e) => e.type != LotEventType.achat)
        .toList()
        .reversed
        .toList();
    final reminders = l.events.where((e) => e.reminder != null).toList();
    DateTime? at(LotEventType t) =>
        l.events.where((e) => e.type == t).map((e) => e.date).lastOrNull;
    final openedAt = l.events
        .where(
          (e) => const {
            LotEventType.ouverture,
            LotEventType.decoupe,
            LotEventType.transfert,
          }.contains(e.type),
        )
        .map((e) => e.date)
        .firstOrNull;
    final frozenAt = at(LotEventType.congelation);
    final thawedAt = at(LotEventType.decongelation);
    final openDays = l.care?.opened;
    return AlimoScreen(
      header: 'Détail du lot',
      title: l.name,
      subtitle: [
        fmtQty(l.quantity, l.unit),
        l.zone.label,
        if (l.spot.isNotEmpty) l.spot,
      ].join(' · '),
      actions: [
        PrimaryButton(
          'Enregistrer une opération',
          onPressed: () => _operation(context, l),
        ),
        OutlineAction(
          'Modifier le lot ou sa date',
          onPressed: () => _edit(context, l),
        ),
      ],
      children: [
        _LotPhoto(l),
        LotRecallPanel(l.id),
        DeadlineCard(l, onAddDate: () => _edit(context, l)),
        ConstraintNotice(AppScope.of(context).action.checkLotFor(l)),
        Row(
          children: [
            Text('Confiance : ', style: AlimoText.small),
            confidenceDot(confidence(l, scope.now)),
            const SizedBox(width: 6),
            Text('vu le ${fmtDate(l.lastSeen)}', style: AlimoText.small),
          ],
        ),
        const GroupTitle('Ce que tu en fais'),
        LotGestures(l),
        if (l.madeFrom.isNotEmpty) _MadeFrom(l),
        _CookWith(l),
        if (l.zone != Zone.congelateur && l.quantity > 0)
          QuietLink(
            'Utiliser dans une préparation maison',
            onTap: () => push<void>(context, PreparationView(start: l.id)),
          ),
        GroupTitle(
          'Dates du lot',
          trailing: QuietLink(
            'DLC ou DDM ?',
            onTap: () => showDatesHelp(context),
          ),
        ),
        RowList(
          children: [
            if (l.homemade)
              AlimoRow(
                title: 'Fait maison',
                subtitle:
                    'Le ${fmtDate(l.added)}${l.expiry == null ? '' : ' · à finir avant le ${fmtDate(l.expiry)}'}',
                onTap: () => _edit(context, l),
              )
            else
              AlimoRow(
                title: 'Date sur l’emballage',
                subtitle: l.expiry == null
                    ? 'Non renseignée · touche pour l’ajouter'
                    : '${l.dateKind.label} · ${fmtDate(l.expiry)}'
                          '${thawedAt != null && l.zone != Zone.congelateur ? ' · ne compte plus après décongélation' : ''}',
                onTap: () => _edit(context, l),
              ),
            if (openedAt != null)
              AlimoRow(
                title: 'Ouvert',
                subtitle:
                    'Le ${fmtDate(openedAt)}${openDays == null ? '' : ' · ${openDays > 1 ? '$openDays jours' : '1 jour'} une fois ouvert'}',
              )
            else if (openDays != null && l.zone != Zone.congelateur)
              AlimoRow(
                title: l.expiry == null
                    ? 'Une fois ouvert ou coupé'
                    : 'Une fois ouvert',
                subtitle:
                    '${openDays > 1 ? '$openDays jours' : '1 jour'} ${l.zone == Zone.frigo ? 'au frigo' : 'environ'}'
                    '${l.expiry == null ? '' : ', sauf autre consigne sur l’emballage'}',
              ),
            if (frozenAt != null)
              AlimoRow(title: 'Congelé', subtitle: 'Le ${fmtDate(frozenAt)}'),
            if (thawedAt != null)
              AlimoRow(
                title: 'Décongelé',
                subtitle: 'Le ${fmtDate(thawedAt)} · ne pas recongeler',
              ),
            AlimoRow(
              title: 'Rangé',
              subtitle: [
                l.zone.label,
                if (l.spot.isNotEmpty) l.spot,
              ].join(' · '),
              onTap: () => moveLotSheet(context, l),
            ),
            if (!l.homemade)
              AlimoRow(
                title: 'Numéro de lot',
                subtitle: l.lotNumber.isEmpty ? 'Non renseigné' : l.lotNumber,
              ),
            AlimoRow(title: 'Ajouté', subtitle: fmtDate(l.added)),
            if ((l.priceCents, l.boughtQuantity) case (final c?, final q?))
              AlimoRow(
                title: l.homemade ? 'Valeur des ingrédients' : 'Prix payé',
                subtitle: [
                  '${fmtEuro(c)} pour ${fmtQty(q, l.unit)}',
                  if (unitPrice(c, q, l.unit) case final u? when !l.homemade)
                    '${fmtEuro(u.cents)} / ${u.per}',
                  if (l.quantity < q)
                    'il en reste pour ${fmtEuro(l.valueOf(l.quantity) ?? 0)}',
                ].join(' · '),
                onTap: () => push<void>(context, PriceDetailView(name: l.name)),
              )
            else if (l.gtin.isNotEmpty)
              AlimoRow(
                title: 'Prix relevés en magasin',
                subtitle: 'Open Prices, pour ce code-barres',
                onTap: () => push<void>(context, PriceDetailView(name: l.name)),
              ),
            if (l.allergens.isNotEmpty || l.traces.isNotEmpty)
              AlimoRow(
                title: 'Allergènes déclarés',
                subtitle: [
                  if (l.allergens.isNotEmpty) _allergens(context, l.allergens),
                  if (l.traces.isNotEmpty)
                    'traces : ${_allergens(context, l.traces).toLowerCase()}',
                ].join(' · '),
              ),
          ],
        ),
        const GroupTitle('Dates d’opération'),
        if (ops.isEmpty)
          const Note('Aucune opération enregistrée.')
        else
          RowList(
            children: [
              for (final e in ops)
                AlimoRow(
                  title: e.type.label,
                  subtitle: [
                    fmtDate(e.date),
                    if (e.note != null && e.note!.isNotEmpty) e.note!,
                  ].join(' · '),
                ),
            ],
          ),
        for (final r in reminders)
          Note(
            'Rappel personnel : ${fmtDate(r.reminder)} · Vérifier le lot après l’opération « ${r.type.label.toLowerCase()} »',
          ),
        CareTipsSection(l),
        _LotAdvice(l),
        _FoodFacts(l.name),
      ],
    );
  }

  Future<void> _edit(BuildContext context, Lot l) async {
    final scope = AppScope.of(context);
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
        spot: l.spot,
        priceCents: l.priceCents,
      ),
    );
    if (d != null) await scope.action.editLot(l.id, d);
  }

  Future<void> _operation(BuildContext context, Lot l) async {
    final scope = AppScope.of(context);
    var type = LotEventType.ouverture;
    DateTime? day = scope.now;
    DateTime? reminder;
    const types = [
      LotEventType.ouverture,
      LotEventType.decoupe,
      LotEventType.transfert,
      LotEventType.congelation,
      LotEventType.decongelation,
      LotEventType.consommation,
      LotEventType.don,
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
            'Pour un geste fait aujourd’hui, les boutons « Ce que tu en fais » vont plus vite.',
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

/// Repères nutritionnels d'un aliment brut, tirés de la table Ciqual.
class _FoodFacts extends StatelessWidget {
  const new(this.name);
  final String name;

  static const _keys = [
    ('energy-kcal', 'Énergie', 'kcal'),
    ('proteins', 'Protéines', 'g'),
    ('carbohydrates', 'Glucides', 'g'),
    ('fat', 'Lipides', 'g'),
    ('fiber', 'Fibres', 'g'),
    ('salt', 'Sel', 'g'),
  ];

  @override
  Widget build(BuildContext context) => FutureBuilder<FoodTable>(
    future: loadFoods(),
    builder: (context, snap) {
      final table = snap.data;
      final f = table?.match(name);
      if (table == null || f == null) return const SizedBox.shrink();
      String fmt(double v) =>
          v.toStringAsFixed(v < 1 ? 2 : (v < 10 ? 1 : 0)).replaceAll('.', ',');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GroupTitle(
            'Repères nutritionnels',
            trailing: Text('Pour 100 g', style: AlimoText.small),
          ),
          RowList(
            children: [
              for (final (k, label, unit) in _keys)
                if (f.per100g[k] case final v?)
                  AlimoRow(
                    title: label,
                    chevron: false,
                    trailing: Text(
                      '${fmt(v)} $unit',
                      style: AlimoText.rowTitle.copyWith(fontSize: 14),
                    ),
                  ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Correspondance : « ${f.name} ». Source : ${table.source}. Valeurs moyennes, l’emballage fait foi.',
            style: AlimoText.small,
          ),
        ],
      );
    },
  );
}

/// Photo du lot : celle de la source ou celle du foyer, à ajouter ou changer.
class _LotPhoto extends StatelessWidget {
  const new(this.lot);
  final Lot lot;

  Future<void> _pick(BuildContext context) async {
    final scope = AppScope.of(context);
    final photo = await pickProductPhoto(
      context,
      title: lot.photo.isEmpty ? 'Ajouter une photo' : 'Changer la photo',
    );
    if (photo == null) return;
    await scope.action.setLotPhoto(lot.id, photo);
  }

  @override
  Widget build(BuildContext context) {
    if (lot.photo.isEmpty) {
      final add = Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OutlineAction(
          'Ajouter une photo du produit',
          icon: Icons.add_a_photo_outlined,
          onPressed: () => _pick(context),
        ),
      );
      if (lot.gtin.isEmpty) return add;
      // Lot scanné sans photo : on propose celle de la source, si elle existe.
      final scope = AppScope.of(context);
      return FutureBuilder<ProductInfo?>(
        future: scope.catalog.byGtin(lot.gtin).catchError((_) => null),
        builder: (context, snap) {
          final url = snap.data?.imageUrl;
          if (url == null) return add;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ProductPhoto(url, size: 64),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Photo trouvée dans Open Food Facts pour ce code-barres.',
                      style: AlimoText.small,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ActionPair(
                OutlineAction(
                  'Prendre la mienne',
                  onPressed: () => _pick(context),
                ),
                OutlineAction(
                  'Utiliser cette photo',
                  onPressed: () => scope.action.setLotPhoto(lot.id, url),
                ),
              ),
              const SizedBox(height: 10),
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 166,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AlimoColors.line),
            borderRadius: BorderRadius.circular(AlimoRadius.hero),
          ),
          child: ProductPhoto(
            lot.photo,
            size: null,
            fit: BoxFit.contain,
            fallback: const Center(child: RowMark(Icons.photo_outlined)),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: QuietLink('Changer la photo', onTap: () => _pick(context)),
        ),
      ],
    );
  }
}

String _allergens(BuildContext context, List<String> ids) {
  final rules = AppScope.of(context).rules;
  final l = [for (final id in ids) rules?.allergen(id)?.label ?? id].join(', ');
  return l.isEmpty ? l : l[0].toUpperCase() + l.substring(1).toLowerCase();
}

/// Spec 016 · Ce qui est entré dans une préparation ou des restes : les
/// allergènes et les rappels de produits suivent.
class _MadeFrom extends StatelessWidget {
  const new(this.lot);
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupTitle('Fait avec'),
        RowList(
          children: [
            for (final o in lot.madeFrom)
              if (scope.action.lot(o.lotId) case final source?)
                AlimoRow(
                  leading: FoodThumb.lot(source),
                  title: o.name,
                  subtitle: '${fmtQty(o.quantity, o.unit)} · encore en cuisine',
                  onTap: () =>
                      push<void>(context, LotDetailView(lotId: source.id)),
                )
              else
                AlimoRow(
                  leading: const RowMark(Icons.kitchen_outlined),
                  title: o.name,
                  subtitle: [
                    fmtQty(o.quantity, o.unit),
                    if (o.lotNumber.isNotEmpty) 'lot ${o.lotNumber}',
                    if (o.expiry != null) 'date ${fmtDate(o.expiry)}',
                  ].join(' · '),
                  chevron: false,
                ),
          ],
        ),
        Text(
          'Si l’un de ces produits fait l’objet d’un rappel, Alimo te prévient aussi pour ${lot.name.toLowerCase().startsWith('restes') ? 'ces restes' : 'cette préparation'}.',
          style: AlimoText.small,
        ),
      ],
    );
  }
}

/// Spec 016 · « Que faire avec ? » : les plats qui utilisent ce lot.
class _CookWith extends StatelessWidget {
  const new(this.lot);
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final fits = recipesWith(
      lot,
      scope.content.recipes,
      scope.state.lots,
      scope.now,
    ).take(3).toList();
    if (fits.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupTitle('Que faire avec ?'),
        RowList(
          children: [
            for (final f in fits)
              AlimoRow(
                leading: PhotoThumb(f.recipe.image),
                title: f.recipe.title,
                subtitle: fitCaption(f),
                onTap: () => push<void>(context, RecipeView(recipe: f.recipe)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Spec 021 · Le conseil qui va avec ce lot (décongelé, viande crue, pain…).
class _LotAdvice extends StatelessWidget {
  const new(this.lot);
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final moments = momentsOf(lot, scope.now);
    final tips = [
      for (final t in scope.content.techniques)
        if (t.advice && t.when.any(moments.contains)) t,
    ];
    if (tips.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupTitle('Bon à savoir'),
        RowList(
          children: [
            for (final t in tips.take(2))
              AlimoRow(
                leading: const RowMark(Icons.lightbulb_outline),
                title: t.title,
                subtitle: t.summary,
                onTap: () => push<void>(context, TechniqueView(technique: t)),
              ),
          ],
        ),
      ],
    );
  }
}
