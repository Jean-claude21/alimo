import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

/// Planches 10.3 et 10.4 · Mes courses.
class ShoppingView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final items = scope.state.shopping;
    final estimate = items.fold<int>(0, (s, i) => s + (i.priceCents ?? 0));
    final checked = items.where((i) => i.checked).length;
    return AlimoScreen(
      header: 'Courses',
      title: 'Mes courses',
      showBack: false,
      leading: const SearchButton(),
      bottomBar: const AlimoTabBar(),
      actions: [
        PrimaryButton(
          'Ajouter un article',
          onPressed: () async {
            final item = await showShoppingForm(
              context,
              initial: ShoppingItem(
                id: newId(),
                name: '',
                quantity: 1,
                unit: 'pièces',
              ),
            );
            if (item != null) await scope.action.saveShoppingItem(item);
          },
        ),
        OutlineAction(
          checked == 0
              ? 'Coche les articles achetés'
              : 'Enregistrer les $checked achat${checked > 1 ? 's' : ''} coché${checked > 1 ? 's' : ''}',
          onPressed: checked == 0 ? null : () => _confirmPurchase(context),
        ),
      ],
      children: [
        OutlineAction(
          'Scanner un produit',
          icon: Icons.qr_code_scanner,
          onPressed: () =>
              push<void>(context, const CaptureView(mode: CaptureMode.barcode)),
        ),
        const GroupTitle('Liste de courses'),
        if (items.isEmpty)
          const Note(
            'Ta liste est vide. Planifie un repas ou ajoute un article.',
          )
        else
          RowList(
            children: [
              for (final i in items)
                AlimoRow(
                  leading: Checkbox(
                    value: i.checked,
                    onChanged: (v) =>
                        scope.action.saveShoppingItem(i.copyWith(checked: v)),
                  ),
                  title: i.name,
                  subtitle: fmtQty(i.quantity, i.unit),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (i.priceCents != null)
                        Text(fmtEuro(i.priceCents!), style: AlimoText.rowSub),
                      TextButton(
                        onPressed: () async {
                          final edited = await showShoppingForm(
                            context,
                            initial: i,
                          );
                          if (edited != null) {
                            await scope.action.saveShoppingItem(edited);
                          }
                        },
                        child: Text(
                          'Modifier',
                          style: AlimoText.label.copyWith(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (estimate > 0) Note('Panier estimé : ${fmtEuro(estimate)}'),
        const SizedBox(height: 4),
        RowList(
          children: [
            AlimoRow(
              leading: const RowMark(Icons.shopping_basket_outlined),
              title: 'Mon budget',
              subtitle: 'Plafond et achats enregistrés',
              onTap: () => push<void>(context, const BudgetView()),
            ),
          ],
        ),
      ],
    );
  }

  /// Planche 11.1 · Confirmer le total réellement payé.
  Future<void> _confirmPurchase(BuildContext context) async {
    final scope = AppScope.of(context);
    final checked = scope.state.shopping.where((i) => i.checked).toList();
    final estimate = checked.fold<int>(0, (s, i) => s + (i.priceCents ?? 0));
    final total = TextEditingController(
      text: estimate == 0
          ? ''
          : (estimate / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    String? error;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Confirmer les achats',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${checked.length} article${checked.length > 1 ? 's' : ''} coché${checked.length > 1 ? 's' : ''}. Tu peux ensuite les ranger dans ta cuisine.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 10),
          FieldLabel(
            'Total réellement payé (€)',
            TextField(
              controller: total,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ),
          if (error != null) Note(error!, warm: true),
          sheetButtons(
            context,
            onSave: () {
              if (parseCents(total.text) == null) {
                return setState(
                  () => error = 'Indique le total payé, par exemple 8,60.',
                );
              }
              Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final drafts = await scope.action.recordPurchase(parseCents(total.text)!);
    if (!context.mounted) return;
    await push<void>(
      context,
      CaptureView(
        initial: [for (final d in drafts) d.copyWith(zone: guessZone(d.name))],
        mode: CaptureMode.manual,
      ),
    );
  }
}

/// Planches 11.3 et 11.4 · Mon budget.
class BudgetView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cap = scope.state.weeklyBudgetCents;
    final spent = scope.action.spentThisWeekCents();
    final left = cap - spent;
    final withStock = scope.suggested.take(3).toList();
    return AlimoScreen(
      header: 'Courses',
      title: 'Mon budget',
      subtitle: 'Les achats que tu enregistres, cette semaine depuis lundi.',
      actions: [
        OutlineAction('Voir mes courses', onPressed: () => goTab(context, 3)),
      ],
      children: [
        MeasureCard(
          label: 'Budget prévu',
          value: fmtEuro(cap),
          progress: cap == 0 ? 0 : spent / cap,
          footer: Row(
            children: [
              Expanded(child: _Pair(fmtEuro(spent), 'Dépensés')),
              Expanded(
                child: _Pair(
                  fmtEuro(left < 0 ? 0 : left),
                  left < 0 ? 'Dépassé de ${fmtEuro(-left)}' : 'Restants',
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlineAction(
            'Modifier le budget',
            expand: false,
            onPressed: () => _editCap(context, cap),
          ),
        ),
        const GroupTitle('Repas avec tes réserves'),
        RowList(
          children: [
            for (final f in withStock)
              AlimoRow(
                leading: PhotoThumb(f.recipe.image),
                title: f.recipe.title,
                subtitle: fitCaption(f).split(' · ').last,
                onTap: () => push<void>(context, RecipeView(recipe: f.recipe)),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _editCap(BuildContext context, int cap) async {
    final scope = AppScope.of(context);
    final amount = TextEditingController(text: (cap / 100).toStringAsFixed(0));
    String? error;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Budget de la semaine',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            'Montant (€)',
            TextField(controller: amount, keyboardType: TextInputType.number),
          ),
          if (error != null) Note(error!, warm: true),
          sheetButtons(
            context,
            onSave: () {
              final c = parseCents(amount.text);
              if (c == null || c <= 0) {
                return setState(() => error = 'Indique un montant.');
              }
              Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
    );
    if (ok == true) {
      await scope.action.setWeeklyBudget(parseCents(amount.text)!);
    }
  }
}

class _Pair extends StatelessWidget {
  const new(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: AlimoText.rowTitle.copyWith(fontSize: 15)),
      Text(
        label,
        style: AlimoText.rowSub.copyWith(color: const Color(0xFF415A4C)),
      ),
    ],
  );
}
