import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// Calendrier de conservation d'un lot (spec 006, planche 06) : l'échéance qui
// fait foi et pourquoi, les gestes en un appui, « Bien le conserver ».

String _relative(DateTime date, DateTime now) {
  final days = dayOf(date).difference(dayOf(now)).inDays;
  return switch (days) {
    0 => 'Aujourd’hui',
    1 => 'Demain',
    -1 => 'Hier',
    > 1 => 'Dans $days jours',
    _ => 'Il y a ${-days} jours',
  };
}

String _span(int days) => days >= 60
    ? '${(days / 30).round()} mois'
    : '$days jour${days > 1 ? 's' : ''}';

String _inZone(Zone z) => switch (z) {
  Zone.frigo => 'au frigo',
  Zone.placard => 'à température ambiante',
  Zone.congelateur => 'au congélateur',
};

/// Ligne courte pour les listes (« DLC 05/12 », « Ouvert · avant le 06/12 »).
String deadlineShort(Lot l) {
  final d = deadline(l);
  if (d == null) return '';
  final date = fmtDate(d.date).substring(0, 5);
  return switch (d.kind) {
    DeadlineKind.printed =>
      '${l.dateKind == DateKind.none ? 'Date' : l.dateKind.label} $date',
    DeadlineKind.opened => 'Ouvert · avant le $date',
    DeadlineKind.frozen => 'Congelé · meilleur avant le $date',
    DeadlineKind.thawed => 'Décongelé · avant le $date',
    DeadlineKind.estimate => 'Estimé vers le $date',
  };
}

/// Emplacements précis proposés, par zone (le foyer peut en créer d'autres).
const Map<Zone, List<String>> kSpots = {
  Zone.frigo: [
    'Étagère du haut',
    'Étagère du milieu',
    'Étagère du bas',
    'Bac à légumes',
    'Porte',
  ],
  Zone.placard: ['Placard', 'Étagère', 'Panier à fruits', 'Plan de travail'],
  Zone.congelateur: ['Tiroir du haut', 'Tiroir du milieu', 'Tiroir du bas'],
};

/// Emplacements proposés pour une zone : ceux d'Alimo, puis ceux du foyer.
List<String> spotsFor(Zone zone, List<Lot> lots) => {
  ...kSpots[zone]!,
  for (final l in lots)
    if (l.zone == zone && l.spot.isNotEmpty) l.spot,
}.toList();

