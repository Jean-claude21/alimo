import 'dart:convert';

import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/label.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Liste déroulante aux couleurs des planches.
class AlimoDropdown<T> extends StatelessWidget {
  const new({
    required this.value,
    required this.items,
    required this.label,
    required this.onChanged,
    super.key,
  });
  final T value;
  final List<T> items;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    initialValue: value,
    isExpanded: true,
    style: AlimoText.body.copyWith(fontSize: 13),
    items: [
      for (final i in items) DropdownMenuItem(value: i, child: Text(label(i))),
    ],
    onChanged: (v) {
      if (v != null) onChanged(v);
    },
  );
}

/// Sélecteur de date (champ « jj/mm/aaaa »).
class DateField extends StatelessWidget {
  const new({required this.value, required this.onChanged, super.key});
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final now = DateTime.now();
      final d = await showDatePicker(
        context: context,
        initialDate: value ?? now,
        firstDate: DateTime(now.year - 3),
        lastDate: DateTime(now.year + 5),
        locale: const Locale('fr', 'FR'),
      );
      if (d != null) onChanged(d);
    },
    child: InputDecorator(
      decoration: const InputDecoration(
        suffixIcon: Icon(Icons.calendar_today_outlined, size: 17),
      ),
      child: Text(
        value == null ? 'jj/mm/aaaa' : fmtDate(value),
        style: AlimoText.body.copyWith(
          fontSize: 13,
          color: value == null ? AlimoColors.muted : AlimoColors.ink,
        ),
      ),
    ),
  );
}

Widget sheetButtons(
  BuildContext context, {
  required VoidCallback? onSave,
  String save = 'Enregistrer',
}) => Column(
  children: [
    const SizedBox(height: 4),
    PrimaryButton(save, onPressed: onSave),
    const SizedBox(height: 6),
    OutlineAction('Annuler', onPressed: () => Navigator.of(context).pop()),
  ],
);

