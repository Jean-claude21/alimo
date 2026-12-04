import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/account.dart';
import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/balance.dart';
import 'package:alimo/ui/calendar.dart';
import 'package:alimo/ui/capture.dart';
import 'package:alimo/ui/care.dart';
import 'package:alimo/ui/companion.dart';
import 'package:alimo/ui/forms.dart';
import 'package:alimo/ui/household.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/magic_budget.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/my_recipes.dart';
import 'package:alimo/ui/planning.dart';
import 'package:alimo/ui/preparation.dart';
import 'package:alimo/ui/prices.dart';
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
  const new(
    this.title,
    this.subtitle,
    this.words,
    this.open, {
    required this.icon,
    this.shortcut = false,
  });
  final String title;
  final String subtitle;
  final String words;
  final IconData icon;

  /// Affiché en tuile quand la loupe est vide.
  final bool shortcut;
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
    icon: Icons.qr_code_scanner,
    shortcut: true,
  ),
  Destination(
    'J’ai utilisé…',
    'Dire ce que tu as mangé, fini, jeté',
    'utilisé mangé fini jeté donné consommé bu dicter',
    _push(UseView.new),
    icon: Icons.mic_none,
    shortcut: true,
  ),
  Destination(
    'Frigo',
    'Ce qu’il y a au frigo',
    'frigo réfrigérateur cuisine stock',
    _zone(Zone.frigo),
    icon: Icons.kitchen_outlined,
    shortcut: true,
  ),
  Destination(
    'Placard',
    'Ce qu’il y a au placard',
    'placard épicerie stock cuisine',
    _zone(Zone.placard),
    icon: Icons.inventory_2_outlined,
    shortcut: true,
  ),
  Destination(
    'Congélateur',
    'Ce qu’il y a au congélateur',
    'congélateur congelé surgelé stock',
    _zone(Zone.congelateur),
    icon: Icons.ac_unit,
    shortcut: true,
  ),
  Destination(
    'Recettes',
    'Avec ce que tu as, ou pour varier',
    'recettes cuisiner idée repas manger découvrir',
    _push(RecipesView.new),
    icon: Icons.restaurant_menu,
    shortcut: true,
  ),
  Destination(
    'Avec ce que j’ai',
    'Des recettes sans rien acheter',
    'stock frigo restes anti-gaspi sans acheter faisable ce que j ai',
    _push(() => const RecipesView(mode: RecipeMode.have)),
    icon: Icons.kitchen_outlined,
  ),
  Destination(
    'Quelques achats',
    'Un à trois ingrédients à acheter',
    'compléter améliorer acheter manque ingrédient',
    _push(() => const RecipesView(mode: RecipeMode.few)),
    icon: Icons.add_shopping_cart_outlined,
  ),
  Destination(
    'Ma semaine',
    'Midi et soir, et ce qu’il faut acheter',
    'planning semaine prévoir menu repas midi soir besoins courses tard',
    _push(PlanningView.new),
    icon: Icons.calendar_today_outlined,
  ),
  Destination(
    'Liste de courses',
    'Ce qu’il faut acheter',
    'liste courses acheter',
    _tab(3),
    icon: Icons.shopping_basket_outlined,
  ),
  Destination(
    'Budget',
    'Dépenses de la semaine',
    'budget dépenses argent prix coût plafond',
    _push(BudgetView.new),
    icon: Icons.savings_outlined,
  ),
  Destination(
    'Magic Budget',
    'Un budget, une durée : les repas et les achats',
    'magic budget plan repas économiser argent semaine pas cher composer',
    _push(MagicBudgetView.new),
    icon: Icons.auto_awesome_outlined,
  ),
  Destination(
    'Mes prix',
    'Ce que tu as payé, magasin par magasin',
    'prix suivi évolution hausse magasin moins cher comparer open prices promotion',
    _push(PricesView.new),
    icon: Icons.sell_outlined,
  ),
  Destination(
    'Mon équilibre',
    'Ce qui revient dans tes repas',
    'équilibre nutrition santé repas déclarés légumes poisson légumineuses calories kcal protéines ciqual varier',
    _push(BalanceView.new),
    icon: Icons.eco_outlined,
  ),
  Destination(
    'Calendrier',
    'Dates des aliments, repas prévus, courses',
    'calendrier agenda mois date péremption dlc ddm échéance planning repas prévus courses achats rappels',
    _push(CalendarView.new),
    icon: Icons.calendar_month_outlined,
  ),
  Destination(
    'Mes recettes',
    'Les plats du foyer : coller, dicter, écrire',
    'mes recettes recette perso famille maison ajouter écrire dicter coller mamie',
    _push(MyRecipesView.new),
    icon: Icons.menu_book_outlined,
  ),
  Destination(
    'Préparation maison',
    'Une sauce, un bouillon : ce qu’elle contient',
    'préparation maison sauce bouillon compote fait maison préparé restes filiation',
    _push(PreparationView.new),
    icon: Icons.soup_kitchen_outlined,
  ),
  Destination(
    'Conseils et gestes',
    'Conserver, congeler, décongeler, cuisiner',
    'techniques gestes apprendre conseils cuisine congeler décongeler restes hygiène dlc ddm frigo ranger pain viande',
    _push(TechniquesView.new),
    icon: Icons.menu_book_outlined,
  ),
  Destination(
    'Dates et alertes',
    'À utiliser bientôt, dates dépassées',
    'alertes dates périmé dlc ddm bientôt rappels notifications',
    _push(AlertsView.new),
    icon: Icons.schedule,
  ),
  Destination(
    'Rappels de produits',
    'Avis officiels RappelConso',
    'rappel rappelconso lot avis officiel',
    _push(RecallsView.new),
    icon: Icons.report_gmailerrorred_outlined,
  ),
  Destination(
    'Mon foyer',
    'Membres, invitations, allergies',
    'foyer famille membres inviter partager allergies régime',
    _push(HouseholdView.new),
    icon: Icons.group_outlined,
  ),
  Destination(
    'Mon compte',
    'Connexion, export, suppression',
    'compte connexion email données rgpd exporter supprimer',
    _push(AccountView.new),
    icon: Icons.person_outline,
  ),
  Destination(
    'Demander à Alimo',
    'Une question, une idée',
    'demander question compagnon aide alimo',
    _push(CompanionView.new),
    icon: Icons.chat_bubble_outline,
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
    if (_q.text.trim().isNotEmpty) Ops.instance.count('search.used');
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
          _Shortcuts(destinations.where((d) => d.shortcut).toList()),
          const SizedBox(height: 8),
          RowList(
            children: [
              for (final d in destinations.where((d) => !d.shortcut))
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
    leading: RowMark(d.icon),
    title: d.title,
    subtitle: d.subtitle,
    onTap: () => d.open(context),
  );
}

/// Raccourcis, deux par ligne : une icône, jamais une photo de produit.
class _Shortcuts extends StatelessWidget {
  const new(this.items);
  final List<Destination> items;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < items.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 8),
        Row(
          children: [
            for (final d in items.skip(i).take(2)) ...[
              if (d != items[i]) const SizedBox(width: 8),
              Expanded(
                child: ActionTile(
                  icon: d.icon,
                  label: d.title,
                  caption: d.subtitle,
                  peach: d.icon == Icons.qr_code_scanner,
                  onTap: () => d.open(context),
                ),
              ),
            ],
          ],
        ),
      ],
    ],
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
