import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/food_profile.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

/// Planche 04 · Fiche produit et nutrition, sourcée Open Food Facts.
class ProductView extends StatelessWidget {
  const new({required this.product, super.key});
  final ProductInfo product;

  static const List<(String, String, String, IconData)> _tiles = [
    ('energy-kcal', 'Énergie', 'kcal', Icons.bolt_outlined),
    ('carbohydrates', 'Glucides', 'g', Icons.grain_outlined),
    ('sugars', 'Dont sucres', 'g', Icons.cookie_outlined),
    ('proteins', 'Protéines', 'g', Icons.egg_outlined),
    ('fat', 'Lipides', 'g', Icons.water_drop_outlined),
    ('saturated-fat', 'Dont saturés', 'g', Icons.opacity),
    ('fiber', 'Fibres', 'g', Icons.spa_outlined),
    ('salt', 'Sel', 'g', Icons.grain),
  ];

  @override
  Widget build(BuildContext context) {
    final p = product;
    final scope = AppScope.of(context);
    final rules = scope.rules;
    // Étiquettes Open Food Facts → identifiants des 14 allergènes.
    List<String> ids(List<String> tags) => [
      for (final t in tags) ?rules?.fromOff(t),
    ];
    final allergens = ids(p.allergens);
    final traces = [
      for (final id in ids(p.traces))
        if (!allergens.contains(id)) id,
    ];
    String labels(List<String> l) => l
        .map((id) => rules?.allergen(id)?.label.toLowerCase() ?? id)
        .join(', ');
    final check = rules == null
        ? null
        : checkFood(
            rules,
            names: [p.name, if (p.ingredients.isNotEmpty) p.ingredients],
            members: scope.state.members,
            declared: allergens.toSet(),
            traces: traces.toSet(),
            known: p.ingredients.isNotEmpty,
          );
    return AlimoScreen(
      header: 'Fiche produit',
      actions: [
        PrimaryButton(
          'Ajouter à ma cuisine',
          icon: Icons.add,
          onPressed: () async {
            var photo = p.imageUrl ?? '';
            if (photo.isEmpty) {
              // La source n'a pas de photo : on en demande une au foyer.
              photo =
                  await pickProductPhoto(
                    context,
                    title: 'Ajouter une photo ?',
                    reason: 'Ce produit n’a pas de photo dans Open Food Facts. Une photo t’aide à le reconnaître dans ta cuisine.',
                  ) ??
                  '';
              if (!context.mounted) return;
            }
            final d = await showLotForm(
              context,
              title: 'Ajouter un aliment',
              initial: LotDraft(
                name: p.name,
                unit: 'paquets',
                gtin: p.gtin,
                zone: guessZone(p.name, fallback: Zone.placard),
                photo: photo,
                allergens: allergens,
                traces: traces,
              ),
            );
            if (d == null || !context.mounted) return;
            await scope.action.addLots([d]);
            if (!context.mounted) return;
            toast(context, '${d.name} ajouté à ta cuisine');
            goTab(context, 1);
          },
        ),
        OutlineAction(
          'Ajouter à ma liste de courses',
          onPressed: () async {
            final item = await showShoppingForm(
              context,
              initial: ShoppingItem(
                id: newId(),
                name: p.name,
                quantity: 1,
                unit: 'paquets',
              ),
            );
            if (item == null || !context.mounted) return;
            await scope.action.saveShoppingItem(item);
            if (context.mounted) toast(context, 'Ajouté à ta liste de courses');
          },
        ),
      ],
      children: [
        HeroPhoto(url: p.imageUrl),
        Row(
          children: [
            const Icon(Icons.qr_code, size: 14, color: AlimoColors.sageText),
            const SizedBox(width: 4),
            Text(
              'Code-barres reconnu',
              style: AlimoText.label.copyWith(
                fontSize: 11,
                color: AlimoColors.sageText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(p.name, style: AlimoText.screenTitle.copyWith(fontSize: 30)),
        Text(
          [p.brand, p.quantity].where((s) => s.isNotEmpty).join(' · '),
          style: AlimoText.subtitle,
        ),
        if (p.nutriScore != null || p.nova != null) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (p.nutriScore case final g?) _NutriScore(g),
              if (p.nova case final n?)
                _Badge(
                  'NOVA $n · ${_novaLabel[n - 1]}',
                  n == 4 ? AlimoColors.peach : AlimoColors.sage,
                  n == 4 ? AlimoColors.peachText : AlimoColors.sageText,
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        ConstraintNotice(
          check,
          showOk: scope.state.members.any((m) => m.profile.hasSafety),
          okLine:
              'Aucun allergène de ton foyer dans ce que la source déclare. '
              'L’emballage fait foi.',
        ),
        const Divider(height: 22, color: AlimoColors.line),
        Text('Ingrédients', style: AlimoText.rowTitle),
        const SizedBox(height: 4),
        Text(
          p.ingredients.isEmpty
              ? 'Non renseignés par la source.'
              : p.ingredients,
          style: AlimoText.small,
        ),
        GroupTitle(
          'Valeurs nutritionnelles',
          trailing: Text('Pour 100 g', style: AlimoText.small),
        ),
        if (p.per100g.isEmpty)
          const Note(
            'La source ne donne pas de valeurs nutritionnelles pour ce produit.',
          )
        else
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 0.95,
            children: [
              for (final (key, label, unit, icon) in _tiles)
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AlimoColors.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: AlimoColors.iconSage),
                      Text(label, style: AlimoText.rowSub),
                      Text(
                        p.per100g[key] == null
                            ? '—'
                            : '${p.per100g[key]!.toStringAsFixed(p.per100g[key]! < 1 ? 2 : 1).replaceAll('.', ',')} $unit',
                        style: AlimoText.rowTitle.copyWith(fontSize: 14),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        const SizedBox(height: 4),
        QuietLink(
          'Allergènes et source des données',
          onTap: () => showAlimoSheet<void>(
            context,
            title: 'Allergènes et source',
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  allergens.isEmpty
                      ? 'Aucun allergène déclaré par la source.'
                      : 'Contient : ${labels(allergens)}.',
                  style: AlimoText.body,
                ),
                if (traces.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Peut contenir des traces de : ${labels(traces)}.',
                    style: AlimoText.body,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Source : ${p.source}. Vérifie toujours l’emballage, qui fait foi.',
                  style: AlimoText.small,
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  'Fermer',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlineAction(
          'Scanner un autre produit',
          onPressed: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => const CaptureView(mode: CaptureMode.barcode),
            ),
          ),
        ),
      ],
    );
  }
}

const _novaLabel = [
  'brut ou peu transformé',
  'ingrédient culinaire',
  'transformé',
  'ultra-transformé',
];

class _Badge extends StatelessWidget {
  const new(this.text, this.background, this.color);
  final String text;
  final Color background;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(text, style: AlimoText.label.copyWith(color: color)),
  );
}

/// Note Nutri-Score calculée par Open Food Facts (couleurs de l'échelle A à E).
class _NutriScore extends StatelessWidget {
  const new(this.grade);
  final String grade;

  static const _colors = {
    'a': Color(0xFF038141),
    'b': Color(0xFF85BB2F),
    'c': Color(0xFFFECB02),
    'd': Color(0xFFEE8100),
    'e': Color(0xFFE63E11),
  };

  @override
  Widget build(BuildContext context) => _Badge(
    'Nutri-Score ${grade.toUpperCase()}',
    _colors[grade]!,
    grade == 'c' ? AlimoColors.ink : Colors.white,
  );
}
