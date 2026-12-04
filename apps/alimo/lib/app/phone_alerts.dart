import 'dart:async';

import 'package:alimo/ui/alerts.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_data/alimo_data.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// Spec 006 partie 2 · notifications sur le téléphone (Android, iOS) et
// rappels de produits du foyer. Sur le web, tout reste dans l'app.

/// Clé de navigation : un appui sur une notification ouvre sa chose.
final GlobalKey<NavigatorState> rootNavigator = GlobalKey<NavigatorState>();

void openPayload(String? payload) {
  final nav = rootNavigator.currentState;
  if (nav == null || payload == null) return;
  final Widget screen = payload.startsWith('lot:')
      ? LotDetailView(lotId: payload.substring(4))
      : const AlertsView();
  nav.push(MaterialPageRoute<void>(builder: (_) => screen));
}

class PhoneAlerts {
  new _();
  static final PhoneAlerts instance = PhoneAlerts._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _debounce;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'dates',
      'Dates et rappels',
      channelDescription: 'Aliments à utiliser bientôt, rappels de produits',
    ),
    iOS: DarwinNotificationDetails(),
  );

  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> init() async {
    if (!supported || _ready) return;
    try {
      tzdata.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => openPayload(r.payload),
      );
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        // L'écran d'accueil doit être monté avant d'ouvrir le lot.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => openPayload(launch!.notificationResponse?.payload),
        );
      }
    } on Object catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  /// Demande l'autorisation (au moment où la personne active les rappels).
  Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final ok =
        await android?.requestNotificationsPermission() ??
        await ios?.requestPermissions(alert: true, sound: true) ??
        false;
    return ok;
  }

  /// Reprogramme les messages des 7 prochains jours (regroupés par jour).
  void schedule(Household s, DateTime now) {
    if (!supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () async {
      await init();
      if (!_ready) return;
      try {
        await _plugin.cancelAllPendingNotifications();
        for (final (i, p) in planNotifications(s, now).indexed) {
          await _plugin.zonedSchedule(
            id: 100 + i,
            scheduledDate: tz.TZDateTime.from(p.at, tz.local),
            notificationDetails: _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: p.title,
            body: p.body,
            payload: p.payload,
          );
        }
      } on Object catch (e) {
        debugPrint('Programmation impossible : $e');
      }
    });
  }

  Future<void> showNow(
    int id,
    String title,
    String body,
    String payload,
  ) async {
    if (!supported) return;
    await init();
    if (!_ready) return;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: payload,
    );
  }
}

/// Un avis RappelConso qui touche un lot du foyer.
typedef RecallHit = ({Recall recall, Lot lot, RecallFit fit});

/// Rappels de produits du foyer : vérifiés au démarrage et quand un produit
/// avec code-barres entre dans la cuisine.
class HouseholdRecalls extends ChangeNotifier {
  new _();
  static final HouseholdRecalls instance = HouseholdRecalls._();

  static const _kSeen = 'alimo.recalls.seen';
  List<RecallHit> hits = const [];
  String _checked = '';

  /// Les avis à montrer (pas ceux d'un autre numéro de lot).
  List<RecallHit> get alerts =>
      hits.where((h) => h.fit != RecallFit.otherLot).toList();

  RecallHit? forLot(String lotId) =>
      hits.where((h) => h.lot.id == lotId).firstOrNull;

  Future<void> refresh(RecallService service, List<Lot> lots) async {
    // Une préparation maison est concernée par le rappel d'un de ses
    // ingrédients (spec 016) : on cherche aussi leurs codes-barres.
    final gtins = {
      for (final l in lots) ...[
        if (l.gtin.isNotEmpty) l.gtin,
        for (final o in l.madeFrom)
          if (o.gtin.isNotEmpty) o.gtin,
      ],
    };
    final key = (gtins.toList()..sort()).join(',');
    if (key == _checked) return;
    _checked = key;
    if (gtins.isEmpty) {
      hits = const [];
      notifyListeners();
      return;
    }
    try {
      final recalls = await service.forGtins(gtins);
      hits = [
        for (final r in recalls)
          for (final l in lots)
            if (matchRecallWithOrigins(r, l) case final fit?)
              (recall: r, lot: l, fit: fit),
      ];
      notifyListeners();
      await _notifyNew();
    } on Object {
      _checked = '';
    }
  }

  Future<void> _notifyNew() async {
    final p = await SharedPreferences.getInstance();
    final seen = p.getStringList(_kSeen)?.toSet() ?? {};
    for (final h in alerts) {
      final key = '${h.recall.id}:${h.lot.id}';
      if (!seen.add(key)) continue;
      await PhoneAlerts.instance.showNow(
        key.hashCode & 0x7fffffff,
        h.fit == RecallFit.yourLot
            ? 'Rappel : ne consomme pas ${h.lot.name}'
            : 'Rappel de produit : ${h.lot.name}',
        h.fit == RecallFit.yourLot
            ? 'Ton lot figure dans l’avis officiel. Touche pour les consignes.'
            : 'Vérifie le numéro de lot sur l’emballage.',
        'lot:${h.lot.id}',
      );
    }
    await p.setStringList(_kSeen, seen.toList());
  }
}

/// Garde les notifications et les rappels à jour quand le foyer change.
void watchHousehold(FoodAction action, RecallService recalls) {
  void sync() {
    PhoneAlerts.instance.schedule(action.state, action.now);
    unawaited(HouseholdRecalls.instance.refresh(recalls, action.state.lots));
  }

  action.addListener(sync);
  sync();
}
