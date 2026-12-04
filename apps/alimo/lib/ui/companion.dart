import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Planches 12.1 et 12.2 · Demander à Alimo (spec 012). Les réponses viennent
/// de ce qu'Alimo sait déjà : stock, dates, registre de conservation, prix
/// payés, recettes. Rien n'est inventé ; la sécurité suit le moteur.
class CompanionView extends StatefulWidget {
  const new({super.key});
  @override
  State<CompanionView> createState() => _CompanionViewState();
}

class _CompanionViewState extends State<CompanionView> {
  static const _kDetailed = 'alimo.companion.detailed';
  static const _ideas = [
    'Qu’est-ce qui doit partir ?',
    'Quoi faire ce soir ?',
    'Le yaourt est encore bon ?',
    'Où ranger les champignons ?',
  ];

  final question = TextEditingController();
  final List<(String, CompanionAnswer)> _talk = [];
  var _detailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted) setState(() => _detailed = p.getBool(_kDetailed) ?? false);
    } on Object {
      // Préférence indisponible : réponses courtes.
    }
  }

  Future<void> _setDetailed(bool on) async {
    setState(() => _detailed = on);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kDetailed, on);
    } on Object {
      // Le choix vaut au moins pour cette fois.
    }
  }

  void _ask([String? text]) {
    final q = (text ?? question.text).trim();
    if (q.isEmpty) return;
    final scope = AppScope.of(context);
    final a = answer(
      q,
      lots: scope.state.lots,
      suggested: scope.suggested,
      now: scope.now,
      guide: scope.action.guide,
      prices: scope.priceBook,
    );
    setState(() {
      _talk.insert(0, (q, a));
      question.clear();
    });
  }

  @override
  void dispose() {
    question.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlimoScreen(
      header: 'Compagnon',
      title: 'Demander à Alimo',
      children: [
        if (_talk.isEmpty) ...[
          Container(
            height: 151,
            clipBehavior: Clip.antiAlias,
            padding: const EdgeInsets.only(left: 10, top: 10),
            decoration: BoxDecoration(
              color: AlimoColors.sage,
              borderRadius: BorderRadius.circular(AlimoRadius.guide),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Une question sur ta cuisine ?',
                        style: AlimoText.guideTitle,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Dates, rangement, ce qu’il reste, quoi cuisiner : je réponds avec ce que je sais déjà.',
                        style: AlimoText.small,
                      ),
                    ],
                  ),
                ),
                Image.asset(
                  'assets/images/alimo-clair-personnage.png',
                  width: 105,
                  height: 146,
                  fit: BoxFit.contain,
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final idea in _ideas)
              ActionChip(label: Text(idea), onPressed: () => _ask(idea)),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: question,
          textInputAction: TextInputAction.send,
          decoration: InputDecoration(
            hintText: 'Pose ta question',
            suffixIcon: IconButton(
              tooltip: 'Demander',
              icon: const Icon(Icons.send),
              onPressed: _ask,
            ),
          ),
          onSubmitted: (_) => _ask(),
        ),
        const SizedBox(height: 8),
        FieldLabel(
          'Réponses',
          Segmented<bool>(
            values: const [false, true],
            selected: _detailed,
            label: (d) => d ? 'Détaillées' : 'Courtes',
            onChanged: _setDetailed,
          ),
        ),
        for (final (q, a) in _talk) _Exchange(q, a, detailed: _detailed),
      ],
    );
  }
}

class _Exchange extends StatelessWidget {
  const new(this.question, this.answer, {required this.detailed});
  final String question;
  final CompanionAnswer answer;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final a = answer;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AlimoColors.forest,
                borderRadius: BorderRadius.circular(AlimoRadius.note),
              ),
              child: Text(
                question,
                style: AlimoText.label.copyWith(color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Note([a.text, if (detailed) ...a.details].join('\n\n'), warm: a.warn),
          if (a.toAdd case final item?) ...[
            const SizedBox(height: 6),
            OutlineAction(
              'Ajouter « $item » aux courses',
              icon: Icons.add_shopping_cart_outlined,
              onPressed: () async {
                await scope.action.saveShoppingItem(
                  ShoppingItem(
                    id: newId(),
                    name: item,
                    quantity: 1,
                    unit: 'pièces',
                  ),
                );
                if (context.mounted) {
                  toast(context, '« $item » ajouté aux courses');
                }
              },
            ),
          ],
          if (a.lots.isNotEmpty || a.recipes.isNotEmpty) ...[
            const SizedBox(height: 6),
            RowList(
              children: [
                for (final l in a.lots.take(3))
                  AlimoRow(
                    leading: FoodThumb.lot(l),
                    title: l.name,
                    subtitle: lotSubtitle(l, scope.now),
                    onTap: () =>
                        push<void>(context, LotDetailView(lotId: l.id)),
                  ),
                for (final f in a.recipes)
                  AlimoRow(
                    leading: PhotoThumb(f.recipe.image),
                    title: f.recipe.title,
                    subtitle: fitCaption(f).split(' · ').last,
                    onTap: () =>
                        push<void>(context, RecipeView(recipe: f.recipe)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
