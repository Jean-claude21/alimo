import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/privacy.dart';
import 'package:alimo_capture/alimo_capture.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Spec 007 · Recettes du foyer : collées, dictées ou écrites, rangées par
// Alimo (règles locales, ou l'IA si le foyer l'a acceptée), toujours
// relues avant d'entrer. Elles vivent avec la mémoire du foyer et passent
// partout où passent les recettes d'Alimo (modes, semaine, Magic Budget).

const _tags = [
  'rapide',
  'végétarien',
  'monde',
  'famille',
  'petit budget',
  'batch',
  'mijoté',
  'dessert',
];

String _num(double q) =>
    q == q.roundToDouble() ? '${q.round()}' : '$q'.replaceAll('.', ',');

/// Une ligne d'ingrédient telle qu'on l'écrirait (« 500 g Bœuf »), relue
/// ensuite par [ingredientLine].
String ingredientText(Ingredient i) {
  final opt = i.optional && i.unit != 'au goût' ? ' (facultatif)' : '';
  return switch (i.unit) {
    'au goût' => i.name,
    'pièces' => '${_num(i.quantity)} ${i.name}$opt',
    _ => '${_num(i.quantity)} ${i.unit} ${i.name}$opt',
  };
}

/// Planche 08 · Mes recettes.
class MyRecipesView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final mine = scope.state.recipes;
    return AlimoScreen(
      header: 'Repas',
      title: 'Mes recettes',
      subtitle: 'Les plats du foyer, partagés avec lui.',
      actions: [
        PrimaryButton(
          'Ajouter une recette',
          icon: Icons.add,
          onPressed: () => push<void>(context, const RecipeEditorView()),
        ),
      ],
      children: [
        if (mine.isEmpty)
          const Note(
            'Colle une recette trouvée ailleurs, dicte celle de la famille ou écris-la : Alimo la range en ingrédients et en étapes, tu relis. Elle entre ensuite dans les idées, la semaine et Magic Budget.',
          )
        else
          RowList(
            children: [
              for (final r in mine)
                AlimoRow(
                  leading: PhotoThumb(r.image),
                  title: r.title,
                  subtitle: fitCaption(fit(r, scope.state.lots, scope.now)),
                  onTap: () => push<void>(context, RecipeView(recipe: r)),
                ),
            ],
          ),
      ],
    );
  }
}

/// Ajouter ou modifier une recette du foyer.
class RecipeEditorView extends StatefulWidget {
  const new({this.recipe, super.key});
  final Recipe? recipe;

  @override
  State<RecipeEditorView> createState() => _RecipeEditorViewState();
}

class _RecipeEditorViewState extends State<RecipeEditorView> {
  final source = TextEditingController();
  final title = TextEditingController();
  final minutes = TextEditingController();
  final servings = TextEditingController();
  final ingredients = TextEditingController();
  final steps = TextEditingController();
  final note = TextEditingController();
  final speech = SpeechToText();
  late final String id = widget.recipe?.id ?? 'perso-${newId()}';
  String? image;
  final tags = <String>{};
  late bool reading = widget.recipe == null;
  bool busy = false;
  bool listening = false;
  String? message;

  @override
  void initState() {
    super.initState();
    if (widget.recipe case final r?) _fill(r);
  }

  void _fill(Recipe r) {
    title.text = r.title;
    minutes.text = '${r.minutes}';
    servings.text = '${r.servings}';
    ingredients.text = r.ingredients.map(ingredientText).join('\n');
    steps.text = r.steps.map((s) => s.text).join('\n');
    note.text = r.note;
    image = r.image ?? image;
    tags
      ..clear()
      ..addAll(r.tags);
  }

  @override
  void dispose() {
    unawaited(speech.cancel());
    for (final c in [source, title, minutes, servings, ingredients, steps]) {
      c.dispose();
    }
    note.dispose();
    super.dispose();
  }

