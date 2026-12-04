import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// Spec 016 · Préparation maison : une sauce, un bouillon, une compote. Ce qui
// y entre sort de la cuisine ; la préparation devient un aliment avec sa date
// de restes, ses allergènes et ses origines (pour les rappels de produits).

const _units = ['portions', 'pots', 'L'];

class PreparationView extends StatefulWidget {
  const new({this.start, super.key});

  /// Lot déjà choisi (depuis sa fiche).
  final String? start;

  @override
  State<PreparationView> createState() => _PreparationViewState();
}

class _PreparationViewState extends State<PreparationView> {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '4');
  String unit = 'portions';
  Zone zone = Zone.frigo;
  final uses = <String, double>{};
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    if (widget.start case final id?) {
      if (AppScope.of(context).action.lot(id) case final l?) {
        uses[l.id] = l.quantity;
      }
    }
  }

  @override
  void dispose() {
    name.dispose();
    quantity.dispose();
    super.dispose();
  }

  Future<void> _amount(Lot l) async {
    final field = TextEditingController(
      text: fmtQty(uses[l.id]!, l.unit).split(' ').first,
    );
    final result = await showAlimoSheet<double>(
      context,
      title: l.name,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Quantité utilisée (${l.unit})',
            TextField(
              controller: field,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
          Text(
            'Il y en a ${fmtQty(l.quantity, l.unit)}.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            'Valider',
            onPressed: () =>
                Navigator.of(context).pop(parseQty(field.text) ?? uses[l.id]),
          ),
          const SizedBox(height: 6),
          OutlineAction(
            'Tout',
            onPressed: () => Navigator.of(context).pop(l.quantity),
          ),
          const SizedBox(height: 6),
          OutlineAction(
            'Ne pas l’utiliser',
            onPressed: () => Navigator.of(context).pop(0),
          ),
        ],
      ),
    );
    field.dispose();
    if (result == null || !mounted) return;
    setState(() {
      if (result <= 0) {
        uses.remove(l.id);
      } else {
        uses[l.id] = result.clamp(0, l.quantity).toDouble();
      }
    });
  }

  Future<void> _save() async {
    final q = parseQty(quantity.text);
    final n = name.text.trim();
    if (n.isEmpty || q == null || q <= 0 || uses.isEmpty) {
      toast(context, 'Il faut un nom, une quantité et au moins un ingrédient');
      return;
    }
    final scope = AppScope.of(context);
    final id = await scope.action.makePreparation(
      name: n[0].toUpperCase() + n.substring(1),
      quantity: q,
      unit: unit,
      zone: zone,
      uses: uses,
    );
    if (!mounted) return;
    toast(context, 'Préparation rangée au ${zone.label.toLowerCase()}');
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => LotDetailView(lotId: id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final lots = [...scope.state.lots]
      ..sort((a, b) {
        final sa = uses.containsKey(a.id) ? 0 : 1;
        final sb = uses.containsKey(b.id) ? 0 : 1;
        if (sa != sb) return sa - sb;
        final ea = effectiveExpiry(a);
        final eb = effectiveExpiry(b);
        if (ea == null || eb == null) return ea == null ? 1 : -1;
        return ea.compareTo(eb);
      });
    final chosen = lots.where((l) => uses.containsKey(l.id)).toList();
    final allergens = {for (final l in chosen) ...l.allergens};
    final rules = scope.rules;
    final days = kLeftoverDays[zone]!;
    return AlimoScreen(
      header: 'Cuisine',
      title: 'Préparation maison',
      subtitle: 'Une sauce, un bouillon, une compote : Alimo garde ce qu’elle contient.',
      actions: [PrimaryButton('Ranger la préparation', onPressed: _save)],
      children: [
        FieldLabel(
          'Nom',
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Sauce tomate maison'),
          ),
        ),
        FieldLabel(
          'Quantité obtenue',
          TextField(
            controller: quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ),
        Segmented<String>(
          values: _units,
          selected: unit,
          label: (u) => u == 'L' ? 'litres' : u,
          onChanged: (u) => setState(() => unit = u),
        ),
        const SizedBox(height: 10),
        FieldLabel(
          'Rangée',
          Segmented<Zone>(
            values: const [Zone.frigo, Zone.congelateur],
            selected: zone,
            label: (z) => z.label,
            onChanged: (z) => setState(() => zone = z),
          ),
        ),
        Text(
          zone == Zone.frigo
              ? 'À finir dans les $days jours, comme des restes.'
              : 'Jusqu’à $days jours au congélateur ; une fois décongelée, dans les 24 h.',
          style: AlimoText.small,
        ),
        if (allergens.isNotEmpty)
          Note(
            'Contient : ${[for (final a in allergens) rules?.allergen(a)?.label ?? a].join(', ').toLowerCase()}. Alimo le rappellera aux membres concernés.',
            warm: true,
          ),
        GroupTitle(
          chosen.isEmpty
              ? 'Ce que tu as utilisé'
              : 'Ce que tu as utilisé · ${chosen.length}',
        ),
        if (lots.isEmpty)
          const Note('Ta cuisine est vide : ajoute d’abord tes courses.')
        else
          RowList(
            children: [
              for (final l in lots)
                AlimoRow(
                  leading: FoodThumb.lot(l),
                  title: l.name,
                  subtitle: switch (uses[l.id]) {
                    final q? when q >= l.quantity =>
                      'Tout · ${fmtQty(q, l.unit)}',
                    final q? =>
                      '${fmtQty(q, l.unit)} sur ${fmtQty(l.quantity, l.unit)}',
                    null => lotSubtitle(l, scope.now),
                  },
                  trailing: Icon(
                    uses.containsKey(l.id)
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: uses.containsKey(l.id)
                        ? AlimoColors.forest
                        : AlimoColors.iconSage,
                  ),
                  chevron: false,
                  onTap: () {
                    if (uses.containsKey(l.id)) {
                      unawaited(_amount(l));
                    } else {
                      setState(() => uses[l.id] = l.quantity);
                    }
                  },
                ),
            ],
          ),
      ],
    );
  }
}
