import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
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
    ('salt', 'Sel', 'g', Icons.grain),
  ];

  @override
  Widget build(BuildContext context) {
    final p = product;
    final scope = AppScope.of(context);
    return AlimoScreen(
      header: 'Fiche produit',
      actions: [
        PrimaryButton(
          'Ajouter à ma cuisine',
          icon: Icons.add,
          onPressed: () async {
            final d = await showLotForm(
              context,
              title: 'Ajouter un aliment',
              initial: LotDraft(
                name: p.name,
                unit: 'paquets',
                gtin: p.gtin,
                zone: guessZone(p.name, fallback: Zone.placard),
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
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 1.25,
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
                  p.allergens.isEmpty
                      ? 'Aucun allergène déclaré par la source.'
                      : 'Allergènes déclarés : ${p.allergens.join(', ')}.',
                  style: AlimoText.body,
                ),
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
