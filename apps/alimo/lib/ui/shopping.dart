import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/magic_budget.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/prices.dart';
import 'package:alimo/ui/search.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

/// Planches 10.3 et 10.4 · Mes courses.
class ShoppingView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final items = scope.state.shopping;
    final estimate = items.fold<int>(
      0,
      (s, i) => s + (scope.priceOf(i)?.cents ?? 0),
    );
    final checked = items.where((i) => i.checked).length;
    final tracks = priceTracks(scope.state.purchases, lots: scope.state.lots);
    final baskets = compareBaskets(items, scope.state.purchases);
    Widget itemRow(ShoppingItem i) => AlimoRow(
      leading: Checkbox(
        value: i.checked,
        onChanged: (v) => scope.action.saveShoppingItem(i.copyWith(checked: v)),
      ),
      title: i.name,
      subtitle: [
        fmtQty(i.quantity, i.unit),
        if (trackFor(i.name, tracks)?.cheaperElsewhere case final s?)
          'moins cher chez ${s.store}',
        if (i.forMeals.isNotEmpty) 'pour ${i.forMeals}',
      ].join(' · '),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (scope.priceOf(i) case final p?)
            Text(
              p.estimated ? 'env. ${fmtEuro(p.cents)}' : fmtEuro(p.cents),
              style: AlimoText.rowSub,
            ),
          TextButton(
            onPressed: () async {
              final edited = await showShoppingForm(context, initial: i);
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
    );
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
        else if (items.every((i) => NeedLevel.parse(i.need) == null))
          RowList(children: [for (final i in items) itemRow(i)])
        else
          for (final level in <NeedLevel?>[...NeedLevel.values, null])
            if (items.where((i) => NeedLevel.parse(i.need) == level).toList()
                case final group when group.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 6),
                child: Text(
                  level?.label ?? 'Autres articles',
                  style: AlimoText.label,
                ),
              ),
              RowList(children: [for (final i in group) itemRow(i)]),
              const SizedBox(height: 6),
            ],
        if (estimate > 0)
          Note(
            'Panier estimé : ${fmtEuro(estimate)} · « env. » : d’après le dernier prix que tu as payé',
          ),
        if (baskets.length > 1) ...[
          const GroupTitle('Où faire ces courses'),
          RowList(
            children: [
              for (final (n, b) in baskets.indexed)
                AlimoRow(
                  leading: RowMark(
                    n == 0 ? Icons.savings_outlined : Icons.storefront_outlined,
                  ),
                  title: b.store,
                  subtitle: n == 0
                      ? 'Le moins cher pour ${b.priced} article${b.priced > 1 ? 's' : ''} sur ${b.total}'
                      : '+${fmtEuro(b.cents - baskets.first.cents)} pour les mêmes articles',
                  trailing: Text(fmtEuro(b.cents), style: AlimoText.rowTitle),
                  chevron: false,
                ),
            ],
          ),
          const Note(
            'D’après les derniers prix que tu as payés dans chaque magasin, pour les articles connus partout.',
          ),
        ],
        const SizedBox(height: 4),
        RowList(
          children: [
            AlimoRow(
              leading: const RowMark(Icons.shopping_basket_outlined),
              title: 'Mon budget',
              subtitle: 'Plafond et achats enregistrés',
              onTap: () => push<void>(context, const BudgetView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.auto_awesome_outlined),
              title: 'Magic Budget',
              subtitle: 'Des repas et une liste pour ton budget',
              onTap: () => push<void>(context, const MagicBudgetView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.sell_outlined),
              title: 'Mes prix',
              subtitle: tracks.isEmpty
                  ? 'Ce que tu paies, achat après achat'
                  : '${tracks.length} aliment${tracks.length > 1 ? 's' : ''} suivi${tracks.length > 1 ? 's' : ''}',
              onTap: () => push<void>(context, const PricesView()),
            ),
          ],
        ),
      ],
    );
  }

  /// Planche 11.1 · Confirmer les achats : le prix de chaque article (prérempli
  /// avec le dernier payé) et le total réellement payé, remises comprises.
  Future<void> _confirmPurchase(BuildContext context) async {
    final scope = AppScope.of(context);
    final checked = scope.state.shopping.where((i) => i.checked).toList();
    String money(int? c) =>
        c == null ? '' : (c / 100).toStringAsFixed(2).replaceAll('.', ',');
    final fields = {
      for (final i in checked)
        i.id: TextEditingController(text: money(scope.priceOf(i)?.cents)),
    };
    int sum() => fields.values.fold(0, (s, c) => s + (parseCents(c.text) ?? 0));
    final total = TextEditingController(text: money(sum() == 0 ? null : sum()));
    var totalEdited = false;
    final store = TextEditingController();
    String? error;
    final ok = await showAlimoSheet<bool>(
      context,
      title: 'Confirmer les achats',
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Le prix de chaque article sert au coût des recettes et au suivi des prix. Laisse vide si tu ne sais pas.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 10),
          for (final i in checked)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${i.name} · ${fmtQty(i.quantity, i.unit)}',
                      style: AlimoText.label,
                    ),
                  ),
                  SizedBox(
                    width: 96,
                    child: TextField(
                      controller: fields[i.id],
                      textAlign: TextAlign.end,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(suffixText: '€'),
                      onChanged: (_) {
                        if (!totalEdited) {
                          setState(() => total.text = money(sum()));
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          FieldLabel(
            'Total réellement payé (€)',
            TextField(
              controller: total,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => totalEdited = true,
            ),
          ),
          FieldLabel(
            'Magasin (facultatif)',
            TextField(
              controller: store,
              textCapitalization: TextCapitalization.words,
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
    final drafts = await scope.action.recordPurchase(
      parseCents(total.text)!,
      prices: {
        for (final e in fields.entries)
          if (parseCents(e.value.text) case final c? when c > 0) e.key: c,
      },
      store: store.text,
    );
    // Prix partagés pour la zone, si la personne l'a accepté (spec 018).
    unawaited(scope.account.contributePurchase(scope.state.purchases.last));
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
    final today = dayOf(scope.now);
    final monthStart = DateTime(today.year, today.month);
    final monthEnd = DateTime(today.year, today.month + 1, 0, 23, 59);
    final monthSpent = scope.action.spentBetween(monthStart, monthEnd);
    final waste = wasteSummary(scope.state.outcomes, monthStart, monthEnd);
    final recent = scope.state.purchases.reversed.take(5).toList();
    final visits = scope.state.purchases
        .where((p) => !p.date.isBefore(monthStart))
        .length;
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
        GroupTitle('Ce mois-ci · ${fmtMonth(today)}'),
        RowList(
          children: [
            AlimoRow(
              leading: const RowMark(Icons.auto_awesome_outlined),
              title: 'Magic Budget',
              subtitle: 'Composer des repas qui tiennent dans un budget',
              onTap: () => push<void>(context, const MagicBudgetView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.sell_outlined),
              title: 'Mes prix',
              subtitle: 'Évolution et comparaison des magasins',
              onTap: () => push<void>(context, const PricesView()),
            ),
            AlimoRow(
              leading: const RowMark(Icons.receipt_long_outlined),
              title: '${fmtEuro(monthSpent)} de courses',
              subtitle:
                  '$visits passage${visits > 1 ? 's' : ''} en caisse enregistré${visits > 1 ? 's' : ''}',
            ),
            AlimoRow(
              tone: waste.lost > 0 ? RowTone.alert : RowTone.plain,
              leading: const RowMark(Icons.delete_outline),
              title: waste.lost == 0
                  ? 'Rien de jeté'
                  : waste.lostCents > 0
                  ? '${fmtEuro(waste.lostCents)} jetés'
                  : '${waste.lost} aliment${waste.lost > 1 ? 's' : ''} jeté${waste.lost > 1 ? 's' : ''}',
              subtitle: waste.lost == 0
                  ? 'Continue comme ça'
                  : '${waste.lost} aliment${waste.lost > 1 ? 's' : ''} · la valeur vient des prix payés',
            ),
            if (waste.usedShare case final share?)
              AlimoRow(
                leading: const RowMark(Icons.restaurant_outlined),
                title: '${(share * 100).round()} % mangé ou donné',
                subtitle:
                    'Sur ${fmtEuro(waste.eatenCents + waste.givenCents + waste.lostCents)} d’aliments sortis de ta cuisine ce mois-ci',
              ),
          ],
        ),
        if (recent.isNotEmpty) ...[
          const GroupTitle('Derniers achats'),
          RowList(
            children: [
              for (final p in recent)
                AlimoRow(
                  leading: const RowMark(Icons.shopping_bag_outlined),
                  title: fmtEuro(p.totalCents),
                  subtitle: [
                    fmtDate(p.date),
                    if (p.store.isNotEmpty) p.store,
                    '${p.items.length} article${p.items.length > 1 ? 's' : ''}',
                  ].join(' · '),
                  onTap: () => push<void>(context, PurchaseView(purchase: p)),
                ),
            ],
          ),
        ],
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

/// Planche 11.2 · Un passage en caisse : ce qui a été payé, ligne à ligne,
/// avec le prix au kilo ou au litre pour comparer.
class PurchaseView extends StatelessWidget {
  const new({required this.purchase, super.key});
  final Purchase purchase;

  @override
  Widget build(BuildContext context) {
    final p = purchase;
    final priced = p.lines.fold<int>(0, (s, l) => s + (l.priceCents ?? 0));
    return AlimoScreen(
      header: 'Courses',
      title: fmtEuro(p.totalCents),
      subtitle: [fmtDate(p.date), if (p.store.isNotEmpty) p.store].join(' · '),
      children: [
        RowList(
          children: [
            if (p.lines.isEmpty)
              for (final name in p.items) AlimoRow(title: name)
            else
              for (final l in p.lines)
                AlimoRow(
                  leading: FoodThumb(l.name),
                  title: l.name,
                  onTap: l.priceCents == null
                      ? null
                      : () =>
                            push<void>(context, PriceDetailView(name: l.name)),
                  subtitle: [
                    fmtQty(l.quantity, l.unit),
                    if (l.priceCents case final c?)
                      if (unitPrice(c, l.quantity, l.unit) case final u?)
                        '${fmtEuro(u.cents)} / ${u.per}',
                  ].join(' · '),
                  trailing: l.priceCents == null
                      ? Text('prix non indiqué', style: AlimoText.small)
                      : Text(fmtEuro(l.priceCents!), style: AlimoText.rowTitle),
                ),
          ],
        ),
        if (priced > 0 && priced != p.totalCents)
          Note(
            priced > p.totalCents
                ? 'Remises : ${fmtEuro(priced - p.totalCents)} de moins que la somme des lignes.'
                : 'Lignes sans prix ou hors liste : ${fmtEuro(p.totalCents - priced)}.',
          ),
      ],
    );
  }
}
