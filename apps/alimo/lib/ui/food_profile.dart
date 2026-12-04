import 'package:alimo/app/scope.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// Spec 017 · Allergies, régimes et « à éviter » de chaque membre du foyer.

const _avoidIdeas = [
  'coriandre',
  'champignon',
  'piment',
  'oignon',
  'poivron',
  'olive',
];

/// Résumé d'un profil sur une ligne (« Allergie : lait · Végétarien »).
String profileSummary(FoodProfile p, ConstraintRules? rules) {
  if (p.isEmpty) return p.reviewed ? 'Rien à signaler' : 'À compléter';
  final allergies = [
    for (final id in p.allergies) rules?.allergen(id)?.label ?? id,
    ...p.otherAllergies,
  ];
  return [
    if (allergies.isNotEmpty)
      'Allergie${allergies.length > 1 ? 's' : ''} : ${allergies.join(', ').toLowerCase()}',
    for (final id in p.diets) rules?.diet(id)?.label ?? id,
    if (p.avoid.isNotEmpty) 'Évite : ${p.avoid.join(', ')}',
  ].join(' · ');
}

/// Le foyer n'a encore rien dit de ses allergies ni de ses régimes.
bool profilesToAsk(Household s) =>
    s.members.every((m) => m.profile.isEmpty && !m.profile.reviewed);

/// Profil alimentaire d'un membre.
class FoodProfileView extends StatefulWidget {
  const new({required this.memberId, super.key});
  final String memberId;

  @override
  State<FoodProfileView> createState() => _FoodProfileViewState();
}

class _FoodProfileViewState extends State<FoodProfileView> {
  FoodProfile? _p;
  final _other = TextEditingController();
  final _avoid = TextEditingController();

  @override
  void didUpdateWidget(FoodProfileView old) {
    super.didUpdateWidget(old);
    if (old.memberId != widget.memberId) _p = null;
  }

  @override
  void dispose() {
    _other.dispose();
    _avoid.dispose();
    super.dispose();
  }

  Member? get _member =>
      AppScope.of(context).state.members
          .where((m) => m.id == widget.memberId)
          .firstOrNull;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final rules = scope.action.rules;
    final m = _member;
    if (m == null || rules == null) {
      return const AlimoScreen(header: 'Profil alimentaire', children: []);
    }
    final p = _p ??= m.profile;
    final me = m.id == scope.state.members.first.id;
    final cautions = [
      for (final id in p.diets)
        if (rules.diet(id) case final d? when d.cautionNote.isNotEmpty)
          '${d.label} : ${d.cautionNote}.',
    ];

