import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/companion.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/household.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/planning.dart';
import 'package:alimo/ui/shopping.dart';
import 'package:alimo/ui/use.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// La loupe (docs/design/NAVIGATION.md § 2) : chez toi, recettes, écrans,
// conseils, et toujours « ajouter aux courses ». Deux appuis au plus.

/// Un écran atteignable par ses mots.
class Destination {
  const new(this.title, this.subtitle, this.words, this.open, {this.image});
  final String title;
  final String subtitle;
  final String words;
  final String? image;
  final void Function(BuildContext context) open;
}

void Function(BuildContext) _push(Widget Function() screen) =>
    (context) => push<void>(context, screen());

void Function(BuildContext) _tab(int tab) =>
    (context) => goTab(context, tab);

void Function(BuildContext) _zone(Zone z) => (context) {
  showZone(z);
  goTab(context, 1);
};

/// Tous les écrans, avec les mots par lesquels on les cherche.
final List<Destination> destinations = [
  Destination(
    'Ajouter des courses',
    'Scanner, photo, ticket ou saisie',
    'ajouter scanner code barre photo ticket ranger acheter capture',
    _push(CaptureView.new),
    image: 'assets/images/groceries.jpg',
  ),
  Destination(
    'J’ai utilisé…',
    'Dire ce que tu as mangé, fini, jeté',
    'utilisé mangé fini jeté donné consommé bu dicter',
    _push(UseView.new),
  ),
  Destination(
    'Frigo',
    'Ce qu’il y a au frigo',
    'frigo réfrigérateur cuisine stock',
    _zone(Zone.frigo),
    image: 'assets/images/foods/legumes-frigo.jpg',
  ),
  Destination(
    'Placard',
    'Ce qu’il y a au placard',
    'placard épicerie stock cuisine',
    _zone(Zone.placard),
    image: 'assets/images/foods/epicerie-seche.jpg',
  ),
  Destination(
    'Congélateur',
    'Ce qu’il y a au congélateur',
    'congélateur congelé surgelé stock',
    _zone(Zone.congelateur),
    image: 'assets/images/foods/surgele.jpg',
  ),
  Destination(
    'Recettes',
    'Avec ce que tu as, ou pour varier',
    'recettes cuisiner idée repas manger découvrir',
    _push(DiscoverView.new),
    image: 'assets/images/tomato-pasta-b.jpg',
  ),
  Destination(
    'Cette semaine',
    'Prévoir les repas',
    'planning semaine prévoir menu repas',
    _push(PlanningView.new),
  ),
  Destination(
    'Liste de courses',
    'Ce qu’il faut acheter',
    'liste courses acheter',
    _tab(3),
  ),
  Destination(
    'Budget',
    'Dépenses de la semaine',
    'budget dépenses argent prix coût plafond',
    _push(BudgetView.new),
  ),
  Destination(
    'Mon équilibre',
    'Repas déclarés',
    'équilibre nutrition santé repas déclarés',
    _push(BalanceView.new),
  ),
  Destination(
    'Gestes de cuisine',
    'Techniques pas à pas',
    'techniques gestes apprendre conseils cuisine',
    _push(TechniquesView.new),
  ),
  Destination(
    'Dates et alertes',
    'À utiliser bientôt, dates dépassées',
    'alertes dates périmé dlc ddm bientôt rappels notifications',
    _push(AlertsView.new),
  ),
  Destination(
    'Rappels de produits',
    'Avis officiels RappelConso',
    'rappel rappelconso lot avis officiel',
    _push(RecallsView.new),
  ),
  Destination(
    'Mon foyer',
    'Membres, invitations, allergies',
    'foyer famille membres inviter partager allergies régime',
    _push(HouseholdView.new),
  ),
  Destination(
    'Mon compte',
    'Connexion, export, suppression',
    'compte connexion email données rgpd exporter supprimer',
    _push(AccountView.new),
  ),
  Destination(
    'Demander à Alimo',
    'Une question, une idée',
    'demander question compagnon aide alimo',
    _push(CompanionView.new),
  ),
];

/// Bouton loupe des onglets (en haut à gauche).
class SearchButton extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => RoundIconButton(
    icon: Icons.search,
    label: 'Chercher',
    onTap: () => push<void>(context, const SearchView()),
  );
}