/// L'échéance qui fait foi, sa raison et sa source ; les états à préciser
/// pour un produit sans date.
class DeadlineCard extends StatelessWidget {
  const new(this.lot, {required this.onAddDate, super.key});
  final Lot lot;
  final VoidCallback onAddDate;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final now = scope.now;
    final d = deadline(lot);
    final category = scope.action.guide?.byId(lot.care?.id ?? '');
    final states = category?.states ?? const <CareState>[];
    final chooser = states.isEmpty
        ? null
        : _States(
            lot: lot,
            states: states,
            ask: lot.care?.state.isEmpty ?? true,
          );
    if (d == null) {
      final where = category?.days.entries
          .where((e) => e.value != null)
          .map((e) => e.key)
          .toList();
      // Rangé là où il se garde mal : on le dit au lieu d'estimer.
      if (category != null && where!.isNotEmpty) {
        return InfoPanel(
          warm: true,
          title: 'Pas d’estimation ${_inZone(lot.zone)}',
          badge: null,
          lines: [
            '${category.label} : ${_lowerFirst(category.tips.why ?? category.tips.where ?? 'il s’y garde mal.')}',
          ],
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              QuietLink(
                'Le ranger ${_inZone(category.zone)}',
                onTap: () => scope.action.moveLot(lot.id, category.zone),
              ),
              QuietLink('Ajouter la date de l’emballage', onTap: onAddDate),
            ],
          ),
        );
      }
      return InfoPanel(
        warm: false,
        title: 'Pas encore de date',
        badge: null,
        lines: [
          if (category != null)
            '${category.label} : la date de l’emballage fait foi. Ajoute-la et Alimo te préviendra à temps.'
          else
            'Ajoute la date de l’emballage : Alimo n’invente pas de date.',
        ],
        footer: QuietLink('Ajouter la date de l’emballage', onTap: onAddDate),
      );
    }
    final passed = dayOf(d.date).isBefore(dayOf(now));
    final soon = dateStatus(lot, now) != DateStatus.ok;
    final day = fmtShort(d.date);
    final since = d.since == null ? '' : fmtShort(d.since!);
    final care = lot.care;
    final (title, reason) = switch (d.kind) {
      DeadlineKind.printed when lot.homemade =>
        passed
            ? (
                'À jeter depuis le $day',
                'Fait maison le ${fmtShort(lot.added)} : passé ce délai, ne le consomme plus.',
              )
            : (
                'À finir avant le $day',
                'Fait maison le ${fmtShort(lot.added)} : ${lot.zone == Zone.congelateur ? 'repère de qualité au congélateur' : 'comme des restes, une limite de sécurité'}.',
              ),
      DeadlineKind.printed when lot.dateKind == DateKind.ddm =>
        passed
            ? (
                'DDM passée depuis le $day',
                'Date de durabilité minimale : il perd en qualité, mais reste consommable si l’emballage est intact.',
              )
            : (
                'De préférence avant le $day',
                'DDM sur l’emballage : une date de qualité, pas de sécurité.',
              ),
      DeadlineKind.printed =>
        passed
            ? ('Date dépassée depuis le $day', 'DLC : ne le consomme pas.')
            : (
                'À consommer avant le $day',
                'DLC sur l’emballage : une limite de sécurité.',
              ),
      DeadlineKind.opened =>
        passed && d.safety
            ? (
                'Ouvert depuis trop longtemps',
                'Ouvert le $since : ne le consomme plus.',
              )
            : (
                '${d.safety ? 'À finir avant' : 'À finir de préférence avant'} le $day',
                'Ouvert le $since · ${_span(care?.opened ?? kDaysAfterOpening)} une fois ouvert${care == null ? ' (repère général)' : ''}.',
              ),
      DeadlineKind.frozen =>
        passed
            ? (
                'Au congélateur depuis longtemps',
                'Congelé le $since : sans coupure de froid il reste consommable, mais perd en goût et en texture. Utilise-le vite.',
              )
            : (
                'Meilleur avant le $day',
                'Congelé le $since · qualité optimale ${_span(care?.days[Zone.congelateur] ?? 90)} à −18 °C.',
              ),
      DeadlineKind.thawed =>
        passed
            ? (
                'Décongelé depuis trop longtemps',
                'Décongelé le $since : ne le consomme plus.',
              )
            : (
                'À consommer avant le $day',
                'Décongelé le $since : garde-le au frigo et ne le recongèle pas.',
              ),
      DeadlineKind.estimate =>
        passed
            ? (
                'À vérifier avant de l’utiliser',
                'L’estimation est passée : regarde, sens, et jette au moindre doute.',
              )
            : (
                'À regarder vers le $day',
                'Estimation : ${(_stateLabel(category, care?.state) ?? care?.label ?? lot.name).toLowerCase()} ${_inZone(lot.zone)}. Pas une date de l’emballage, ni une garantie.',
              ),
    };
    final badge = switch (d.kind) {
      DeadlineKind.printed when lot.homemade => 'Fait maison',
      DeadlineKind.printed => 'Emballage',
      DeadlineKind.opened => 'Ouverture',
      DeadlineKind.frozen => 'Congélation',
      DeadlineKind.thawed => 'Décongélation',
      DeadlineKind.estimate => 'Estimation',
    };
    return InfoPanel(
      warm: soon,
      title: title,
      badge: badge,
      lines: [if (!passed) _relative(d.date, now), reason],
      footer: d.kind == DeadlineKind.estimate || lot.expiry == null
          ? chooser
          : null,
    );
  }
}

String _lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

String? _stateLabel(CareCategory? c, String? state) =>
    c?.states.where((s) => s.id == state).firstOrNull?.label;

