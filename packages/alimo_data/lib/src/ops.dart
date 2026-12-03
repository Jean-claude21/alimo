import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// Spec 027 · Exploitation côté app : compteurs anonymes par jour (« lot.added »,
// « gesture.undone »…), erreurs sans donnée personnelle, interrupteurs par
// fonctionnalité. Désactivable dans Mon compte. Rien ne bloque l'app.

class Ops {
  new _();
  static final Ops instance = Ops._();

  static const _kCounts = 'alimo.ops.counts';
  static const _kOff = 'alimo.ops.off';
  static const version = '0.1.0';

  String _api = '';
  http.Client _client = http.Client();
  final Map<String, int> _counts = {};
  final List<Map<String, String>> _errors = [];
  Map<String, bool> _flags = const {};
  bool _off = false;
  Timer? _timer;

  bool get sharing => !_off;

  /// Une fonctionnalité est-elle allumée ? (absente = oui)
  bool on(String flag) => _flags[flag] ?? true;

  Future<void> init(String apiUrl, {http.Client? client}) async {
    _api = apiUrl.replaceAll(RegExp(r'/$'), '');
    if (client != null) _client = client;
    final p = await SharedPreferences.getInstance();
    _off = p.getBool(_kOff) ?? false;
    final saved = p.getString(_kCounts);
    if (saved != null) {
      (jsonDecode(saved) as Map).forEach(
        (k, v) => _counts[k as String] = (_counts[k] ?? 0) + (v as int),
      );
    }
    try {
      final r = await _client
          .get(Uri.parse('$_api/v1/config'))
          .timeout(const Duration(seconds: 5));
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map;
        _flags = (j['flags'] as Map? ?? const {}).cast<String, bool>();
      }
    } on Object {
      // Hors ligne : tout reste allumé.
    }
    unawaited(flush());
  }

  Future<void> setSharing({required bool on}) async {
    _off = !on;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kOff, _off);
    if (_off) {
      _counts.clear();
      _errors.clear();
      await p.remove(_kCounts);
    }
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Compte un événement (anonyme, regroupé par jour).
  void count(String name, [int n = 1]) {
    if (_off || n <= 0) return;
    final key = '${_day(DateTime.now())}|$name';
    _counts[key] = (_counts[key] ?? 0) + n;
    _schedule();
  }

  /// Remonte une erreur (message nettoyé côté serveur, tronqué ici).
  void error(String kind, Object e, [StackTrace? s]) {
    if (_off || _errors.length >= 10) return;
    final place = s?.toString().split('\n').take(3).join(' | ') ?? '';
    _errors.add({
      'kind': kind.length > 60 ? kind.substring(0, 60) : kind,
      'message': '$e'.length > 500 ? '$e'.substring(0, 500) : '$e',
      'place': place.length > 200 ? place.substring(0, 200) : place,
      'version': version,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    });
    _schedule();
  }

  void _schedule() {
    // Pas d'envoi avant init (tests, démarrage) : les compteurs attendent.
    if (_api.isEmpty) return;
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 20), () => unawaited(flush()));
  }

  Future<void> flush() async {
    if (_off || _api.isEmpty || (_counts.isEmpty && _errors.isEmpty)) {
      return;
    }
    final events = [
      for (final MapEntry(:key, :value) in _counts.entries)
        {
          'day': key.split('|').first,
          'name': key.split('|').last,
          'count': value.clamp(1, 1000),
        },
    ].take(60).toList();
    final errors = [..._errors];
    try {
      final r = await _client
          .post(
            Uri.parse('$_api/v1/telemetry'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'events': events, 'errors': errors}),
          )
          .timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) {
        _counts.clear();
        _errors.removeRange(0, errors.length);
      }
    } on Object {
      // On réessaiera plus tard.
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_kCounts, jsonEncode(_counts));
  }
}
