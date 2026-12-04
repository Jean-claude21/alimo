import 'dart:async';
import 'dart:convert';

import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/src/food_action.dart';
import 'package:alimo_data/src/merge.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Erreur lisible renvoyée par l'API.
class ApiError implements Exception {
  const new(this.code, [this.status = 0]);
  final String code;
  final int status;

  String get message => switch (code) {
    'bad_credentials' => 'E-mail ou mot de passe incorrect.',
    'account_exists' => 'Un compte existe déjà avec cet e-mail.',
    'invalid' => 'Vérifie l’e-mail et un mot de passe d’au moins 8 caractères.',
    'invalid_code' => 'Ce code n’est pas valable (déjà utilisé ou expiré).',
    'organizer_only' => 'Seul un organisateur du foyer peut faire cela.',
    'last_organizer' =>
      'Le foyer doit garder un organisateur : nomme d’abord quelqu’un d’autre.',
    'alone' => 'Tu es seul dans ce foyer : il n’y a rien à quitter.',
    'read_only' =>
      'Tu as un accès en lecture : tes changements restent sur ce téléphone.',
    'deletion_unavailable' => 'La suppression n’a pas pu se faire. Rien n’a été effacé ; réessaie plus tard.',
    'offline' => 'Pas de connexion. Réessaie quand le réseau revient.',
    _ => 'Le service ne répond pas pour l’instant. Réessaie dans un moment.',
  };

  @override
  String toString() => 'ApiError($code, $status)';
}

/// Personne connectée.
class AccountUser {
  const new({required this.id, this.email, this.name});
  factory fromJson(Map<String, Object?> j) => AccountUser(
    id: j['id']! as String,
    email: j['email'] as String?,
    name: j['name'] as String?,
  );
  final String id;
  final String? email;
  final String? name;
  Map<String, Object?> toJson() => {'id': id, 'email': email, 'name': name};
}

enum SyncStatus {
  off,
  syncing,
  synced,
  offline,
  error,

  /// Le serveur refuse l'état : trop lourd (photos de recettes, spec 007).
  tooLarge,
}

/// Un membre du foyer en ligne (spec 013).
class HouseholdMember {
  const new({
    required this.id,
    required this.name,
    required this.role,
    required this.me,
    this.joinedAt,
  });

  factory fromJson(Map<String, Object?> j) => HouseholdMember(
    id: j['id']! as String,
    name: j['name'] as String? ?? '',
    role: j['role'] as String? ?? 'membre',
    me: j['me'] as bool? ?? false,
    joinedAt: DateTime.tryParse(j['joinedAt'] as String? ?? ''),
  );

  final String id;
  final String name;

  /// `organisateur`, `membre` ou `lecture`.
  final String role;
  final bool me;
  final DateTime? joinedAt;

  String get roleLabel => switch (role) {
    'organisateur' => 'Organisateur',
    'lecture' => 'Lecture seule',
    _ => 'Membre',
  };
}

/// Compte Neon Auth (relayé par l'API, décision 0003) et synchronisation du
/// foyer (décision 0010). Food Action reste la seule voie d'écriture : la
/// synchronisation ne fait qu'envoyer et fusionner son état.
/// Département d'un code postal (« 93200 » → « 93 », « 20090 » → « 2A »,
/// « 97411 » → « 974 »). Null si le code n'est pas français.
String? departementOf(String postalCode) {
  final c = postalCode.replaceAll(RegExp(r'\s'), '');
  if (!RegExp(r'^\d{5}$').hasMatch(c)) return null;
  if (c.startsWith('97')) {
    final d = c.substring(0, 3);
    return RegExp(r'^97[1-6]$').hasMatch(d) ? d : null;
  }
  if (c.startsWith('20')) {
    return int.parse(c.substring(0, 3)) < 202 ? '2A' : '2B';
  }
  final d = c.substring(0, 2);
  return d == '00' || int.parse(d) > 95 ? null : d;
}

/// Prix d'un produit dans la zone : médiane et fourchette des tickets
/// partagés par au moins 3 foyers (spec 018).
class ZonePrice {
  const new({
    required this.per,
    required this.medianCents,
    required this.lowCents,
    required this.highCents,
    required this.contributors,
    required this.stores,
  });

