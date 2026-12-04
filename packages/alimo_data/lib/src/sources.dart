import 'dart:convert';

import 'package:http/http.dart' as http;

/// Fiche produit sourcée (décision 0009).
class ProductInfo {
  const new({
    required this.gtin,
    required this.name,
    required this.source,
    this.brand = '',
    this.quantity = '',
    this.ingredients = '',
    this.allergens = const [],
    this.traces = const [],
    this.imageUrl,
    this.per100g = const {},
    this.nutriScore,
    this.nova,
  });

  final String gtin;
  final String name;
  final String brand;
  final String quantity;
  final String ingredients;

  /// Allergènes déclarés, étiquettes Open Food Facts (« en:milk »).
  final List<String> allergens;

  /// « Peut contenir des traces de », étiquettes Open Food Facts.
  final List<String> traces;
  final String? imageUrl;

  /// Clés Open Food Facts : energy-kcal, carbohydrates, sugars, fat,
  /// saturated-fat, proteins, fiber, salt.
  final Map<String, double> per100g;

  /// Nutri-Score (a à e) tel que calculé par la source, si connu.
  final String? nutriScore;

  /// Groupe NOVA (1 à 4) : degré de transformation, si connu.
  final int? nova;
  final String source;
}

/// Open Food Facts. Appel direct en attendant le miroir local de l'API
/// (spec 005) ; attribution ODbL affichée avec la fiche.
class ProductCatalog {
  new({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  final _cache = <String, ProductInfo?>{};

  Future<ProductInfo?> byGtin(String gtin) async {
    final code = gtin.replaceAll(RegExp(r'\D'), '');
    if (code.length < 8) return null;
    if (_cache.containsKey(code)) return _cache[code];
    final uri = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$code.json',
      {
        'fields':
            'product_name_fr,product_name,brands,quantity,ingredients_text_fr,'
            'ingredients_text,allergens_tags,traces_tags,image_front_url,nutriments,'
            'nutriscore_grade,nova_group',
      },
    );
    final res = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return _cache[code] = null;
    final body = (jsonDecode(res.body) as Map).cast<String, Object?>();
    final p = (body['product'] as Map?)?.cast<String, Object?>();
    if (p == null) return _cache[code] = null;
    final n = (p['nutriments'] as Map?)?.cast<String, Object?>() ?? {};
    double? v(String k) => (n['${k}_100g'] as num?)?.toDouble();
    String s(String k) => (p[k] as String?)?.trim() ?? '';
    final name = s('product_name_fr').isNotEmpty
        ? s('product_name_fr')
        : s('product_name');
    return _cache[code] = ProductInfo(
      gtin: code,
      name: name.isEmpty ? 'Produit $code' : name,
      brand: s('brands'),
      quantity: s('quantity'),
      ingredients: s('ingredients_text_fr').isNotEmpty
          ? s('ingredients_text_fr')
          : s('ingredients_text'),
      allergens: [
        for (final a in (p['allergens_tags'] as List<Object?>? ?? const []))
          a! as String,
      ],
      traces: [
        for (final a in (p['traces_tags'] as List<Object?>? ?? const []))
          a! as String,
      ],
      imageUrl: p['image_front_url'] as String?,
      per100g: {
        for (final k in [
          'energy-kcal',
          'carbohydrates',
          'sugars',
          'fat',
          'saturated-fat',
          'proteins',
          'fiber',
          'salt',
        ])
          if (v(k) != null) k: v(k)!,
      },
      nutriScore: switch (s('nutriscore_grade')) {
        final g when 'abcde'.contains(g) && g.length == 1 => g,
        _ => null,
      },
      nova: switch (p['nova_group']) {
        final num n when n >= 1 && n <= 4 => n.toInt(),
        _ => null,
      },
      source: 'Open Food Facts, licence ODbL',
    );
  }
}

/// Avis de rappel RappelConso V2 (DGCCRF, Licence Ouverte 2.0).
class Recall {
  const new({
    required this.id,
    required this.title,
    required this.brand,
    required this.published,
    required this.reason,
    required this.url,
    required this.identification,
    this.gtin,
  });

  factory fromJson(Map<String, Object?> j) => Recall(
    id: j['numero_fiche'] as String? ?? '',
    title: j['libelle'] as String? ?? '',
    brand: j['marque_produit'] as String? ?? '',
    published:
        DateTime.tryParse(j['date_publication'] as String? ?? '') ??
        DateTime(2000),
    reason: j['motif_rappel'] as String? ?? '',
    url: j['lien_vers_la_fiche_rappel'] as String? ?? '',
    identification: j['identification_produits'] as String? ?? '',
    gtin: j['gtin']?.toString(),
  );