  Future<void> _dictate() async {
    if (listening) {
      await speech.stop();
      return;
    }
    final ok = await speech.initialize(
      onStatus: (s) {
        if (mounted && (s == 'done' || s == 'notListening')) {
          setState(() => listening = false);
        }
      },
      onError: (_) {
        if (mounted) setState(() => listening = false);
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(
        () => message = 'La dictée n’est pas disponible ici. Utilise la dictée de ton clavier.',
      );
      return;
    }
    final before = source.text.trim();
    setState(() {
      listening = true;
      message = null;
    });
    await speech.listen(
      onResult: (r) {
        if (!mounted) return;
        setState(
          () => source.text = [
            before,
            r.recognizedWords,
          ].where((s) => s.isNotEmpty).join('\n'),
        );
      },
      listenOptions: SpeechListenOptions(
        localeId: 'fr_FR',
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _read() async {
    final text = source.text.trim();
    if (text.length < 10) {
      setState(
        () =>
            message = 'Écris au moins le nom du plat et quelques ingrédients.',
      );
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    final scope = AppScope.of(context);
    Recipe? r;
    if (scope.account.signedIn && await ensureAiConsent(context)) {
      r = await scope.account.aiRecipe(text, id: id);
    }
    r ??= parseRecipeText(text, id: id);
    if (!mounted) return;
    setState(() {
      _fill(r!);
      busy = false;
      reading = false;
      message = r.ingredients.isEmpty || r.steps.isEmpty
          ? 'Alimo n’a pas tout trouvé : complète les ingrédients et les étapes.'
          : 'Relis : chaque ligne d’ingrédient donne la quantité, l’unité et l’aliment.';
    });
  }

  List<Ingredient> get _ingredients => [
    for (final l in ingredients.text.split('\n')) ?ingredientLine(l),
  ];

  List<RecipeStep> get _steps => [
    for (final l in steps.text.split('\n'))
      if (l.trim().replaceFirst(RegExp(r'^\s*(\d+\s*[.)]|[-–•*])\s*'), '')
          case final t when t.isNotEmpty)
        RecipeStep(
          t[0].toUpperCase() + t.substring(1),
          timerMinutes: switch (minutesIn(t)) {
            0 => null,
            final m => m,
          },
        ),
  ];

  Future<void> _save() async {
    final ing = _ingredients;
    final st = _steps;
    final name = title.text.trim();
    if (name.isEmpty || ing.isEmpty || st.isEmpty) {
      toast(context, 'Il faut un nom, au moins un ingrédient et une étape');
      return;
    }
    final scope = AppScope.of(context);
    final recipe = Recipe(
      id: id,
      title: name,
      minutes: int.tryParse(minutes.text.trim())?.clamp(1, 24 * 60) ?? 30,
      servings: int.tryParse(servings.text.trim())?.clamp(1, 40) ?? 4,
      kcalPerServing: widget.recipe?.kcalPerServing ?? 0,
      image: image,
      tags: [
        for (final t in _tags)
          if (tags.contains(t)) t,
      ],
      ingredients: ing,
      steps: st,
      personal: true,
      note: note.text.trim(),
    );
    await scope.action.saveRecipe(recipe);
    if (!mounted) return;
    toast(
      context,
      widget.recipe == null ? 'Recette ajoutée' : 'Recette enregistrée',
    );
    Navigator.of(context).pop();
    if (widget.recipe == null) {
      await push<void>(context, RecipeView(recipe: recipe));
    }
  }

  Future<void> _delete() async {
    final yes = await showAlimoSheet<bool>(
      context,
      title: 'Supprimer cette recette ?',
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Elle disparaît pour tout le foyer, avec les repas encore prévus.',
            style: AlimoText.small,
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            'Supprimer',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 6),
          OutlineAction(
            'Garder',
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final scope = AppScope.of(context);
    await scope.action.deleteRecipe(id);
    if (!mounted) return;
    toast(context, 'Recette supprimée');
    Navigator.of(context)
      ..pop()
      ..pop();
  }

  Future<void> _photo() async {
    final p = await pickProductPhoto(
      context,
      title: 'Photo du plat',
      reason: 'Une photo de ton plat, pour le reconnaître dans les idées.',
      // Voyage avec la mémoire du foyer : 480 px suffisent à l'écran.
      size: 480,
      quality: 65,
    );
    if (p != null && mounted) setState(() => image = p);
  }

  @override
  Widget build(BuildContext context) =>
      reading ? _readingScreen(context) : _form(context);

  Widget _readingScreen(BuildContext context) => AlimoScreen(
    header: 'Repas',
    title: 'Nouvelle recette',
    subtitle: 'Colle-la, dicte-la ou écris-la : Alimo la range, tu relis.',
    actions: [
      PrimaryButton(
        busy ? 'Lecture…' : 'Ranger la recette',
        icon: Icons.auto_awesome_outlined,
        onPressed: busy ? null : _read,
      ),
      OutlineAction(
        'Remplir champ par champ',
        onPressed: busy ? null : () => setState(() => reading = false),
      ),
    ],
    children: [
      TextField(
        controller: source,
        minLines: 9,
        maxLines: 18,
        keyboardType: TextInputType.multiline,
        decoration: const InputDecoration(
          hintText: 'Poulet yassa de tata Awa\nPour 4 personnes\n1 poulet\n6 oignons\n2 citrons\nFais mariner le poulet 2 h…',
        ),
      ),
      const SizedBox(height: 8),
      OutlineAction(
        listening ? 'J’écoute… appuie pour arrêter' : 'Dicter la recette',
        icon: listening ? Icons.stop_circle_outlined : Icons.mic_none,
        onPressed: busy ? null : _dictate,
      ),
      if (message case final m?) Note(m, warm: true),
    ],
  );

  Widget _form(BuildContext context) {
    final read = _ingredients.length;
    final lines = ingredients.text
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .length;
    return AlimoScreen(
      header: 'Repas',
      title: widget.recipe == null ? 'Nouvelle recette' : 'Modifier',
      actions: [
        PrimaryButton('Enregistrer', onPressed: _save),
        if (widget.recipe != null)
          OutlineAction(
            'Supprimer la recette',
            icon: Icons.delete_outline,
            onPressed: _delete,
          ),
      ],
      children: [
        if (image != null)
          GestureDetector(
            onTap: _photo,
            child: HeroPhoto(asset: image, short: true),
          )
        else
          OutlineAction(
            'Ajouter une photo du plat',
            icon: Icons.photo_camera_outlined,
            onPressed: _photo,
          ),
        if (message case final m?) Note(m),
        FieldLabel(
          'Nom du plat',
          TextField(
            controller: title,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: FieldLabel(
                'Minutes en tout',
                TextField(
                  controller: minutes,
                  keyboardType: TextInputType.number,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FieldLabel(
                'Portions',
                TextField(
                  controller: servings,
                  keyboardType: TextInputType.number,
                ),
              ),
            ),
          ],
        ),
        FieldLabel(
          'Ingrédients · un par ligne',
          TextField(
            controller: ingredients,
            minLines: 4,
            maxLines: 14,
            keyboardType: TextInputType.multiline,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: '500 g bœuf\n2 c. à soupe huile\n1 oignon\nSel',
            ),
          ),
        ),
        Text(
          lines == 0
              ? 'Quantité, unité, aliment : « 500 g bœuf », « 2 oignons ».'
              : read == lines
              ? '$read ingrédient${read > 1 ? 's' : ''} lu${read > 1 ? 's' : ''}'
              : '$read ingrédient${read > 1 ? 's' : ''} lu${read > 1 ? 's' : ''} sur $lines lignes : raccourcis les lignes trop longues',
          style: AlimoText.small,
        ),
        const SizedBox(height: 4),
        FieldLabel(
          'Étapes · une par ligne',
          TextField(
            controller: steps,
            minLines: 4,
            maxLines: 18,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        const GroupTitle('Repères'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in _tags)
              ChoicePill(
                t,
                selected: tags.contains(t),
                onTap: () => setState(
                  () => tags.contains(t) ? tags.remove(t) : tags.add(t),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        FieldLabel(
          'Un mot sur cette recette',
          TextField(
            controller: note,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'La version de mamie, sans piment pour les petits…',
            ),
          ),
        ),
      ],
    );
  }
}