class InfoPanel extends StatelessWidget {
  const new({
    required this.warm,
    required this.title,
    required this.badge,
    required this.lines,
    this.footer,
    super.key,
  });
  final bool warm;
  final String title;
  final String? badge;
  final List<String> lines;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final fg = warm ? AlimoColors.peachText : AlimoColors.sageText;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 9),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: warm ? AlimoColors.peach : AlimoColors.sage,
        borderRadius: BorderRadius.circular(AlimoRadius.note),
      ),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AlimoText.group.copyWith(
                      fontSize: 15,
                      color: warm ? AlimoColors.peachText : AlimoColors.ink,
                    ),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      badge!,
                      style: AlimoText.label.copyWith(fontSize: 10, color: fg),
                    ),
                  ),
                ],
              ],
            ),
            for (final (i, l) in lines.indexed) ...[
              SizedBox(height: i == 0 ? 4 : 2),
              Text(
                l,
                style: AlimoText.label.copyWith(
                  color: fg,
                  fontWeight: i == 0 && lines.length > 1
                      ? FontWeight.w800
                      : FontWeight.w600,
                  height: 1.42,
                ),
              ),
            ],
            if (footer != null) ...[const SizedBox(height: 4), footer!],
          ],
        ),
      ),
    );
  }
}

/// « Où en est-il ? » : l'état choisi fixe l'estimation.
class _States extends StatelessWidget {
  const new({required this.lot, required this.states, required this.ask});
  final Lot lot;
  final List<CareState> states;
  final bool ask;

  @override
  Widget build(BuildContext context) {
    final action = AppScope.of(context).action;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        Text(
          ask ? 'Où en est-il ? Ça affine l’estimation.' : 'Où en est-il ?',
          style: AlimoText.label.copyWith(color: AlimoColors.sageText),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in states)
              ChoicePill(
                s.label,
                selected: lot.care?.state == s.id,
                onTap: () => action.setLotState(lot.id, s.id),
              ),
          ],
        ),
      ],
    );
  }
}

class ChoicePill extends StatelessWidget {
  const new(
    this.label, {
    required this.onTap,
    this.selected = false,
    super.key,
  });
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? AlimoColors.forest : Colors.white,
      borderRadius: BorderRadius.circular(AlimoRadius.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AlimoRadius.control),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AlimoRadius.control),
            border: Border.all(
              color: selected ? AlimoColors.forest : AlimoColors.field,
            ),
          ),
          child: Text(
            label,
            style: AlimoText.label.copyWith(
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : AlimoColors.forest,
            ),
          ),
        ),
      ),
    ),
  );
}

// --- Gestes en un appui --------------------------------------------------------

/// Ce que l'on fait d'un lot, en un appui, avec annulation.
class LotGestures extends StatelessWidget {
  const new(this.lot, {super.key});
  final Lot lot;