  final String id;
  final String title;
  final String brand;
  final DateTime published;
  final String reason;
  final String url;
  final String identification;
  final String? gtin;

  /// Lots concernés, lisibles : « 299 à 331 inclus · DLC 26/10/2026 → 09/12/2026 ».
  List<String> get lots => [
    for (final part in identification.split('|'))
      part.split(r'$').skip(1).where((s) => s.isNotEmpty).join(' · '),
  ];
}

class RecallService {
  new({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _host = 'data.economie.gouv.fr';
  static const _path =
      '/api/explore/v2.1/catalog/datasets/rappelconso-v2-gtin-trie/records';
  static const source = 'RappelConso, DGCCRF · Licence Ouverte 2.0';

  Future<List<Recall>> _query(Map<String, String> params) async {
    final res = await _client
        .get(
          Uri.https(_host, _path, {
            'select':
                'numero_fiche,libelle,date_publication,lien_vers_la_fiche_rappel,'
                'motif_rappel,marque_produit,identification_produits,gtin',
            'order_by': 'date_publication desc',
            ...params,
          }),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw RecallUnavailable(res.statusCode);
    }
    final body = (jsonDecode(res.body) as Map).cast<String, Object?>();
    // Une ligne par GTIN : on regroupe par fiche de rappel.
    final seen = <String>{};
    return [
      for (final r in body['results']! as List<Object?>)
        if (Recall.fromJson((r! as Map).cast<String, Object?>()) case final rc
            when seen.add(rc.id.isEmpty ? rc.url : rc.id))
          rc,
    ];
  }

  Future<List<Recall>> recent({int limit = 20}) => _query({
    'limit': '${limit * 3}',
    'refine': 'categorie_produit:"alimentation"',
  }).catchError((Object _) => _query({'limit': '$limit'}));

  /// Avis qui touchent les produits du foyer (par code-barres), en une
  /// requête. Vide si aucun lot n'a de code-barres.
  Future<List<Recall>> forGtins(Iterable<String> gtins) {
    final codes = {
      for (final g in gtins)
        if (g.replaceAll(RegExp(r'\D'), '') case final c when c.isNotEmpty) c,
    };
    if (codes.isEmpty) return Future.value(const []);
    return _query({
      'limit': '50',
      'where': codes.take(40).map((c) => 'gtin=$c').join(' OR '),
    });
  }

  Future<List<Recall>> byGtin(String gtin) {
    final code = gtin.replaceAll(RegExp(r'\D'), '');
    return _query({'limit': '20', 'where': 'gtin=$code'});
  }
}

class RecallUnavailable implements Exception {
  const new(this.status);
  final int status;
}

/// Un prix relevé par quelqu'un d'autre dans un magasin (spec 018).
class ObservedPrice {
  const new({
    required this.cents,
    required this.date,
    required this.store,
    required this.city,
    required this.discounted,
  });

  factory fromJson(Map<String, Object?> j) => ObservedPrice(
    cents: (j['cents'] as num?)?.round() ?? 0,
    date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime(2000),
    store: j['store'] as String? ?? '',
    city: j['city'] as String? ?? '',
    discounted: j['discounted'] as bool? ?? false,
  );

  final int cents;
  final DateTime date;
  final String store;
  final String city;

  /// Prix en promotion au moment du relevé.
  final bool discounted;
}

/// Prix observés par la communauté Open Prices, relayés par l'API d'Alimo
/// (Open Prices ne répond pas directement aux navigateurs).
class PriceService {
  new _();
  static final PriceService instance = PriceService._();
  static const source = 'Open Prices (Open Food Facts), licence ODbL';

  String _api = 'https://alimo-staging.kete.digital';
  http.Client _client = http.Client();
  final _cache = <String, List<ObservedPrice>>{};

  void init(String apiUrl, {http.Client? client}) {
    _api = apiUrl.replaceAll(RegExp(r'/$'), '');
    if (client != null) _client = client;
  }

  /// Prix relevés en France ces douze derniers mois, les plus récents
  /// d'abord. Lève une exception si la source ne répond pas.
  Future<List<ObservedPrice>> forGtin(String gtin) async {
    final code = gtin.replaceAll(RegExp(r'\D'), '');
    if (code.length < 8) return const [];
    if (_cache[code] case final hit?) return hit;
    final res = await _client
        .get(Uri.parse('$_api/v1/prices/$code'))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw RecallUnavailable(res.statusCode);
    final body = (jsonDecode(res.body) as Map).cast<String, Object?>();
    return _cache[code] = [
      for (final p in body['prices'] as List<Object?>? ?? const [])
        ObservedPrice.fromJson((p! as Map).cast<String, Object?>()),
    ];
  }
}
