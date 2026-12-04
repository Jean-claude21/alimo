import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/planning.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// Spec 020 · Magic Budget : un budget, une durée, des personnes → un plan de
// repas et ses achats, avec les hypothèses. Rien n'est promis sans prix.

const _horizons = [3, 7, 14];

String _slotsLabel(List<String> s) =>
    s.length > 1 ? 'Midi et soir' : 'Les soirs';

class MagicBudgetView extends StatefulWidget {
  const new({super.key});

  @override
  State<MagicBudgetView> createState() => _MagicBudgetViewState();
}

class _MagicBudgetViewState extends State<MagicBudgetView> {
  late final TextEditingController _budget;
  var _days = 7;
  var _both = false;
  late int _people;
  var _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final scope = AppScope.of(context);
    _people = scope.state.members.length.clamp(1, 12);
    _budget = TextEditingController(
      text: (scope.state.weeklyBudgetCents / 100).toStringAsFixed(0),
    );
    _ready = true;
  }

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final cents = parseCents(_budget.text) ?? 0;
    final request = BudgetRequest(
      budgetCents: cents,
      days: _days,
      people: _people,
      slots: _both ? const ['midi', 'soir'] : const ['soir'],
    );
    final candidates = scope.suggested;
    final book = scope.priceBook;
    final plan = composeBudget(
      request,
      candidates,
      scope.state.lots,
      book,
      scope.now,
      newId: newId,
    );
    final noPrices = book.points.isEmpty;
    final alternatives =
        !noPrices && plan.cost.priced > 0 && !plan.withinBudget && cents > 0
        ? budgetAlternatives(
            plan,
            candidates,
            scope.state.lots,
            book,
            scope.now,
          )
        : const <BudgetPlan>[];
    final cost = plan.cost;
    return AlimoScreen(
      header: 'Courses',
      title: 'Magic Budget',
      subtitle: 'Ton budget, ta durée, ton foyer : Alimo compose les repas.',
      actions: [
        PrimaryButton(
          plan.meals.isEmpty ? 'Aucun repas à proposer' : 'Adopter ce plan',
          onPressed: plan.meals.isEmpty ? null : () => _adopt(context, plan),
        ),
      ],
      children: [
        FieldLabel(
          'Budget (€)',
          TextField(
            controller: _budget,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
        ),
        FieldLabel(
          'Durée',
          Segmented<int>(
            values: _horizons,
            selected: _days,
            label: (d) => '$d jours',
            onChanged: (d) => setState(() => _days = d),
          ),
        ),
        FieldLabel(
          'Repas',
          Segmented<bool>(
            values: const [false, true],
            selected: _both,
            label: (b) => b ? 'Midi et soir' : 'Les soirs',
            onChanged: (b) => setState(() => _both = b),
          ),
        ),
        _People(_people, (n) => setState(() => _people = n)),
        const SizedBox(height: 10),
        if (noPrices)
          const Note(
            'Alimo a besoin de prix payés pour chiffrer un plan. Indique le prix des articles en validant tes courses : le plan ci-dessous n’a pas encore de coût.',
            warm: true,
          )
        else if (cost.priced == 0 && cost.unpriced.isEmpty)
          MeasureCard(
            label: 'Achats pour ${plan.meals.length} repas',
            value: fmtEuro(0),
            caption: 'Rien à acheter : tout est dans ta cuisine',
          )
        else if (cost.priced == 0)
          MeasureCard(
            label: 'Achats pour ${plan.meals.length} repas',
            value: 'Non chiffré',
            caption:
                'Aucun de ces achats n’a encore de prix payé : impossible de dire s’ils tiennent dans ${fmtEuro(cents)}',
          )
        else
          MeasureCard(
            label: 'Achats estimés pour ${plan.meals.length} repas',
            value: cost.reliable
                ? fmtEuro(cost.cents)
                : 'au moins ${fmtEuro(cost.cents)}',
            progress: cents == 0 ? null : cost.cents / cents,
            caption: [
              if (cents > 0 && plan.withinBudget)
                '${fmtEuro(cents - cost.cents)} de marge sur ${fmtEuro(cents)}',
              if (cents > 0 && !plan.withinBudget)
                'Il manque ${fmtEuro(cost.cents - cents)} sur ${fmtEuro(cents)}',
              if (plan.meals.isNotEmpty)
                '${fmtEuro((plan.perMealCents / _people).round())} par personne et par repas',
            ].join(' · '),
          ),
        if (!noPrices && cost.unpriced.isNotEmpty)
          Note(
            'Sans prix connu : ${cost.unpriced.take(6).join(', ')}${cost.unpriced.length > 6 ? '…' : ''}. ${cost.priced == 0
                ? 'Indique leur prix en validant tes courses.'
                : cost.reliable
                ? 'Le total sera un peu plus élevé.'
                : 'Trop d’achats sans prix : ce total n’est qu’un minimum.'}',
            warm: !cost.reliable,
          ),
        if (!noPrices &&
            cost.priced > 0 &&
            !plan.withinBudget &&
            cents > 0) ...[
          const GroupTitle('Ce qui tient dans ce budget'),
          if (alternatives.isEmpty)
            const Note(
              'Avec les prix que tu as payés, même un jour ne tient pas dans ce montant. Augmente le budget ou ajoute des prix pour affiner.',
              warm: true,
            )
          else
            RowList(
              children: [
                for (final a in alternatives)
                  AlimoRow(
                    leading: const RowMark(Icons.tune),
                    title:
                        '${_slotsLabel(a.request.slots)} sur ${a.request.days} jour${a.request.days > 1 ? 's' : ''}',
                    subtitle:
                        '${a.meals.length} repas · ${fmtEuro(a.cost.cents)}',
                    onTap: () => setState(() {
                      _both = a.request.slots.length > 1;
                      if (_horizons.contains(a.request.days)) {
                        _days = a.request.days;
                      } else {
                        _days = _horizons.lastWhere(
                          (h) => h <= a.request.days,
                          orElse: () => _horizons.first,
                        );
                      }
                    }),
                  ),
              ],
            ),
        ],
        if (plan.meals.isNotEmpty) ...[
          const GroupTitle('Les repas'),
          RowList(
            children: [
              for (final m in plan.meals)
                if (scope.content.recipe(m.recipeId) case final r?)
                  AlimoRow(
                    leading: PhotoThumb(r.image),
                    title: r.title,
                    subtitle:
                        '${dayLabel(m.day, scope.now)} · ${m.slot == 'midi' ? 'midi' : 'soir'} · ${r.minutes} min',
                    onTap: () => push<void>(context, RecipeView(recipe: r)),
                  ),
            ],
          ),
        ],
        if (plan.needs.isNotEmpty) ...[
          GroupTitle('À acheter · ${plan.needs.length}'),
          RowList(
            children: [
              for (final n in plan.needs)
                AlimoRow(
                  title: n.name,
                  subtitle: [
                    fmtQty(n.quantity, n.unit),
                    n.level.label.toLowerCase(),
                  ].join(' · '),
                  chevron: false,
                ),
            ],
          ),
        ],
        const Note(
          'Hypothèses : derniers prix que tu as payés, par paquets entiers ; ce qui est déjà dans ta cuisine est utilisé d’abord ; aucune recette avec un allergène d’un membre.',
        ),
      ],
    );
  }

  Future<void> _adopt(BuildContext context, BudgetPlan plan) async {
    final scope = AppScope.of(context);
    await scope.action.adoptPlan(plan.meals);
    await scope.action.addPlanNeeds(plan.needs);
    if (!context.mounted) return;
    toast(context, 'Plan adopté : repas prévus et liste à jour');
    await push<void>(context, const PlanningView());
  }
}

class _People extends StatelessWidget {
  const new(this.people, this.onChanged);
  final int people;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          '$people personne${people > 1 ? 's' : ''}',
          style: AlimoText.label,
        ),
      ),
      IconButton.outlined(
        tooltip: 'Une personne de moins',
        onPressed: people > 1 ? () => onChanged(people - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      const SizedBox(width: 8),
      IconButton.outlined(
        tooltip: 'Une personne de plus',
        onPressed: people < 12 ? () => onChanged(people + 1) : null,
        icon: const Icon(Icons.add),
      ),
    ],
  );
}