  factory fromJson(Map<String, Object?> j) => ZonePrice(
    per: j['per']! as String,
    medianCents: (j['medianCents']! as num).toInt(),
    lowCents: (j['lowCents']! as num).toInt(),
    highCents: (j['highCents']! as num).toInt(),
    contributors: (j['contributors']! as num).toInt(),
    stores: (j['stores'] as num?)?.toInt() ?? 0,
  );

  final String per;
  final int medianCents;
  final int lowCents;
  final int highCents;
  final int contributors;
  final int stores;
}

/// Un jeton personnel qui connecte une IA au foyer par MCP (spec 025).
class AiToken {
  const new({
    required this.id,
    required this.name,
    required this.prefix,
    required this.write,
    required this.createdAt,
    this.lastUsedAt,
    this.token,
  });

  factory fromJson(Map<String, Object?> j) => AiToken(
    id: j['id']! as String,
    name: j['name'] as String? ?? '',
    prefix: j['prefix'] as String? ?? '',
    write: j['write'] as bool? ?? false,
    createdAt:
        DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
    lastUsedAt: DateTime.tryParse(j['lastUsedAt'] as String? ?? ''),
    token: j['token'] as String?,
  );

  final String id;
  final String name;
  final String prefix;

  /// Lecture et écriture (sinon lecture seule).
  final bool write;
  final DateTime createdAt;
  final DateTime? lastUsedAt;

  /// Le jeton en clair : seulement à la création, jamais ensuite.
  final String? token;
}

class AccountService extends ChangeNotifier {
  new(this.action, {required this.apiUrl, http.Client? client})
    : _client = client ?? http.Client();

  final FoodAction action;
  final String apiUrl;
  final http.Client _client;

  static const _kSession = 'alimo.account.session';
  static const _kUser = 'alimo.account.user';
  static const _kHousehold = 'alimo.sync.household';
  static const _kVersion = 'alimo.sync.version';
  static const _kBase = 'alimo.sync.base';
  static const _kMembers = 'alimo.sync.members';
  static const _kRole = 'alimo.sync.role';
  static const _kAiConsent = 'alimo.consent.ai';
  static const _kPriceConsent = 'alimo.consent.prices';
  static const _kPriceZone = 'alimo.prices.zone';

  String? _session;
  String? _token;
  DateTime _tokenExp = DateTime(0);
  AccountUser? user;
  String? householdId;
  int version = 0;
  int members = 1;

  /// Rôle de la personne dans le foyer en ligne (spec 013).
  String role = 'organisateur';
  bool get readOnly => role == 'lecture';

  /// Consentement à la lecture par IA (spec 023) : null tant que la
  /// personne n'a pas répondu ; sa date quand elle a accepté.
  bool? aiConsent;
  DateTime? aiConsentAt;
  bool get organizer => role == 'organisateur';

  /// Partage des prix des tickets pour la zone (spec 018) : le département
  /// et la date de l'accord ; rien n'est envoyé sans les deux.
  String? priceZone;
  DateTime? priceSharingAt;
  bool get priceSharing =>
      signedIn && priceZone != null && priceSharingAt != null;
  Map<String, Object?> _base = const {};
  SyncStatus status = SyncStatus.off;
  DateTime? lastSync;
  Timer? _debounce;
  Timer? _poll;
  bool _pushing = false;
  bool _again = false;

