import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/visuals.dart';
import 'package:alimo/ui/zone_prices.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';

// Spec 018 · Mes prix : ce que le foyer a payé, dans le temps et selon le
// magasin, puis les prix de la zone (tickets partagés par les foyers du
// département) et ceux relevés par d'autres (Open Prices).

String _per(({int cents, String per}) u) => '${fmtEuro(u.cents)} / ${u.per}';

String _change(double c) {
  final pct = (c * 100).round();
  if (pct == 0) return 'stable';
  return pct > 0 ? '+$pct %' : '−${-pct} %';
}

/// Les prix suivis par le foyer.
class PricesView extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final tracks = priceTracks(scope.state.purchases, lots: scope.state.lots);
    final moved = [
      for (final t in tracks)
        if (t.change case final c? when c.abs() >= 0.05) t,
    ]..sort((a, b) => b.change!.abs().compareTo(a.change!.abs()));
    final elsewhere = [
      for (final t in tracks)
        if (t.cheaperElsewhere != null) t,
    ];
    return AlimoScreen(
      header: 'Courses',
      title: 'Mes prix',
      subtitle: 'Ce que tu as payé, achat après achat.',
      children: [
        if (tracks.isEmpty)
          const Note(
            'Aucun prix pour l’instant. Indique le prix des articles en validant tes courses : ils apparaîtront ici.',
          )
        else ...[
          if (moved.isNotEmpty) ...[
            const GroupTitle('Ce qui a bougé'),
            RowList(
              children: [
                for (final t in moved.take(5))
                  _TrackRow(t, tone: t.change! > 0 ? RowTone.alert : null),
              ],
            ),
          ],
          if (elsewhere.isNotEmpty) ...[
            const GroupTitle('Moins cher ailleurs'),
            RowList(
              children: [
                for (final t in elsewhere.take(5))
                  AlimoRow(
                    leading: FoodThumb(t.name),
                    title: t.name,
                    subtitle:
                        '${fmtEuro(t.cheaperElsewhere!.cents)} / ${t.cheaperElsewhere!.per} chez ${t.cheaperElsewhere!.store} · ${t.last.store.isEmpty ? 'dernier achat' : t.last.store} : ${t.last.perUnit == null ? '' : _per(t.last.perUnit!)}',
                    onTap: () =>
                        push<void>(context, PriceDetailView(name: t.name)),
                  ),
              ],
            ),
          ],
          GroupTitle('Tous les prix suivis · ${tracks.length}'),
          RowList(children: [for (final t in tracks) _TrackRow(t)]),
          const Note(
            'Prix au kilo, au litre ou à la pièce, calculés à partir de ce que tu as payé et de la quantité achetée.',
          ),
          const GroupTitle('Dans ma zone'),
          RowList(
            children: [
              AlimoRow(
                leading: const RowMark(Icons.place_outlined),
                title: 'Prix de ma zone',
                subtitle: scope.account.priceSharing
                    ? 'Partagés pour le ${scope.account.priceZone}'
                    : 'Compare avec les foyers de ton département',
                onTap: () => push<void>(context, const ZonePricesView()),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TrackRow extends StatelessWidget {
  const new(this.track, {this.tone});
  final PriceTrack track;
  final RowTone? tone;

  @override
  Widget build(BuildContext context) {
    final t = track;
    final u = t.last.perUnit;
    return AlimoRow(
      tone: tone ?? RowTone.plain,
      leading: FoodThumb(t.name),
      title: t.name,
      subtitle: [
        if (u != null) _per(u) else fmtEuro(t.last.cents),
        if (t.change case final c?)
          '${_change(c)} depuis ${fmtShort(t.comparable.first.date)}',
        if (t.points.length == 1) 'payé le ${fmtShort(t.last.date)}',
      ].join(' · '),
      onTap: () => push<void>(context, PriceDetailView(name: t.name)),
    );
  }
}

/// Le prix d'un aliment : historique, magasins, prix relevés ailleurs.
class PriceDetailView extends StatelessWidget {
  const new({required this.name, super.key});
  final String name;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final track = trackFor(
      name,
      priceTracks(scope.state.purchases, lots: scope.state.lots),
    );
    // Un code-barres connu pour cet aliment ouvre les prix d'Open Prices.
    final gtin = scope.state.lots
        .where((l) => l.gtin.isNotEmpty && sameFood(l.name, name))
        .map((l) => l.gtin)
        .firstOrNull;
    final u = track?.last.perUnit;
    return AlimoScreen(
      header: 'Mes prix',
      title: track?.name ?? name,
      subtitle: track == null
          ? 'Pas encore de prix payé'
          : '${track.points.length} achat${track.points.length > 1 ? 's' : ''} chiffré${track.points.length > 1 ? 's' : ''}',
      children: [
        if (track != null) ...[
          MeasureCard(
            label: 'Dernier prix payé',
            value: u == null ? fmtEuro(track.last.cents) : _per(u),
            caption: [
              '${fmtEuro(track.last.cents)} pour ${fmtQty(track.last.quantity, track.last.unit)}',
              fmtDate(track.last.date),
              if (track.last.store.isNotEmpty) track.last.store,
            ].join(' · '),
          ),
          if (track.change case final c?)
            Note(
              c.abs() < 0.01
                  ? 'Prix stable depuis ${fmtShort(track.comparable.first.date)}.'
                  : '${_change(c)} depuis ${fmtShort(track.comparable.first.date)} (${fmtEuro(track.comparable.first.cents)} / ${u!.per}).',
              warm: c >= 0.05,
            ),
          if (track.stores.length > 1) ...[
            const GroupTitle('Selon le magasin'),
            RowList(
              children: [
                for (final (i, s) in track.stores.indexed)
                  AlimoRow(
                    leading: RowMark(
                      i == 0
                          ? Icons.savings_outlined
                          : Icons.storefront_outlined,
                    ),
                    title: s.store,
                    subtitle: 'Dernier achat le ${fmtShort(s.date)}',
                    trailing: Text(
                      '${fmtEuro(s.cents)} / ${s.per}',
                      style: AlimoText.rowTitle,
                    ),
                    chevron: false,
                  ),
              ],
            ),
          ],
          const GroupTitle('Historique'),
          RowList(
            children: [
              for (final p in track.points.reversed.take(12))
                AlimoRow(
                  leading: const RowMark(Icons.receipt_long_outlined),
                  title: fmtEuro(p.cents),
                  subtitle: [
                    fmtDate(p.date),
                    fmtQty(p.quantity, p.unit),
                    if (p.perUnit case final pu?) _per(pu),
                    if (p.store.isNotEmpty) p.store,
                  ].join(' · '),
                  chevron: false,
                ),
            ],
          ),
        ],
        const GroupTitle('Dans ma zone'),
        ZonePriceSection(name: track?.name ?? name),
        const GroupTitle('Relevés par d’autres'),
        if (gtin == null)
          const Note(
            'Scanne le code-barres de ce produit pour voir les prix relevés en magasin par la communauté Open Prices.',
          )
        else
          _Observed(gtin: gtin),
      ],
    );
  }
}

class _Observed extends StatefulWidget {
  const new({required this.gtin});
  final String gtin;

  @override
  State<_Observed> createState() => _ObservedState();
}

class _ObservedState extends State<_Observed> {
  late final Future<List<ObservedPrice>> _prices = PriceService.instance
      .forGtin(widget.gtin);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _prices,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Note('Recherche des prix relevés…');
      }
      if (snap.hasError) {
        return const Note(
          'Open Prices ne répond pas pour l’instant. Réessaie plus tard.',
        );
      }
      final prices = snap.data ?? const [];
      if (prices.isEmpty) {
        return const Note(
          'Personne n’a encore relevé le prix de ce produit en France cette année.',
        );
      }
      final sorted = [...prices]..sort((a, b) => a.cents.compareTo(b.cents));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Note(
            '${prices.length} relevé${prices.length > 1 ? 's' : ''} sur un an · de ${fmtEuro(sorted.first.cents)} à ${fmtEuro(sorted.last.cents)}',
          ),
          const SizedBox(height: 8),
          RowList(
            children: [
              for (final p in prices.take(8))
                AlimoRow(
                  leading: RowMark(
                    p.discounted
                        ? Icons.local_offer_outlined
                        : Icons.storefront_outlined,
                  ),
                  title: [
                    if (p.store.isNotEmpty) p.store else 'Magasin',
                    if (p.city.isNotEmpty) p.city,
                  ].join(' · '),
                  subtitle: [
                    fmtDate(p.date),
                    if (p.discounted) 'en promotion',
                  ].join(' · '),
                  trailing: Text(fmtEuro(p.cents), style: AlimoText.rowTitle),
                  chevron: false,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Source : ${PriceService.source}', style: AlimoText.small),
        ],
      );
    },
  );
}
