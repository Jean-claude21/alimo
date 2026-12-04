import 'dart:convert';

// Fusion à trois de l'état du foyer (décision 0010). Base = dernier état
// synchronisé, local = ce téléphone, distant = le serveur. Par entité (`id`) :
// ce que le téléphone a changé depuis la base l'emporte (ajout, modification,
// suppression), le reste vient du serveur.
const _listKeys = {
  'lots',
  'plan',
  'shopping',
  'purchases',
  'meals',
  'members',
  'recipes',
};
const _setKeys = {'techniquesSeen', 'equipment'};

/// Journaux sans identifiant (spec 019, ce que sont devenus les aliments) :
/// les entrées de chaque côté se cumulent ; une entrée retirée ici (« Annuler »)
/// reste retirée.
const _logKeys = {'outcomes'};

/// Listes internes à une entité qui se cumulent aussi quand deux téléphones
/// modifient la même entité (le journal d'un lot, les lignes d'un achat).
const _nestedLogKeys = {'events'};

Map<String, Object?> mergeHousehold(
  Map<String, Object?> base,
  Map<String, Object?> local,
  Map<String, Object?> remote,
) {
  final out = <String, Object?>{...remote};
  final keys = {...base.keys, ...local.keys, ...remote.keys};
  for (final k in keys) {
    if (_listKeys.contains(k)) {
      out[k] = _mergeList(_list(base[k]), _list(local[k]), _list(remote[k]));
    } else if (_logKeys.contains(k)) {
      out[k] = _mergeLog(_raw(base[k]), _raw(local[k]), _raw(remote[k]));
    } else if (_setKeys.contains(k)) {
      final b = _strings(base[k]);
      final l = _strings(local[k]);
      final r = _strings(remote[k]);
      out[k] = ({
        ...r,
        ...l.difference(b),
      }..removeAll(b.difference(l))).toList();
    } else {
      out[k] = _same(local[k], base[k]) ? remote[k] : local[k];
    }
  }
  return out;
}

List<Map<String, Object?>> _mergeList(
  List<Map<String, Object?>> base,
  List<Map<String, Object?>> local,
  List<Map<String, Object?>> remote,
) {
  final b = {for (final e in base) e['id']: e};
  final l = {for (final e in local) e['id']: e};
  final out = <Map<String, Object?>>[];
  final seen = <Object?>{};
  // Ordre du serveur d'abord, puis les ajouts du téléphone.
  for (final r in remote) {
    final id = r['id'];
    seen.add(id);
    final inBase = b.containsKey(id);
    final inLocal = l.containsKey(id);
    if (inBase && !inLocal) continue; // supprimé sur ce téléphone
    if (inLocal && !_same(l[id], b[id])) {
      // Modifié ici. Si le serveur l'a aussi modifié, on fusionne champ par
      // champ : ce que ce téléphone a changé l'emporte, le reste vient du
      // serveur, et les journaux internes se cumulent.
      out.add(
        inBase && !_same(r, b[id]) ? _mergeEntity(b[id]!, l[id]!, r) : l[id]!,
      );
    } else {
      out.add(r);
    }
  }
  for (final e in local) {
    final id = e['id'];
    if (seen.contains(id)) continue;
    if (b.containsKey(id) && _same(e, b[id])) continue; // supprimé au serveur
    out.add(e);
  }
  return out;
}

Map<String, Object?> _mergeEntity(
  Map<String, Object?> base,
  Map<String, Object?> local,
  Map<String, Object?> remote,
) =>
    {
      ...remote,
      for (final k in {...base.keys, ...local.keys})
        if (_nestedLogKeys.contains(k))
          k: _mergeLog(_raw(base[k]), _raw(local[k]), _raw(remote[k]))
        else if (!_same(local[k], base[k]))
          k: local[k],
    }..removeWhere(
      (k, v) => v == null && !local.containsKey(k) && base.containsKey(k),
    );

List<Object?> _mergeLog(
  List<Object?> base,
  List<Object?> local,
  List<Object?> remote,
) {
  String key(Object? e) => jsonEncode(e);
  final b = {for (final e in base) key(e)};
  final l = {for (final e in local) key(e)};
  final out = <Object?>[];
  final seen = <String>{};
  for (final e in remote) {
    final k = key(e);
    if (b.contains(k) && !l.contains(k)) continue; // retiré sur ce téléphone
    if (seen.add(k)) out.add(e);
  }
  for (final e in local) {
    final k = key(e);
    if (b.contains(k) && !seen.contains(k)) continue; // retiré au serveur
    if (seen.add(k)) out.add(e);
  }
  return out;
}

List<Object?> _raw(Object? v) => [...?(v as List?)];

List<Map<String, Object?>> _list(Object? v) => [
  for (final e in (v as List?) ?? const []) (e as Map).cast<String, Object?>(),
];

Set<String> _strings(Object? v) => {
  for (final e in (v as List?) ?? const []) e as String,
};

bool _same(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k]));
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// Égalité profonde de deux états JSON.
bool sameJson(Object? a, Object? b) => _same(a, b);

// Spec 013 · Profils privés. Un profil marqué privé partage avec le foyer ce
// qui protège les repas (allergies, régimes) ; l'objectif et ce que la
// personne évite restent sur ce téléphone.
const _privateFields = {'goal', 'avoid'};

/// Ce qui part au serveur : l'état sans les champs privés.
Map<String, Object?> shareable(Map<String, Object?> state) {
  final members = state['members'];
  if (members is! List) return state;
  return {
    ...state,
    'members': [
      for (final m in members)
        if (m is Map && (m['profile'] as Map?)?['private'] == true)
          {
            ...m.cast<String, Object?>(),
            'profile': {
              for (final e in (m['profile']! as Map).entries)
                if (!_privateFields.contains(e.key)) e.key: e.value,
            },
          }
        else
          m,
    ],
  };
}

/// Remet dans l'état reçu les champs privés gardés sur ce téléphone.
Map<String, Object?> withPrivate(
  Map<String, Object?> merged,
  Map<String, Object?> local,
) {
  final mine = {
    for (final m in (local['members'] as List?) ?? const [])
      if (m is Map && (m['profile'] as Map?)?['private'] == true)
        m['id']: (m['profile']! as Map).cast<String, Object?>(),
  };
  final members = merged['members'];
  if (mine.isEmpty || members is! List) return merged;
  return {
    ...merged,
    'members': [
      for (final m in members)
        if (m is Map && mine.containsKey(m['id']))
          {
            ...m.cast<String, Object?>(),
            'profile': {
              ...((m['profile'] as Map?)?.cast<String, Object?>() ?? {}),
              for (final k in _privateFields)
                if (mine[m['id']]![k] != null) k: mine[m['id']]![k],
              'private': true,
            },
          }
        else
          m,
    ],
  };
}