  bool get signedIn => _session != null && user != null;

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    _session = p.getString(_kSession);
    final u = p.getString(_kUser);
    user = u == null
        ? null
        : AccountUser.fromJson((jsonDecode(u) as Map).cast<String, Object?>());
    householdId = p.getString(_kHousehold);
    version = p.getInt(_kVersion) ?? 0;
    members = p.getInt(_kMembers) ?? 1;
    role = p.getString(_kRole) ?? 'organisateur';
    final consent = p.getString(_kAiConsent);
    aiConsent = consent == null ? null : consent != 'non';
    aiConsentAt = consent == null ? null : DateTime.tryParse(consent);
    priceZone = p.getString(_kPriceZone);
    priceSharingAt = DateTime.tryParse(p.getString(_kPriceConsent) ?? '');
    final b = p.getString(_kBase);
    _base = b == null
        ? const {}
        : (jsonDecode(b) as Map).cast<String, Object?>();
    action.addListener(_onLocalChange);
    if (signedIn) unawaited(attach());
  }

  // --- Comptes -------------------------------------------------------------

  Future<void> signUp(String email, String password, {String? name}) =>
      _enter('/v1/auth/sign-up', {
        'email': email.trim(),
        'password': password,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      });

  Future<void> signIn(String email, String password) =>
      _enter('/v1/auth/sign-in', {'email': email.trim(), 'password': password});

  Future<void> _enter(String path, Map<String, Object?> body) async {
    final j = await _send('POST', path, body: body, auth: false);
    _session = j['session']! as String;
    _setToken(j['token']! as String);
    user = AccountUser.fromJson((j['user']! as Map).cast<String, Object?>());
    final p = await SharedPreferences.getInstance();
    await p.setString(_kSession, _session!);
    await p.setString(_kUser, jsonEncode(user!.toJson()));
    notifyListeners();
    await attach(firstTime: true);
  }

  Future<void> signOut() async {
    final s = _session;
    _session = null;
    _token = null;
    user = null;
    householdId = null;
    version = 0;
    _base = const {};
    status = SyncStatus.off;
    _poll?.cancel();
    final p = await SharedPreferences.getInstance();
    for (final k in [_kSession, _kUser, _kHousehold, _kVersion, _kBase]) {
      await p.remove(k);
    }
    notifyListeners();
    if (s != null) {
      unawaited(
        _client
            .post(_uri('/v1/auth/sign-out'), headers: {'x-alimo-session': s})
            .catchError((_) => http.Response('', 0)),
      );
    }
  }

  // --- Foyer -----------------------------------------------------------------

  /// Rattache ce téléphone au foyer du compte et réconcilie les deux mémoires.
  Future<void> attach({bool firstTime = false}) async {
    if (!signedIn) return;
    _set(SyncStatus.syncing);
    try {
      final j = await _send('GET', '/v1/households/me');
      final id = j['householdId']! as String;
      final remote = (j['state']! as Map).cast<String, Object?>();
      final remoteVersion = j['version']! as int;
      members = j['members'] as int? ?? 1;
      role = j['role'] as String? ?? 'membre';
      if (householdId != id) {
        // Nouveau foyer pour ce téléphone : on part d'une base vide, donc
        // tout ce qui est ici s'ajoute à ce qui est au serveur.
        householdId = id;
        _base = const {};
      }
      await _adopt(remote, remoteVersion);
      await _saveSync();
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 60), (_) => pull());
      await push();
    } on ApiError catch (e) {
      _set(e.code == 'offline' ? SyncStatus.offline : SyncStatus.error);
    }
  }

  /// Fusionne l'état du serveur dans celui du téléphone.
  Future<void> _adopt(Map<String, Object?> remote, int remoteVersion) async {
    final full = action.state.toJson();
    final local = shareable(full);
    // En lecture seule, l'état du foyer fait foi.
    final merged = remote.isEmpty
        ? local
        : readOnly
        ? remote
        : mergeHousehold(_base, local, remote);
    _base = remote;
    version = remoteVersion;
    final restored = withPrivate(merged, full);
    if (!sameJson(restored, full)) {
      await action.applySynced(Household.fromJson(restored));
    }
  }

  /// Récupère les changements des autres membres.
  Future<void> pull() async {
    if (!signedIn || householdId == null || _pushing) return;
    try {
      final j = await _send('GET', '/v1/households/$householdId/state');
      final v = j['version']! as int;
      if (v != version) {
        await _adopt((j['state']! as Map).cast<String, Object?>(), v);
        await _saveSync();
      }
      // Envoie aussi ce qui a été fait hors ligne : rien ne reste en attente
      // sans le dire (push ne fait rien si tout est déjà au serveur).
      await push();
    } on ApiError catch (e) {
      _set(e.code == 'offline' ? SyncStatus.offline : SyncStatus.error);
    }
  }

  void _onLocalChange() {
    if (!signedIn || householdId == null) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), push);
  }

  /// Envoie l'état local si il diffère du dernier état synchronisé.
  Future<void> push() async {
    if (!signedIn || householdId == null) return;
    if (readOnly) {
      _set(SyncStatus.synced);
      return;
    }
    if (_pushing) {
      _again = true;
      return;
    }
    _pushing = true;
    try {
      for (var attempt = 0; attempt < 4; attempt++) {
        final local = shareable(action.state.toJson());
        if (sameJson(local, _base)) {
          _set(SyncStatus.synced);
          return;
        }
        _set(SyncStatus.syncing);
        try {
          final j = await _send(
            'PUT',
            '/v1/households/$householdId/state',
            body: {'baseVersion': version, 'state': local},
          );
          version = j['version']! as int;
          _base = local;
          await _saveSync();
          _set(SyncStatus.synced);
        } on ApiError catch (e) {
          if (e.status != 409) rethrow;
          await _adopt(
            (e.body['state']! as Map).cast<String, Object?>(),
            e.body['version']! as int,
          );
        }
      }
      // Quatre conflits de suite : on le dit, la prochaine relève réessaie.
      _set(SyncStatus.error);
    } on ApiError catch (e) {
      _set(switch (e) {
        ApiError(code: 'offline') => SyncStatus.offline,
        ApiError(status: 413) => SyncStatus.tooLarge,
        _ => SyncStatus.error,
      });
    } finally {
      _pushing = false;
      if (_again) {
        _again = false;
        unawaited(push());
      }
    }
  }

  /// Crée un code d'invitation (8 caractères, 7 jours, usage unique).
  Future<String> invite({bool readOnly = false}) async {
    final j = await _send(
      'POST',
      '/v1/households/$householdId/invitations',
      body: {'role': readOnly ? 'lecture' : 'membre'},
    );
    return j['code']! as String;
  }

  /// Les membres du foyer en ligne.
  Future<List<HouseholdMember>> roster() async {
    final j = await _send('GET', '/v1/households/$householdId/members');
    final list = [
      for (final m in j['members']! as List<Object?>)
        HouseholdMember.fromJson((m! as Map).cast<String, Object?>()),
    ];
    members = list.length;
    final me = list.where((m) => m.me).firstOrNull;
    if (me != null && me.role != role) {
      role = me.role;
      await _saveSync();
    }
    notifyListeners();
    return list;
  }

  /// Le nom que les autres membres voient.
  Future<void> setMyName(String name) => _send(
    'PATCH',
    '/v1/households/$householdId/members/me',
    body: {'name': name.trim()},
  );

  /// Organisateur : changer le rôle d'un membre.
  Future<void> setRole(String userId, String newRole) => _send(
    'PATCH',
    '/v1/households/$householdId/members/$userId',
    body: {'role': newRole},
  );

  /// Organisateur : retirer un membre.
  Future<void> removeMember(String userId) =>
      _send('DELETE', '/v1/households/$householdId/members/$userId');

  /// Quitter le foyer : ce téléphone garde ses données et repart dans un
  /// foyer à soi.
  Future<void> leave() async {
    await _send('DELETE', '/v1/households/$householdId/members/me');
    householdId = null;
    _base = const {};
    version = 0;
    await attach();
  }

  /// Rejoint le foyer d'un autre membre avec son code.
  Future<void> join(String code) async {
    await _send('POST', '/v1/invitations/${code.trim().toUpperCase()}/accept');
    await attach();
  }

  // --- RGPD (spec 023) -------------------------------------------------------

  /// Tout ce qu'Alimo garde sur la personne, en JSON lisible.
  Future<String> exportData() async {
    final j = await _send('GET', '/v1/me/export');
    return const JsonEncoder.withIndent('  ').convert(j);
  }

  /// Supprime définitivement le compte (Neon Auth compris) et ses données en
  /// ligne, puis efface ce téléphone. Tout ou rien : en cas d'erreur, rien
  /// n'est supprimé.
  Future<void> deleteAccount() async {
    await _send('DELETE', '/v1/me', body: {'confirm': 'SUPPRIMER'});
    await signOut();
    await action.eraseAll();
    final p = await SharedPreferences.getInstance();
    for (final k in [_kMembers, _kPriceConsent, _kPriceZone]) {
      await p.remove(k);
    }
    priceZone = null;
    priceSharingAt = null;
  }

  // --- IA ---------------------------------------------------------------------

  /// Lignes d'achats proposées par l'IA de l'API pour un texte libre (dictée,
  /// ticket). Null si l'IA n'est pas disponible : l'app garde alors ses
  /// règles locales. Rien n'est écrit : les lignes sont à relire.
  Future<List<LotDraft>?> aiShoppingLines(String text) async {
    if (!signedIn || aiConsent != true) return null;
    try {
      final j = await _send(
        'POST',
        '/v1/ai/shopping-lines',
        body: {'text': text},
      );
      return [
        for (final l in (j['lines'] as List? ?? const []))
          if (l case {
            'name': final String name,
            'quantity': final num q,
            'unit': final String unit,
            'zone': final String zone,
          })
            LotDraft(
              name: name,
              quantity: q.toDouble(),
              unit: unit,
              zone: Zone.parse(zone),
            ),
      ];
    } on ApiError {
      return null;
    }
  }

  /// Recette du foyer rangée par l'IA de l'API à partir d'un texte libre
  /// (spec 007). Null si indisponible : l'app garde ses règles locales. Rien
  /// n'est enregistré : la recette est à relire.
  Future<Recipe?> aiRecipe(String text, {required String id}) async {
    if (!signedIn || aiConsent != true) return null;
    try {
      final j = await _send('POST', '/v1/ai/recipe', body: {'text': text});
      final r = (j['recipe'] as Map?)?.cast<String, Object?>();
      if (r == null) return null;
      return Recipe.fromJson({
        ...r,
        'id': id,
        'kcal': 0,
        'personal': true,
        'ingredients': [
          for (final i in (r['ingredients'] as List? ?? const []))
            {...(i as Map).cast<String, Object?>()},
        ],
      });
    } on ApiError {
      return null;
    } on Object {
      // Réponse inattendue : les règles locales prennent le relais.
      return null;
    }
  }

  /// Texte d'une photo d'étiquette, lu par l'IA de l'API (web, ou quand le
  /// téléphone ne lit pas). Null si indisponible. Les règles DLC / DDM /
  /// fabrication s'appliquent ensuite dans l'app.
  Future<String?> aiLabelText(String dataUrl) async {
    if (!signedIn || aiConsent != true) return null;
    try {
      final j = await _send(
        'POST',
        '/v1/ai/label-text',
        body: {'image': dataUrl},
      );
      return j['text'] as String?;
    } on ApiError {
      return null;
    }
  }

  /// Enregistre la réponse sur la lecture par IA ; elle se change dans
  /// Profil › Confidentialité.
  Future<void> setAiConsent({required bool on}) async {
    final p = await SharedPreferences.getInstance();
    aiConsent = on;
    aiConsentAt = on ? DateTime.now() : null;
    await p.setString(_kAiConsent, on ? aiConsentAt!.toIso8601String() : 'non');
    notifyListeners();
  }

  // --- Prix par zone (spec 018) ----------------------------------------------

  /// Accepte ou arrête le partage des prix pour un département. Arrêter
  /// n'efface pas ce qui a été partagé : c'est [withdrawPrices].
  Future<void> setPriceSharing({required bool on, String? zone}) async {
    final p = await SharedPreferences.getInstance();
    if (zone != null) {
      priceZone = zone;
      await p.setString(_kPriceZone, zone);
    }
    priceSharingAt = on ? DateTime.now() : null;
    if (on) {
      await p.setString(_kPriceConsent, priceSharingAt!.toIso8601String());
    } else {
      await p.remove(_kPriceConsent);
    }
    notifyListeners();
  }

  /// Envoie les prix d'un achat pour la zone, si la personne l'a accepté.
  /// Renvoie le nombre de prix gardés (0 sans accord ou hors ligne).
  Future<int> contributePurchase(Purchase purchase) async {
    if (!priceSharing) return 0;
    final lines = [
      for (final l in purchase.lines)
        if ((l.priceCents ?? 0) > 0 && l.quantity > 0)
          {
            'name': l.name,
            'quantity': l.quantity,
            'unit': l.unit,
            'priceCents': l.priceCents,
          },
    ];
    if (lines.isEmpty) return 0;
    final d = purchase.date;
    try {
      final j = await _send(
        'POST',
        '/v1/zone-prices/contributions',
        body: {
          'zone': priceZone,
          'date':
              '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
          'store': purchase.store.length > 60
              ? purchase.store.substring(0, 60)
              : purchase.store,
          'lines': lines.take(60).toList(),
        },
      );
      return (j['stored'] as num?)?.toInt() ?? 0;
    } on ApiError {
      return 0;
    }
  }

  /// Prix d'un produit dans la zone de la personne. Null si indisponible ;
  /// vide si moins de 3 foyers l'ont partagé.
  Future<List<ZonePrice>?> zonePrices(String name) async {
    final zone = priceZone;
    if (!signedIn || zone == null) return null;
    try {
      final j = await _send(
        'GET',
        '/v1/zone-prices?zone=$zone&name=${Uri.encodeQueryComponent(name)}',
      );
      return [
        for (final p in (j['prices'] as List? ?? const []))
          ZonePrice.fromJson((p! as Map).cast<String, Object?>()),
      ];
    } on ApiError {
      return null;
    }
  }

  /// Efface tout ce que la personne a partagé ; renvoie le nombre de prix.
  Future<int> withdrawPrices() async {
    final j = await _send('DELETE', '/v1/zone-prices/contributions');
    return (j['deleted'] as num?)?.toInt() ?? 0;
  }

  // --- Connecter son IA (spec 025) ----------------------------------------------

  /// Adresse du serveur MCP d'Alimo.
  String get mcpUrl => '${apiUrl.replaceAll(RegExp(r'/$'), '')}/mcp';

  Future<List<AiToken>> aiTokens() async {
    final j = await _send('GET', '/v1/me/tokens');
    return [
      for (final t in (j['tokens'] as List? ?? const []))
        AiToken.fromJson((t! as Map).cast<String, Object?>()),
    ];
  }

  /// Crée un jeton ; le jeton en clair n'est rendu qu'ici.
  Future<AiToken> createAiToken(String name, {required bool write}) async {
    final j = await _send(
      'POST',
      '/v1/me/tokens',
      body: {'name': name.trim(), 'write': write},
    );
    return AiToken.fromJson({
      ...j,
      'name': name.trim(),
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> revokeAiToken(String id) => _send('DELETE', '/v1/me/tokens/$id');

  // --- Transport -------------------------------------------------------------

  Uri _uri(String path) =>
      Uri.parse('${apiUrl.replaceAll(RegExp(r'/$'), '')}$path');

  void _setToken(String token) {
    _token = token;
    _tokenExp = DateTime.now().add(const Duration(minutes: 5));
    try {
      final part = token.split('.')[1];
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(part))),
      ) as Map;
      final exp = payload['exp'];
      if (exp is int) {
        _tokenExp = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
      }
    } on Object {
      // Jeton illisible : on garde l'expiration prudente.
    }
  }

  Future<String> _bearer() async {
    if (_token != null &&
        DateTime.now().isBefore(
          _tokenExp.subtract(const Duration(seconds: 60)),
        )) {
      return _token!;
    }
    final j = await _send('POST', '/v1/auth/token', auth: false, session: true);
    _setToken(j['token']! as String);
    return _token!;
  }

  Future<Map<String, Object?>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    bool auth = true,
    bool session = false,
    bool retried = false,
  }) async {
    final headers = <String, String>{
      'content-type': 'application/json',
      if (auth) 'authorization': 'Bearer ${await _bearer()}',
      if (session && _session != null) 'x-alimo-session': _session!,
    };
    final req = http.Request(method, _uri(path))..headers.addAll(headers);
    if (body != null) req.body = jsonEncode(body);
    http.Response res;
    try {
      res = await http.Response.fromStream(
        await _client.send(req).timeout(const Duration(seconds: 20)),
      );
    } on Object {
      throw const _HttpError('offline', 0, {});
    }
    final j = res.body.isEmpty
        ? <String, Object?>{}
        : (jsonDecode(res.body) as Map).cast<String, Object?>();
    if (res.statusCode == 401 && auth && !retried && _session != null) {
      // Jeton refusé : un seul renouvellement puis une seule nouvelle tentative.
      _token = null;
      return await _send(method, path, body: body, retried: true);
    }
    if (res.statusCode >= 400) {
      if (res.statusCode == 401 && session) await signOut();
      throw _HttpError(j['error'] as String? ?? 'error', res.statusCode, j);
    }
    return j;
  }

  Future<void> _saveSync() async {
    final p = await SharedPreferences.getInstance();
    if (householdId != null) await p.setString(_kHousehold, householdId!);
    await p.setInt(_kVersion, version);
    await p.setInt(_kMembers, members);
    await p.setString(_kRole, role);
    await p.setString(_kBase, jsonEncode(_base));
  }

  void _set(SyncStatus s) {
    if (s == SyncStatus.synced) lastSync = DateTime.now();
    status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    action.removeListener(_onLocalChange);
    _debounce?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}

class _HttpError extends ApiError {
  const new(super.code, super.status, this.body);
  final Map<String, Object?> body;
}

extension on ApiError {
  Map<String, Object?> get body =>
      this is _HttpError ? (this as _HttpError).body : const {};
}
