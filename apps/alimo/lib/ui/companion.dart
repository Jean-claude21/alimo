import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

/// Planches 12.1 et 12.2 · Demander à Alimo. Les idées sont tirées du stock
/// par le moteur ; le compagnon IA (spec 012) utilisera les mêmes outils.
class CompanionView extends StatefulWidget {
  const new({super.key});
  @override
  State<CompanionView> createState() => _CompanionViewState();
}

class _CompanionViewState extends State<CompanionView> {
  final question = TextEditingController();
  List<RecipeFit>? answer;
  String? error;

  void _ask() {
    final scope = AppScope.of(context);
    if (question.text.trim().isEmpty) {
      setState(
        () => error =
            'Écris ta question, par exemple « quoi faire avec mes tomates ? »',
      );
      return;
    }
    final words = normalize(question.text)
        .split(' ')
        .where((w) => w.length > 2)
        .toSet();
    final mentioned = scope.suggested
        .where(
          (f) => f.recipe.ingredients.any(
            (i) => normalize(i.name).split(' ').any(words.contains),
          ),
        )
        .toList();
    setState(() {
      error = null;
      answer = (mentioned.isEmpty ? scope.suggested : mentioned)
          .take(2)
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlimoScreen(
      header: 'Compagnon',
      title: 'Demander à Alimo',
      actions: [
        OutlineAction(
          'Voir les recettes',
          onPressed: () => push<void>(context, const DiscoverView()),
        ),
      ],
      children: [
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
                      'Qu’est-ce qu’on cuisine ?',
                      style: AlimoText.guideTitle,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Je te propose un repas selon ce qu’il y a dans ta cuisine.',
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
        FieldLabel(
          'Ta question',
          TextField(
            controller: question,
            decoration: const InputDecoration(
              hintText: 'Quoi faire avec mes tomates ?',
            ),
            onSubmitted: (_) => _ask(),
            onChanged: (_) => setState(() => error = null),
          ),
        ),
        if (error != null)
          Text(
            error!,
            style: AlimoText.small.copyWith(color: AlimoColors.peachText),
          ),
        PrimaryButton('Demander', onPressed: _ask),
        if (answer != null) ...[
          const SizedBox(height: 8),
          Text(
            'Voici ${answer!.length} idée${answer!.length > 1 ? 's' : ''} tirée${answer!.length > 1 ? 's' : ''} de ton stock.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 6),
          RowList(
            children: [
              for (final f in answer!)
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
    );
  }
}
