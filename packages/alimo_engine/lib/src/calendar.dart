import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_engine/src/engine.dart';

// Calendrier du foyer : ce qui a une date, au même endroit. Les échéances
// viennent du calendrier de conservation (`deadline`, spec 006), les repas
// de la semaine (008), les achats (009), les repas déclarés (007) et les
// rappels personnels posés sur un lot.

enum CalendarKind {
  /// Échéance d'un aliment (DLC, DDM, ouverture, décongélation…).
  deadline,

  /// Rappel personnel posé sur un lot.
  reminder,

  /// Repas prévu dans la semaine.
  planned,

  /// Repas déclaré.
  eaten,

  /// Achat enregistré.
  purchase,
}

class CalendarItem {
  const new({
    required this.day,
    required this.kind,
    required this.title,
    required this.detail,
    this.lotId,
    this.recipeId,
    this.purchaseId,
    this.safety = false,
  });

  final DateTime day;
  final CalendarKind kind;
  final String title;
  final String detail;
  final String? lotId;
  final String? recipeId;
  final String? purchaseId;

  /// Limite de sécurité (on ne consomme plus après).
  final bool safety;
}

String _deadlineDetail(Lot l, Deadline d) => switch (d.kind) {
  DeadlineKind.printed when l.homemade => 'À finir · fait maison',
  DeadlineKind.printed when l.dateKind == DateKind.ddm =>
    'De préférence avant · DDM',
  DeadlineKind.printed => 'À consommer avant · DLC',
  DeadlineKind.opened =>
    d.safety ? 'À finir · ouvert' : 'De préférence · ouvert',
  DeadlineKind.frozen => 'Meilleur avant · congélateur',
  DeadlineKind.thawed => 'À consommer · décongelé',
  DeadlineKind.estimate => 'À regarder · estimation',
};

/// Tout ce qui a une date entre [from] et [to] inclus, jour par jour.
/// [recipeTitle] donne le nom d'une recette (bibliothèque ou foyer).
List<CalendarItem> calendarItems(
  Household h, {
  required DateTime from,
  required DateTime to,
  required String? Function(String recipeId) recipeTitle,
}) {
  final a = dayOf(from);
  final b = dayOf(to);
  bool inRange(DateTime d) {
    final x = dayOf(d);
    return !x.isBefore(a) && !x.isAfter(b);
  }

  final items = <CalendarItem>[
    for (final l in h.lots) ...[
      if (deadline(l) case final d? when inRange(d.date))
        CalendarItem(
          day: dayOf(d.date),
          kind: CalendarKind.deadline,
          title: l.name,
          detail: _deadlineDetail(l, d),
          lotId: l.id,
          safety: d.safety,
        ),
      for (final e in l.events)
        if (e.reminder case final r? when inRange(r))
          CalendarItem(
            day: dayOf(r),
            kind: CalendarKind.reminder,
            title: l.name,
            detail: e.note?.isNotEmpty == true
                ? 'Rappel · ${e.note}'
                : 'Rappel',
            lotId: l.id,
          ),
    ],
    for (final p in h.plan)
      if (inRange(p.day))
        CalendarItem(
          day: dayOf(p.day),
          kind: CalendarKind.planned,
          title: recipeTitle(p.recipeId) ?? 'Repas prévu',
          detail:
              '${p.slot == 'midi' ? 'Midi' : 'Soir'} · ${p.servings} portion${p.servings > 1 ? 's' : ''}',
          recipeId: p.recipeId,
        ),
    for (final m in h.meals)
      if (inRange(m.date))
        CalendarItem(
          day: dayOf(m.date),
          kind: CalendarKind.eaten,
          title: recipeTitle(m.recipeId) ?? 'Repas',
          detail:
              'Mangé · ${m.portionsEaten} portion${m.portionsEaten > 1 ? 's' : ''}',
          recipeId: m.recipeId,
        ),
    for (final p in h.purchases)
      if (inRange(p.date))
        CalendarItem(
          day: dayOf(p.date),
          kind: CalendarKind.purchase,
          title: p.store.isEmpty ? 'Courses' : 'Courses · ${p.store}',
          detail: '${p.items.length} article${p.items.length > 1 ? 's' : ''}',
          purchaseId: p.id,
        ),
  ];
  // Par jour, puis les échéances de sécurité d'abord, puis le reste.
  int rank(CalendarItem i) => switch (i.kind) {
    CalendarKind.deadline => i.safety ? 0 : 1,
    CalendarKind.reminder => 2,
    CalendarKind.planned => 3,
    CalendarKind.eaten => 4,
    CalendarKind.purchase => 5,
  };
  items.sort((x, y) {
    final c = x.day.compareTo(y.day);
    return c != 0 ? c : rank(x).compareTo(rank(y));
  });
  return items;
}
