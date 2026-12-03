import 'package:alimo/ui/kitchen.dart';
import 'package:alimo/ui/meals.dart';
import 'package:alimo/ui/shopping.dart';
import 'package:alimo/ui/today.dart';
import 'package:alimo_design/alimo_design.dart';
import 'package:flutter/material.dart';

/// Onglet actif : Aujourd'hui, Cuisine, Repas, Courses.
final ValueNotifier<int> shellTab = ValueNotifier(0);

/// Pousse un écran au-dessus des onglets.
Future<T?> push<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

/// Revient aux onglets sur l'onglet [tab].
void goTab(BuildContext context, int tab) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  shellTab.value = tab;
}

class Shell extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: shellTab,
      builder: (context, tab, _) => switch (tab) {
        1 => const KitchenView(),
        2 => const MealsMenuView(),
        3 => const ShoppingView(),
        _ => const TodayView(),
      },
    );
  }
}

/// Barre d'onglets des planches.
class AlimoTabBar extends StatelessWidget {
  const new({super.key});

  static const List<(IconData, String)> _items = [
    (Icons.home_outlined, "Aujourd'hui"),
    (Icons.kitchen_outlined, 'Cuisine'),
    (Icons.ramen_dining_outlined, 'Repas'),
    (Icons.shopping_basket_outlined, 'Courses'),
  ];

  @override
  Widget build(BuildContext context) {
    final current = shellTab.value;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AlimoColors.line)),
      ),
      padding: const EdgeInsets.fromLTRB(9, 5, 9, 6),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final (i, (icon, label)) in _items.indexed)
              Expanded(
                child: Semantics(
                  selected: i == current,
                  button: true,
                  label: label,
                  child: InkWell(
                    onTap: () => goTab(context, i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 48,
                            height: 25,
                            decoration: BoxDecoration(
                              color: i == current ? AlimoColors.tabPill : null,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              icon,
                              size: 19,
                              color: i == current
                                  ? AlimoColors.forest
                                  : AlimoColors.muted,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            label,
                            style: AlimoText.tab.copyWith(
                              color: i == current
                                  ? AlimoColors.forest
                                  : AlimoColors.muted,
                              fontWeight: i == current
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