  @override
  Widget build(BuildContext context) {
    final frozen = lot.zone == Zone.congelateur;
    // Produit frais sans emballage (fruit, pain) : on le coupe, on ne l'ouvre pas.
    final fresh =
        lot.expiry == null &&
        (lot.care?.days.keys.any((z) => z != Zone.congelateur) ?? false);
    final gestures = <(IconData, String, Future<void> Function(BuildContext))>[
      if (!lot.opened && !frozen && !fresh)
        (
          Icons.lock_open_outlined,
          'Ouvert',
          (c) => _log(c, LotEventType.ouverture),
        ),
      if (!lot.opened && !frozen && fresh)
        (Icons.content_cut, 'Coupé', (c) => _log(c, LotEventType.decoupe)),
      if (!frozen && (lot.care?.freeze ?? true))
        (Icons.ac_unit, 'Congelé', _freeze),
      if (frozen)
        (
          Icons.water_drop_outlined,
          'Décongelé',
          (c) => _log(c, LotEventType.decongelation),
        ),
      (Icons.remove_circle_outline, 'J’en ai utilisé', _useSome),
      (Icons.open_with, 'Déplacé', (c) => moveLotSheet(c, lot)),
      (
        Icons.check_circle_outline,
        'Fini',
        (c) => _log(c, LotEventType.consommation),
      ),
      (
        Icons.volunteer_activism_outlined,
        'Donné',
        (c) => _log(c, LotEventType.don),
      ),
      (Icons.delete_outline, 'Jeté', (c) => _log(c, LotEventType.perte)),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (icon, label, run) in gestures)
          _Gesture(icon, label, () => run(context)),
      ],
    );
  }

  Future<void> _log(BuildContext context, LotEventType type) async {
    final scope = AppScope.of(context);
    final before = lot;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await scope.action.logLotEvent(lot.id, type, scope.now);
    final after = scope.action.lot(lot.id);
    if (after == null) navigator.pop();
    final text = switch (type) {
      LotEventType.ouverture => 'Ouvert aujourd’hui',
      LotEventType.decoupe => 'Coupé aujourd’hui',
      LotEventType.congelation => 'Au congélateur',
      LotEventType.decongelation =>
        'Décongelé : à consommer ${_relative(effectiveExpiry(after!) ?? scope.now, scope.now).toLowerCase()}. Ne le recongèle pas.',
      LotEventType.consommation => '${lot.name} : fini',
      LotEventType.don => '${lot.name} : donné. Merci pour lui.',
      LotEventType.perte => '${lot.name} : jeté',
      _ => type.label,
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: SnackBarAction(
            label: 'Annuler',
            onPressed: () => scope.action.restoreLot(before),
          ),
        ),
      );
  }

  Future<void> _freeze(BuildContext context) async {
    final thawed = lot.events.any((e) => e.type == LotEventType.decongelation);
    if (thawed) {
      final ok = await showAlimoSheet<bool>(
        context,
        title: 'Déjà décongelé',
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Un aliment décongelé ne se recongèle pas tel quel. Cuisiné, il peut repartir au congélateur.',
              style: AlimoText.body,
            ),
            const SizedBox(height: 12),
            sheetButtons(
              context,
              save: 'Je l’ai cuisiné, congeler',
              onSave: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    await _log(context, LotEventType.congelation);
  }

  Future<void> _useSome(BuildContext context) async {
    final scope = AppScope.of(context);
    final ctrl = TextEditingController();
    String? error;
    final used = await showAlimoSheet<double>(
      context,
      title: 'Combien en as-tu utilisé ?',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Quantité utilisée (${lot.unit}) · il y en a ${fmtQty(lot.quantity, lot.unit)}',
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
          if (lot.quantity > 1)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (label, q) in [
                  ('La moitié', lot.quantity / 2),
                  if (lot.unit == 'pièces' || lot.unit == 'pots') ('1', 1.0),
                ])
                  ChoicePill(label, onTap: () => Navigator.of(context).pop(q)),
              ],
            ),
          if (error != null) Note(error!, warm: true),
          sheetButtons(
            context,
            save: 'Retirer',
            onSave: () {
              final q = parseQty(ctrl.text);
              if (q == null || q <= 0) {
                return setState(() => error = 'Indique une quantité.');
              }
              Navigator.of(context).pop(q);
            },
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (used == null || !context.mounted) return;
    final before = lot;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await scope.action.useSome(lot.id, used);
    final after = scope.action.lot(lot.id);
    if (after == null) navigator.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            after == null
                ? '${lot.name} : fini'
                : 'Il reste ${fmtQty(after.quantity, after.unit)}',
          ),
          action: SnackBarAction(
            label: 'Annuler',
            onPressed: () => scope.action.restoreLot(before),
          ),
        ),
      );
  }
}

class _Gesture extends StatelessWidget {
  const new(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AlimoRadius.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AlimoRadius.control),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AlimoRadius.control),
            border: Border.all(color: AlimoColors.field),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: AlimoColors.forest),
              const SizedBox(width: 6),
              Text(
                label,
                style: AlimoText.label.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AlimoColors.forest,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// --- Déplacer -------------------------------------------------------------------

/// Changer de zone ou d'emplacement précis.
Future<void> moveLotSheet(BuildContext context, Lot lot) async {
  final scope = AppScope.of(context);
  var zone = lot.zone;
  var spot = lot.spot;
  final other = TextEditingController();
  final ok = await showAlimoSheet<bool>(
    context,
    title: 'Où est-il rangé ?',
    builder: (context, setState) {
      final spots = spotsFor(zone, scope.state.lots);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<Zone>(
            values: Zone.values,
            selected: zone,
            label: (z) => z.label,
            onChanged: (z) => setState(() {
              zone = z;
              spot = '';
            }),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in spots)
                ChoicePill(
                  s,
                  selected: spot == s,
                  onTap: () => setState(() => spot = spot == s ? '' : s),
                ),
            ],
          ),
          const SizedBox(height: 10),
          FieldLabel(
            'Autre emplacement',
            TextField(
              controller: other,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Boîte à goûter, cellier…',
              ),
            ),
          ),
          sheetButtons(context, onSave: () => Navigator.of(context).pop(true)),
        ],
      );
    },
  );
  final typed = other.text.trim();
  other.dispose();
  if (ok != true) return;
  await scope.action.moveLot(
    lot.id,
    zone,
    spot: typed.isNotEmpty ? typed : spot,
  );
}

