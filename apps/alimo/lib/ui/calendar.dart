import 'dart:async';

import 'package:alimo/app/scope.dart';
import 'package:alimo/app/shell.dart';
import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/shopping.dart';
import 'package:alimo_core/alimo_core.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:alimo_engine/alimo_engine.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// Calendrier du foyer : un mois, des points par jour, et la liste du jour
// choisi. Échéances des aliments, rappels, repas prévus et mangés, achats ;
// chaque ligne mène à l'aliment, à la recette ou à l'achat.

enum _Filter {
  all('Tout'),
  dates('Dates'),
  meals('Repas'),
  purchases('Achats');

  new(this.label);
  final String label;

  bool keeps(CalendarKind k) => switch (this) {
    all => true,
    dates => k == CalendarKind.deadline || k == CalendarKind.reminder,
    meals => k == CalendarKind.planned || k == CalendarKind.eaten,
    purchases => k == CalendarKind.purchase,
  };
}

Color _dot(CalendarItem i) => switch (i.kind) {
  CalendarKind.deadline when i.safety => AlimoColors.markerFocus,
  CalendarKind.deadline || CalendarKind.reminder => AlimoColors.peachText,
  CalendarKind.planned || CalendarKind.eaten => AlimoColors.progress,
  CalendarKind.purchase => AlimoColors.muted,
};

IconData _icon(CalendarItem i) => switch (i.kind) {
  CalendarKind.deadline => Icons.event_busy_outlined,
  CalendarKind.reminder => Icons.notifications_none,
  CalendarKind.planned => Icons.restaurant_outlined,
  CalendarKind.eaten => Icons.check_circle_outline,
  CalendarKind.purchase => Icons.shopping_bag_outlined,
};

class CalendarView extends StatefulWidget {
  const new({super.key});

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  DateTime? _month;
  DateTime? _selected;
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final today = dayOf(scope.now);
    final month = _month ?? DateTime(today.year, today.month);
    final selected = _selected ?? today;
    final first = DateTime(month.year, month.month);
    final last = DateTime(month.year, month.month + 1, 0);
    final items = calendarItems(
      scope.state,
      from: first,
      to: last,
      recipeTitle: (id) => scope.content.recipe(id)?.title,
    ).where((i) => _filter.keeps(i.kind)).toList();
    final byDay = <DateTime, List<CalendarItem>>{};
    for (final i in items) {
      (byDay[i.day] ??= []).add(i);
    }
    final ofDay = byDay[dayOf(selected)] ?? const <CalendarItem>[];
    final soon = items
        .where(
          (i) =>
              i.kind == CalendarKind.deadline &&
              !i.day.isBefore(today) &&
              i.day.difference(today).inDays <= 3,
        )
        .length;
    return AlimoScreen(
      header: 'Calendrier',
      title: _cap(DateFormat('MMMM yyyy', 'fr_FR').format(month)),
      subtitle: soon == 0
          ? 'Dates des aliments, repas et courses du foyer.'
          : '$soon échéance${soon > 1 ? 's' : ''} dans les 3 jours.',
      children: [
        Row(
          children: [
            IconButton.outlined(
              tooltip: 'Mois précédent',
              onPressed: () => setState(() {
                _month = DateTime(month.year, month.month - 1);
                _selected = DateTime(month.year, month.month - 1);
              }),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Center(
                child: TextButton(
                  onPressed: () => setState(() {
                    _month = null;
                    _selected = null;
                  }),
                  child: Text('Aujourd’hui', style: AlimoText.label),
                ),
              ),
            ),
            IconButton.outlined(
              tooltip: 'Mois suivant',
              onPressed: () => setState(() {
                _month = DateTime(month.year, month.month + 1);
                _selected = DateTime(month.year, month.month + 1);
              }),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _MonthGrid(
          month: month,
          today: today,
          selected: dayOf(selected),
          byDay: byDay,
          onTap: (d) => setState(() => _selected = d),
        ),
        const SizedBox(height: 10),
        Segmented<_Filter>(
          values: _Filter.values,
          selected: _filter,
          label: (f) => f.label,
          onChanged: (f) => setState(() => _filter = f),
        ),
        GroupTitle(_cap(DateFormat('EEEE d MMMM', 'fr_FR').format(selected))),
        if (ofDay.isEmpty)
          Note(
            dayOf(selected) == today
                ? 'Rien de daté aujourd’hui.'
                : 'Rien de daté ce jour-là.',
          )
        else
          RowList(
            children: [
              for (final i in ofDay)
                AlimoRow(
                  tone: i.kind == CalendarKind.deadline && i.safety
                      ? RowTone.alert
                      : RowTone.plain,
                  leading: RowMark(
                    _icon(i),
                    peach:
                        i.kind == CalendarKind.deadline ||
                        i.kind == CalendarKind.reminder,
                  ),
                  title: i.title,
                  subtitle: i.detail,
                  onTap: () => _open(context, i),
                ),
            ],
          ),
      ],
    );
  }

  void _open(BuildContext context, CalendarItem i) {
    final scope = AppScope.of(context);
    if (i.lotId case final id?) {
      unawaited(push<void>(context, LotDetailView(lotId: id)));
    } else if (i.recipeId case final id?) {
      if (scope.content.recipe(id) case final r?) {
        unawaited(push<void>(context, RecipeView(recipe: r)));
      }
    } else if (i.purchaseId case final id?) {
      if (scope.state.purchases.where((p) => p.id == id).firstOrNull
          case final p?) {
        unawaited(push<void>(context, PurchaseView(purchase: p)));
      }
    }
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _MonthGrid extends StatelessWidget {
  const new({
    required this.month,
    required this.today,
    required this.selected,
    required this.byDay,
    required this.onTap,
  });
  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final Map<DateTime, List<CalendarItem>> byDay;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final days = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday - 1; // lundi d'abord
    final cells = lead + days;
    final rows = (cells / 7).ceil();
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
      decoration: BoxDecoration(
        color: AlimoColors.surface,
        borderRadius: BorderRadius.circular(AlimoRadius.list),
        border: Border.all(color: AlimoColors.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                Expanded(
                  child: Center(
                    child: Text(
                      d,
                      style: AlimoText.small.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var r = 0; r < rows; r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(child: _cell(r * 7 + c - lead + 1, days)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cell(int n, int days) {
    if (n < 1 || n > days) return const SizedBox(height: 46);
    final day = DateTime(month.year, month.month, n);
    final items = byDay[day] ?? const <CalendarItem>[];
    final isSel = day == selected;
    final isToday = day == today;
    final colors = <Color>{for (final i in items) _dot(i)}.take(3).toList();
    return Semantics(
      button: true,
      selected: isSel,
      label:
          '$n${items.isEmpty ? '' : ', ${items.length} élément${items.length > 1 ? 's' : ''}'}',
      child: InkWell(
        onTap: () => onTap(day),
        borderRadius: BorderRadius.circular(AlimoRadius.control),
        child: Container(
          height: 46,
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            color: isSel ? AlimoColors.forest : null,
            borderRadius: BorderRadius.circular(AlimoRadius.control),
            border: isToday && !isSel
                ? Border.all(color: AlimoColors.forest, width: 1.4)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$n',
                style: AlimoText.label.copyWith(
                  color: isSel ? Colors.white : AlimoColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final c in colors)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          color: isSel ? Colors.white : c,
                          shape: BoxShape.circle,
                        ),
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
}