/// Feuille « Ajouter un aliment » / « Modifier le lot » (planches 03.4, 04.3, 06.2).
Future<LotDraft?> showLotForm(
  BuildContext context, {
  required String title,
  LotDraft initial = const LotDraft(name: ''),
}) {
  final name = TextEditingController(text: initial.name);
  final qty = TextEditingController(text: _qtyText(initial.quantity));
  final lotNumber = TextEditingController(text: initial.lotNumber);
  final gtin = TextEditingController(text: initial.gtin);
  final price = TextEditingController(
    text: initial.priceCents == null
        ? ''
        : (initial.priceCents! / 100).toStringAsFixed(2).replaceAll('.', ','),
  );
  var d = initial;
  String? error;
  final scope = AppScope.of(context);
  return showAlimoSheet<LotDraft>(
    context,
    title: title,
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(
          'Aliment',
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: FieldLabel(
                'Quantité',
                TextField(
                  controller: qty,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: FieldLabel(
                'Unité',
                AlimoDropdown<String>(
                  value: kUnits.contains(d.unit) ? d.unit : kUnits.first,
                  items: kUnits,
                  label: (u) => u,
                  onChanged: (u) => d = d.copyWith(unit: u),
                ),
              ),
            ),
          ],
        ),
        FieldLabel(
          'Emplacement',
          AlimoDropdown<Zone>(
            value: d.zone,
            items: Zone.values,
            label: (z) => z.label,
            onChanged: (z) => setState(() => d = d.copyWith(zone: z, spot: '')),
          ),
        ),
        // Le conseil arrive au moment de ranger (note de cadrage, § 25).
        if (scope.action.guide?.match(name.text) case final c?
            when c.tips.where != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.lightbulb_outline,
                  size: 16,
                  color: AlimoColors.sageText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    c.tips.where!,
                    style: AlimoText.small.copyWith(
                      color: AlimoColors.sageText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        FieldLabel(
          'Où exactement (facultatif)',
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in spotsFor(d.zone, scope.state.lots))
                ChoiceChip(
                  label: Text(s),
                  selected: d.spot == s,
                  showCheckmark: false,
                  labelStyle: AlimoText.label.copyWith(
                    fontWeight: FontWeight.w800,
                    color: d.spot == s ? Colors.white : AlimoColors.forest,
                  ),
                  selectedColor: AlimoColors.forest,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: d.spot == s ? AlimoColors.forest : AlimoColors.field,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AlimoRadius.control),
                  ),
                  onSelected: (on) =>
                      setState(() => d = d.copyWith(spot: on ? s : '')),
                ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: FieldLabel(
                'Type de date',
                AlimoDropdown<DateKind>(
                  value: d.dateKind,
                  items: DateKind.values,
                  label: (k) => k.label,
                  onChanged: (k) => setState(() => d = d.copyWith(dateKind: k)),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: FieldLabel(
                "Date sur l'emballage",
                DateField(
                  value: d.expiry,
                  onChanged: (v) => setState(
                    () => d = d.copyWith(
                      expiry: v,
                      dateKind: d.dateKind == DateKind.none
                          ? DateKind.dlc
                          : d.dateKind,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (Ops.instance.on('label_photo'))
          Align(
            alignment: Alignment.centerLeft,
            child: QuietLink(
              'Lire la date en photo',
              onTap: () async {
                final r = await readLabelPhoto(context);
                if (r == null) return;
                setState(() {
                  if (r.expiry != null) {
                    d = d.copyWith(expiry: r.expiry, dateKind: r.kind);
                  }
                  if (r.lotNumber.isNotEmpty) lotNumber.text = r.lotNumber;
                });
              },
            ),
          ),
        FieldLabel('Numéro de lot', TextField(controller: lotNumber)),
        FieldLabel(
          'Code-barres',
          TextField(controller: gtin, keyboardType: TextInputType.number),
        ),
        FieldLabel(
          'Prix payé (€, facultatif)',
          TextField(
            controller: price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ),
        if (error != null) Note(error!, warm: true),
        sheetButtons(
          context,
          onSave: () {
            final q = parseQty(qty.text);
            if (name.text.trim().isEmpty) {
              return setState(() => error = 'Indique le nom de l’aliment.');
            }
            if (q == null || q <= 0) {
              return setState(
                () => error = 'Indique une quantité supérieure à zéro.',
              );
            }
            final cents = price.text.trim().isEmpty
                ? null
                : parseCents(price.text);
            if (price.text.trim().isNotEmpty && cents == null) {
              return setState(
                () => error = 'Le prix doit être un nombre, par exemple 3,50.',
              );
            }
            Navigator.of(context).pop(
              d.copyWith(
                name: name.text.trim(),
                quantity: q,
                lotNumber: lotNumber.text.trim(),
                gtin: gtin.text.trim(),
                priceCents: cents,
                clearPrice: cents == null,
              ),
            );
          },
        ),
      ],
    ),
  );
}

String _qtyText(double q) => q == q.roundToDouble()
    ? q.toInt().toString()
    : q.toString().replaceAll('.', ',');

/// Feuille « Article de courses » (planches 04.4, 10.4).
Future<ShoppingItem?> showShoppingForm(
  BuildContext context, {
  required ShoppingItem initial,
}) {
  final name = TextEditingController(text: initial.name);
  final qty = TextEditingController(text: _qtyText(initial.quantity));
  final price = TextEditingController(
    text: initial.priceCents == null
        ? ''
        : (initial.priceCents! / 100).toStringAsFixed(2).replaceAll('.', ','),
  );
  var unit = initial.unit;
  String? error;
  return showAlimoSheet<ShoppingItem>(
    context,
    title: 'Article de courses',
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(
          'Aliment',
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: FieldLabel(
                'Quantité',
                TextField(
                  controller: qty,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: FieldLabel(
                'Unité',
                AlimoDropdown<String>(
                  value: kUnits.contains(unit) ? unit : kUnits.first,
                  items: kUnits,
                  label: (u) => u,
                  onChanged: (u) => unit = u,
                ),
              ),
            ),
          ],
        ),
        FieldLabel(
          'Prix du total (€)',
          TextField(
            controller: price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
        ),
        if (error != null) Note(error!, warm: true),
        sheetButtons(
          context,
          onSave: () {
            final q = parseQty(qty.text);
            if (name.text.trim().isEmpty) {
              return setState(() => error = 'Indique le nom de l’article.');
            }
            if (q == null || q <= 0) {
              return setState(
                () => error = 'Indique une quantité supérieure à zéro.',
              );
            }
            final cents = price.text.trim().isEmpty
                ? null
                : parseCents(price.text);
            if (price.text.trim().isNotEmpty && cents == null) {
              return setState(
                () => error = 'Le prix doit être un nombre, par exemple 3,50.',
              );
            }
            Navigator.of(context).pop(
              initial.copyWith(
                name: name.text.trim(),
                quantity: q,
                unit: unit,
                priceCents: cents,
                clearPrice: cents == null,
              ),
            );
          },
        ),
      ],
    ),
  );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
}

/// Photo d'un produit prise par le foyer, réduite en vignette (320 px) pour
/// voyager avec la mémoire du foyer. Rend `data:image/jpeg;base64,…`, ou
/// null si la personne renonce.
Future<String?> pickProductPhoto(
  BuildContext context, {
  String title = 'Photo du produit',
  String? reason,
  double size = 320,
  int quality = 70,
}) async {
  final source = await showAlimoSheet<ImageSource>(
    context,
    title: title,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reason != null) ...[
          Text(reason, style: AlimoText.small),
          const SizedBox(height: 12),
        ],
        PrimaryButton(
          'Prendre une photo',
          icon: Icons.photo_camera_outlined,
          onPressed: () => Navigator.of(context).pop(ImageSource.camera),
        ),
        const SizedBox(height: 6),
        OutlineAction(
          'Choisir dans la galerie',
          onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
        ),
        const SizedBox(height: 6),
        OutlineAction(
          'Plus tard',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
  if (source == null) return null;
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: size,
    maxHeight: size,
    imageQuality: quality,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  final mime = file.mimeType ?? 'image/jpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}
