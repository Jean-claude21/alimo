import 'dart:convert';

import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/ocr.dart';
import 'package:alimo/ui/privacy.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

// Spec 004 / 010 · Lire la date en photo. Le téléphone lit le texte (ML Kit) ;
// sur le web, l'IA de l'API le recopie. Les règles restent ici : une date de
// fabrication ou un numéro de lot ne deviennent jamais une date limite.

/// Ce que la personne a validé.
typedef LabelChoice = ({DateTime? expiry, DateKind kind, String lotNumber});

/// Photo de l'étiquette → date limite et numéro de lot, à confirmer.
Future<LabelChoice?> readLabelPhoto(BuildContext context) async {
  final scope = AppScope.of(context);
  final file = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 1600,
    imageQuality: 85,
  );
  if (file == null || !context.mounted) return null;
  String? text;
  if (ticketOcrAvailable) {
    text = await recognizeText(file.path);
  } else {
    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;
    await ensureAiConsent(context);
    text = await scope.account.aiLabelText(
      'data:image/jpeg;base64,${base64Encode(bytes)}',
    );
    if (text == null) {
      if (context.mounted) {
        toast(
          context,
          scope.account.signedIn && scope.account.aiConsent != true
              ? 'Sans lecture par IA sur ce navigateur : saisis la date.'
              : scope.account.signedIn
              ? 'Lecture indisponible pour l’instant : saisis la date.'
              : 'Sur ce navigateur, la lecture passe par ton compte : connecte-toi, ou saisis la date.',
        );
      }
      return null;
    }
  }
  if (!context.mounted) return null;
  final reading = readLabel(text);
  Ops.instance
    ..count('label.read')
    ..count(reading.best == null ? 'label.no_date' : 'label.date_found');
  return await _confirm(context, reading);
}

Future<LabelChoice?> _confirm(BuildContext context, LabelReading r) {
  final best = r.best;
  var kind = r.dateKind == DateKind.none ? DateKind.dlc : r.dateKind;
  final made = r.dates.where((d) => d.kind == LabelDateKind.made).toList();
  return showAlimoSheet<LabelChoice>(
    context,
    title: best == null ? 'Aucune date limite lue' : 'Date lue sur l’étiquette',
    builder: (context, setState) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (best == null)
          Text(
            'Reprends la photo de près, bien éclairée, sur la mention « à consommer… », ou saisis la date.',
            style: AlimoText.body.copyWith(fontSize: 13, height: 1.45),
          )
        else ...[
          Text(
            fmtShort(best.date),
            style: AlimoText.screenTitle.copyWith(fontSize: 28),
          ),
          Text('Lu : « ${best.text} »', style: AlimoText.small),
          const SizedBox(height: 10),
          Segmented<DateKind>(
            values: const [DateKind.dlc, DateKind.ddm],
            selected: kind,
            label: (k) => k == DateKind.dlc
                ? 'À consommer jusqu’au'
                : 'De préférence avant',
            onChanged: (k) => setState(() => kind = k),
          ),
          if (best.kind == LabelDateKind.unknown)
            const Note(
              'Aucune mention lue à côté : vérifie le type de date sur l’emballage.',
              warm: true,
            ),
        ],
        for (final m in made)
          Note(
            '${fmtShort(m.date)} : date de fabrication ou d’emballage, ce n’est pas une date limite. Ignorée.',
          ),
        if (r.lotNumber.isNotEmpty)
          Text(
            'Numéro de lot : ${r.lotNumber} (sert aux rappels de produits).',
            style: AlimoText.small,
          ),
        sheetButtons(
          context,
          save: best == null ? 'Garder le numéro de lot' : 'Utiliser',
          onSave: best == null && r.lotNumber.isEmpty
              ? null
              : () => Navigator.of(context).pop((
                  expiry: best?.date,
                  kind: best == null ? DateKind.none : kind,
                  lotNumber: r.lotNumber,
                )),
        ),
      ],
    ),
  );
}
