import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/alimo_engine.dart';

// Spec 006 partie 2 · Notifications sur le téléphone, regroupées : un seul
// message par jour, à l'heure choisie, qui cite chaque aliment deux fois au
// plus (quand il entre dans la fenêtre « bientôt », puis le jour J). Les
// rappels personnels d'un lot ont leur propre message.

class PlannedNotification {
  const new({
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });
  final DateTime at;
  final String title;
  final String body;

  /// `alerts` ou `lot:<id>` : ce que l'appui ouvre.
  final String payload;
}

String _when(DateTime deadline, DateTime day) =>
    switch (deadline.difference(day).inDays) {
      0 => 'aujourd’hui',
      1 => 'demain',
      final n => 'dans $n jours',
    };

/// Notifications des [days] prochains jours, triées. Rien si les rappels de
/// dates sont coupés (les rappels personnels restent).
List<PlannedNotification> planNotifications(
  Household s,
  DateTime now, {
  int days = 7,
}) {
  final out = <PlannedNotification>[];
  final settings = s.alerts;
  final today = DateTime(now.year, now.month, now.day);
  if (settings.dateReminders) {
    for (var i = 0; i < days; i++) {
      final day = today.add(Duration(days: i));
      final at = day.add(
        Duration(hours: settings.hour, minutes: settings.minute),
      );
      if (!at.isAfter(now)) continue;
      final items = <(Lot, DateTime)>[];
      for (final l in s.lots) {
        final d = deadline(l)?.date;
        if (d == null) continue;
        final due = DateTime(d.year, d.month, d.day);
        final left = due.difference(day).inDays;
        if (left < 0 || left > settings.daysBefore) continue;
        // Premier jour dans la fenêtre (ou aujourd'hui), puis le jour J.
        final enters = due.subtract(Duration(days: settings.daysBefore));
        final first = enters.isBefore(today) ? today : enters;
        if (day == first || day == due) items.add((l, due));
      }
      if (items.isEmpty) continue;
      items.sort((a, b) => a.$2.compareTo(b.$2));
      out.add(
        PlannedNotification(
          at: at,
          title: items.length == 1
              ? 'À utiliser : ${items.single.$1.name}'
              : '${items.length} aliments à utiliser',
          body: [
            for (final (l, d) in items.take(4)) '${l.name} (${_when(d, day)})',
            if (items.length > 4)
              'et ${items.length - 4} autre${items.length > 5 ? 's' : ''}',
          ].join(', '),
          payload: items.length == 1 ? 'lot:${items.single.$1.id}' : 'alerts',
        ),
      );
    }
  }
  for (final l in s.lots) {
    for (final e in l.events) {
      final r = e.reminder;
      if (r == null) continue;
      final at = DateTime(
        r.year,
        r.month,
        r.day,
        settings.hour,
        settings.minute,
      );
      if (!at.isAfter(now) || at.difference(today).inDays >= days) continue;
      out.add(
        PlannedNotification(
          at: at,
          title: 'Rappel : ${l.name}',
          body:
              'Vérifie ce lot après l’opération « ${e.type.label.toLowerCase()} ».',
          payload: 'lot:${l.id}',
        ),
      );
    }
  }
  return out..sort((a, b) => a.at.compareTo(b.at));
}