// --- Bien le conserver ----------------------------------------------------------

/// Conseils du registre pour ce lot, avec leurs sources.
class CareTipsSection extends StatelessWidget {
  const new(Lot this.lot, {super.key}) : category = null;

  /// Les conseils d’une catégorie, sans lot (Conseils, recherche).
  const new forCategory(CareCategory this.category, {super.key}) : lot = null;

  final Lot? lot;
  final CareCategory? category;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final guide = scope.action.guide;
    final lot = this.lot;
    final c = category ?? guide?.byId(lot?.care?.id ?? '');
    if (guide == null || c == null) return const SizedBox.shrink();
    final t = c.tips;
    final thawed =
        lot != null &&
        lot.events.any((e) => e.type == LotEventType.decongelation);
    // Un lot fermé rangé là où il se garde mal : on le dit, sans insister.
    // (Sans date, le panneau du haut le dit déjà.)
    final misplaced =
        lot != null &&
        deadline(lot) != null &&
        !lot.opened &&
        lot.zone != Zone.congelateur &&
        lot.zone != c.zone &&
        !c.days.containsKey(lot.zone);
    final rows = <(IconData, String, String?)>[
      (Icons.place_outlined, 'Où le ranger', t.where),
      (Icons.inventory_2_outlined, 'Comment', t.how),
      (Icons.lock_open_outlined, 'Une fois ouvert', t.opened),
      (
        Icons.ac_unit,
        'Au congélateur',
        c.freeze ? t.freeze : 'Ne se congèle pas bien.',
      ),
      (Icons.water_drop_outlined, 'Pour décongeler', c.freeze ? t.thaw : null),
      (Icons.lightbulb_outline, 'Pourquoi', t.why),
    ];
    final names = {
      for (final s in c.sources)
        if (guide.sources[s] case final src?)
          src.title.split(' · ').first.split(' (').first,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(
          'Bien le conserver',
          trailing: Text(c.label, style: AlimoText.small),
        ),
        if (misplaced)
          RowList(
            children: [
              AlimoRow(
                tone: RowTone.ink,
                leading: const RowMark(Icons.swap_horiz),
                title: 'Plutôt ${_inZone(c.zone)}',
                subtitle: t.why ?? t.where,
                trailing: ChoicePill(
                  'Déplacer',
                  onTap: () => scope.action.moveLot(lot.id, c.zone),
                ),
              ),
            ],
          ),
        if (misplaced) const SizedBox(height: 8),
        if (thawed && lot.zone == Zone.frigo)
          const Note(
            'Décongelé : ne le recongèle pas tel quel. Cuisiné, il peut repartir au congélateur.',
            warm: true,
          ),
        RowList(
          children: [
            for (final (icon, title, text) in rows)
              if (text != null)
                AlimoRow(leading: RowMark(icon), title: title, subtitle: text),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${guide.notice} Repères : ${names.join(', ')}.',
          style: AlimoText.small,
        ),
      ],
    );
  }
}

// --- DLC ou DDM -------------------------------------------------------------------

/// Explique la différence entre DLC et DDM, simplement.
Future<void> showDatesHelp(BuildContext context) => showAlimoSheet<void>(
  context,
  title: 'DLC ou DDM ?',
  builder: (context, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (title, text) in const [
        (
          'DLC · « À consommer jusqu’au »',
          'Une limite de sécurité, sur les produits frais (viande, poisson, yaourts…). Passé ce jour, on ne consomme pas.',
        ),
        (
          'DDM · « À consommer de préférence avant »',
          'Une date de qualité, sur les produits secs, conserves, surgelés… Passée, le produit peut perdre du goût, mais reste consommable si l’emballage est intact et bien conservé.',
        ),
        (
          'Une fois ouvert',
          'Le délai indiqué « après ouverture » compte à part. Alimo suit les deux et retient le plus proche.',
        ),
        (
          'Ne pas confondre',
          'Une date de fabrication ou un numéro de lot ne sont pas des dates limites.',
        ),
      ]) ...[
        Text(title, style: AlimoText.rowTitle.copyWith(fontSize: 14)),
        const SizedBox(height: 3),
        Text(text, style: AlimoText.body),
        const SizedBox(height: 12),
      ],
      PrimaryButton('Compris', onPressed: () => Navigator.of(context).pop()),
    ],
  ),
);