/// Champ « Chercher » d'Aujourd'hui : ouvre la loupe.
class SearchField extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Chercher',
    child: Material(
      color: AlimoColors.segment,
      borderRadius: BorderRadius.circular(AlimoRadius.list),
      child: InkWell(
        borderRadius: BorderRadius.circular(AlimoRadius.list),
        onTap: () => push<void>(context, const SearchView()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.search, size: 19, color: AlimoColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Un aliment, une recette, un écran…',
                  style: AlimoText.small.copyWith(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class SearchView extends StatefulWidget {
  const new({super.key});

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// Tous les mots de la requête apparaissent au début d'un mot du texte.
  static bool _hit(List<String> q, String text) {
    final words = normalize(text).split(' ');
    return q.every((w) => words.any((t) => t.startsWith(w)));
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final s = scope.state;
    final raw = _q.text.trim();
    final q = normalize(raw).split(' ').where((w) => w.isNotEmpty).toList();
    final guide = scope.action.guide;

    final lots = q.isEmpty
        ? <Lot>[]
        : s.lots.where((l) => _hit(q, '${l.name} ${l.spot}')).toList();
    final recipes = q.isEmpty
        ? <Recipe>[]
        : scope.content.recipes
              .where(
                (r) => _hit(
                  q,
                  [r.title, ...r.ingredients.map((i) => i.name)].join(' '),
                ),
              )
              .toList();
    final dests = q.isEmpty
        ? destinations
        : destinations.where((d) => _hit(q, '${d.title} ${d.words}')).toList();
    final tips = q.isEmpty || guide == null
        ? <CareCategory>[]
        : guide.categories
              .where((c) => _hit(q, '${c.label} ${c.words.join(' ')}'))
              .take(3)
              .toList();
    final techniques = q.isEmpty
        ? <Technique>[]
        : scope.content.techniques.where((t) => _hit(q, t.title)).toList();
    final inList = s.shopping.any((i) => normalize(i.name) == normalize(raw));

    return AlimoScreen(
      header: 'Chercher',
      children: [
        TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Un aliment, une recette, un écran…',
            prefixIcon: Icon(Icons.search, size: 19),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (q.isEmpty) ...[
          const GroupTitle('Aller à'),
          _Shortcuts(destinations.where((d) => d.image != null).toList()),
          const SizedBox(height: 8),
          RowList(
            children: [
              for (final d in destinations.where((d) => d.image == null))
                _destRow(context, d),
            ],
          ),
        ] else ...[
          if (lots.isNotEmpty) ...[
            const GroupTitle('Chez toi'),
            RowList(
              children: [
                for (final l in lots.take(6))
                  AlimoRow(
                    leading: FoodThumb.lot(l),
                    title: l.name,
                    subtitle: lotSubtitle(l, scope.now),
                    onTap: () =>
                        push<void>(context, LotDetailView(lotId: l.id)),
                  ),
              ],
            ),
          ],
          if (recipes.isNotEmpty) ...[
            const GroupTitle('Recettes'),
            RowList(
              children: [
                for (final r in recipes.take(5))
                  AlimoRow(
                    leading: PhotoThumb(r.image),
                    title: r.title,
                    subtitle: '${r.minutes} min',
                    onTap: () => push<void>(context, RecipeView(recipe: r)),
                  ),
              ],
            ),
          ],
          if (dests.isNotEmpty) ...[
            const GroupTitle('Aller à'),
            RowList(children: [for (final d in dests) _destRow(context, d)]),
          ],
          if (tips.isNotEmpty || techniques.isNotEmpty) ...[
            const GroupTitle('Conseils'),
            RowList(
              children: [
                for (final c in tips)
                  AlimoRow(
                    leading: FoodThumb(c.label, careId: c.id),
                    title: 'Bien conserver : ${c.label.toLowerCase()}',
                    subtitle: c.tips.where,
                    onTap: () =>
                        push<void>(context, CareCategoryView(category: c)),
                  ),
                for (final t in techniques)
                  AlimoRow(
                    leading: const RowMark(Icons.menu_book_outlined),
                    title: t.title,
                    subtitle: 'Geste pas à pas',
                    onTap: () =>
                        push<void>(context, TechniqueView(technique: t)),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (!inList)
            OutlineAction(
              'Ajouter « $raw » aux courses',
              onPressed: () async {
                await scope.action.saveShoppingItem(
                  ShoppingItem(
                    id: newId(),
                    name: raw,
                    quantity: 1,
                    unit: 'pièce',
                  ),
                );
                if (context.mounted) toast(context, '$raw ajouté aux courses');
              },
            )
          else
            Note('« $raw » est déjà dans ta liste de courses.'),
        ],
      ],
    );
  }

  Widget _destRow(BuildContext context, Destination d) => AlimoRow(
    leading: d.image == null
        ? const RowMark(Icons.arrow_forward)
        : PhotoThumb(d.image),
    title: d.title,
    subtitle: d.subtitle,
    onTap: () => d.open(context),
  );
}

/// Raccourcis en photos, deux par ligne.
class _Shortcuts extends StatelessWidget {
  const new(this.items);
  final List<Destination> items;

  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    childAspectRatio: 1.35,
    children: [
      for (final d in items)
        PhotoTile(d.title, d.image!, () => d.open(context)),
    ],
  );
}

/// Tuile photo avec un libellé en bas.
class PhotoTile extends StatelessWidget {
  const new(this.label, this.image, this.onTap, {this.caption, super.key});
  final String label;
  final String image;
  final String? caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AlimoRadius.card),
        side: const BorderSide(color: AlimoColors.line),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Image.asset(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: AlimoColors.sage),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AlimoText.rowTitle),
                  if (caption != null)
                    Text(
                      caption!,
                      style: AlimoText.rowSub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Conseils de conservation d'une catégorie, sans lot.
class CareCategoryView extends StatelessWidget {
  const new({required this.category, super.key});
  final CareCategory category;

  @override
  Widget build(BuildContext context) => AlimoScreen(
    header: 'Conseils',
    title: category.label,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(AlimoRadius.hero),
        child: Image.asset(
          'assets/images/foods/${category.id}.jpg',
          height: 166,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
      CareTipsSection.forCategory(category),
    ],
  );
}