    return AlimoScreen(
      header: 'Profil alimentaire',
      title: me ? 'Ce que tu manges' : 'Ce que ${m.name} mange',
      subtitle:
          'Alimo signale les recettes et les produits qui ne conviennent pas, '
          'et les range en dernier.',
      actions: [
        PrimaryButton('Enregistrer', onPressed: () => _save(m)),
        if (p.isEmpty && !m.profile.reviewed)
          OutlineAction('Rien à signaler', onPressed: () => _save(m)),
      ],
      children: [
        const GroupTitle('Allergies'),
        Text(
          'Les 14 allergènes que l’étiquette doit signaler.',
          style: AlimoText.small,
        ),
        const SizedBox(height: 8),
        _Pills(
          children: [
            for (final a in rules.allergens)
              ChoicePill(
                a.label,
                selected: p.allergies.contains(a.id),
                onTap: () => setState(
                  () => _p = p.copyWith(allergies: _toggle(p.allergies, a.id)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        _Words(
          words: p.otherAllergies,
          controller: _other,
          hint: 'Autre allergie (ex. kiwi)',
          onChanged: (w) => setState(() => _p = p.copyWith(otherAllergies: w)),
        ),
        const GroupTitle('Régime'),
        _Pills(
          children: [
            for (final d in rules.diets)
              ChoicePill(
                d.label,
                selected: p.diets.contains(d.id),
                onTap: () => setState(
                  () => _p = p.copyWith(diets: _toggle(p.diets, d.id)),
                ),
              ),
          ],
        ),
        for (final c in cautions) Note(c),
        const GroupTitle('À éviter'),
        Text(
          'Intolérances, aliments que tu n’aimes pas : Alimo les signale sans '
          'bloquer.',
          style: AlimoText.small,
        ),
        const SizedBox(height: 8),
        _Words(
          words: p.avoid,
          controller: _avoid,
          hint: 'Un aliment (ex. coriandre)',
          ideas: [
            for (final w in _avoidIdeas)
              if (!p.avoid.contains(w)) w,
          ],
          onChanged: (w) => setState(() => _p = p.copyWith(avoid: w)),
        ),
        const SizedBox(height: 6),
        RowList(
          children: [
            AlimoRow(
              leading: const RowMark(Icons.lock_outline),
              title: 'Profil privé',
              subtitle: 'Ce qui est évité reste sur ce téléphone. Les allergies et le régime sont partagés avec le foyer, pour des repas sûrs.',
              chevron: false,
              trailing: Switch(
                value: p.private,
                activeTrackColor: AlimoColors.forest,
                onChanged: (on) => setState(() => _p = p.copyWith(private: on)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Note(rules.notice, warm: p.hasSafety),
        if (p.consentAt != null)
          QuietLink('Effacer ces informations', onTap: () => _erase(m)),
      ],
    );
  }

  static Set<String> _toggle(Set<String> s, String id) =>
      s.contains(id) ? ({...s}..remove(id)) : {...s, id};

  Future<void> _save(Member m) async {
    var p = (_p ?? m.profile).copyWith(reviewed: true);
    // Les mots tapés sans appuyer sur « Ajouter » comptent aussi.
    final other = _other.text.trim().toLowerCase();
    if (other.isNotEmpty && !p.otherAllergies.contains(other)) {
      p = p.copyWith(otherAllergies: [...p.otherAllergies, other]);
    }
    final avoid = _avoid.text.trim().toLowerCase();
    if (avoid.isNotEmpty && !p.avoid.contains(avoid)) {
      p = p.copyWith(avoid: [...p.avoid, avoid]);
    }
    if (p.hasSafety && p.consentAt == null) {
      final ok = await _consent(m);
      if (ok != true || !mounted) return;
      p = p.copyWith(consentAt: AppScope.of(context).now);
    }
    if (!mounted) return;
    final scope = AppScope.of(context);
    await scope.action.saveProfile(m.id, p);
    if (!mounted) return;
    toast(context, 'Profil enregistré');
    Navigator.of(context).pop();
  }

  Future<bool?> _consent(Member m) {
    final scope = AppScope.of(context);
    final online = scope.account.signedIn && scope.account.householdId != null;
    return showAlimoSheet<bool>(
      context,
      title: 'Une allergie est une donnée de santé',
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Alimo la garde ${online ? 'sur ce téléphone et dans ton foyer en ligne, visible par ses membres' : 'sur ce téléphone'}, '
            'seulement pour signaler les recettes et les produits à risque. '
            'Tu peux l’effacer à tout moment depuis ce profil.',
            style: AlimoText.body.copyWith(fontSize: 13, height: 1.45),
          ),
          sheetButtons(
            context,
            save: 'J’accepte',
            onSave: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }

  Future<void> _erase(Member m) async {
    await AppScope.of(context).action
        .saveProfile(m.id, const FoodProfile(reviewed: true));
    if (!mounted) return;
    toast(context, 'Informations effacées');
    Navigator.of(context).pop();
  }
}

class _Pills extends StatelessWidget {
  const new({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 6, runSpacing: 6, children: children);
}

/// Liste de mots libres : puces à retirer, champ, suggestions.
class _Words extends StatelessWidget {
  const new({
    required this.words,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.ideas = const [],
  });
  final List<String> words;
  final TextEditingController controller;
  final String hint;
  final List<String> ideas;
  final ValueChanged<List<String>> onChanged;

  void _add() {
    final w = controller.text.trim().toLowerCase();
    controller.clear();
    if (w.isNotEmpty && !words.contains(w)) onChanged([...words, w]);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (words.isNotEmpty) ...[
        _Pills(
          children: [
            for (final w in words)
              ChoicePill(
                '$w  ×',
                selected: true,
                onTap: () => onChanged([...words]..remove(w)),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(hintText: hint),
              onSubmitted: (_) => _add(),
            ),
          ),
          const SizedBox(width: 6),
          ChoicePill('Ajouter', onTap: _add),
        ],
      ),
      if (ideas.isNotEmpty) ...[
        const SizedBox(height: 8),
        _Pills(
          children: [
            for (final w in ideas)
              ChoicePill('+ $w', onTap: () => onChanged([...words, w])),
          ],
        ),
      ],
    ],
  );
}

// --- Avertissements ---------------------------------------------------------

/// Bandeau d'une vérification (lot, produit, recette). Rien si aucun membre
/// n'a rien déclaré. Ne dit jamais « sans risque ».
class ConstraintNotice extends StatelessWidget {
  const new(this.check, {this.okLine, this.showOk = false, super.key});
  final ConstraintCheck? check;

  /// Afficher aussi « rien trouvé » (recettes) ; sinon seulement un constat.
  final bool showOk;

  /// Phrase quand rien n'est trouvé (sinon la mention par défaut).
  final String? okLine;

  @override
  Widget build(BuildContext context) {
    final c = check;
    if (c == null || !c.checked) return const SizedBox.shrink();
    if (c.verdict == Verdict.ok && !showOk) return const SizedBox.shrink();
    final scope = AppScope.of(context);
    final rules = scope.action.rules;
    final named =
        scope.state.members.where((m) => !m.profile.isEmpty).length > 1;
    String what(Hit h) {
      final label = named ? h.label.toLowerCase() : h.label;
      final f = h.found;
      final why = switch (f) {
        'déclaré par la source' => ', déclaré sur l’étiquette',
        'traces possibles' => ', traces possibles',
        _ when normalize(f) == normalize(h.label) => '',
        _ => ', dans « ${f.toLowerCase()} »',
      };
      final text = h.verdict == Verdict.verify
          ? '$label : ${f.toLowerCase()}, ${switch (rules?.diet(h.id)?.cautionNote) {
              final n? when n.isNotEmpty => n,
              _ => 'à vérifier sur l’emballage',
            }}'
          : '$label$why';
      return named ? 'Pour ${h.member} : $text.' : '$text.';
    }

    String line(Hit h) => h.verdict == Verdict.unknown
        ? '${named ? 'Pour ${h.member} : i' : 'I'}ngrédients inconnus, lis l’étiquette avant.'
        : what(h);
    final v = c.verdict;
    final title = switch (v) {
      Verdict.blocked => 'Contient un allergène',
      Verdict.traces => 'Traces possibles d’un allergène',
      Verdict.conflict =>
        named
            ? 'Ne convient pas à tout le foyer'
            : 'Ne correspond pas à ton profil',
      Verdict.unknown => 'Impossible de vérifier les allergies',
      Verdict.verify => 'À vérifier sur l’emballage',
      Verdict.ok => 'Rien trouvé pour le foyer',
    };
    final order = [...c.hits]
      ..sort((a, b) => b.verdict.index.compareTo(a.verdict.index));
    return InfoPanel(
      warm: v.index >= Verdict.unknown.index && v != Verdict.verify,
      title: title,
      badge: 'Profil',
      lines: [
        if (v == Verdict.ok)
          okLine ??
              'Dans ce que Alimo connaît des ingrédients. L’étiquette fait foi.'
        else ...[
          for (final h in order) line(h),
          if (v == Verdict.blocked || v == Verdict.traces)
            'Alimo ne garantit rien : l’étiquette fait foi.',
        ],
      ],
    );
  }
}

/// Courte mention pour une carte de recette (« Lait pour Léa »).
String? constraintCaption(ConstraintCheck? c, int named) {
  if (c == null || !c.checked) return null;
  final worst = c.hits
      .where((h) => h.verdict == c.verdict)
      .map(
        (h) => named > 1
            ? '${h.label.toLowerCase()} pour ${h.member}'
            : h.label.toLowerCase(),
      )
      .toSet()
      .join(', ');
  return switch (c.verdict) {
    Verdict.blocked => 'Contient : $worst',
    Verdict.traces => 'Traces : $worst',
    Verdict.conflict => 'Ne convient pas : $worst',
    _ => null,
  };
}
