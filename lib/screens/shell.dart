import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import '../widgets/brand.dart';
import 'activity_screen.dart';
import 'home_screen.dart';
import 'markets_screen.dart';
import 'pots_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Tabs: 0 Home, 1 Markets, 2 Pots, 3 Activity. Wallet opens from Home (Receive).
  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_ShellState>()?.go(tab);
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  void go(int i) => setState(() => _i = i);

  static const _dest = [
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Home'),
    (Icons.insights_outlined, Icons.insights_rounded, 'Markets'),
    (Icons.donut_small_outlined, Icons.donut_large_rounded, 'Pots'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Activity'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    const pages = [HomeScreen(), MarketsScreen(), PotsScreen(), ActivityScreen()];
    final body = IndexedStack(index: _i, children: pages);
    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            backgroundColor: PColors.surface,
            selectedIndex: _i,
            onDestinationSelected: go,
            labelType: NavigationRailLabelType.all,
            indicatorColor: PColors.blueTint,
            leading: const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: PotfolioMark(size: 36)),
            destinations: [for (final d in _dest) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2, color: PColors.blue), label: Text(d.$3))],
          ),
          VerticalDivider(width: 1, color: PColors.line),
          Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: body))),
        ]),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: _NavBar(index: _i, items: _dest, onTap: (i) {
        if (i != _i) HapticFeedback.selectionClick();
        go(i);
      }),
    );
  }
}

/// Floating pill nav: a gradient highlight glides to the selected tab, its icon
/// fills in with a springy pop and the label slides up.
class _NavBar extends StatelessWidget {
  final int index;
  final List<(IconData, IconData, String)> items;
  final ValueChanged<int> onTap;
  const _NavBar({required this.index, required this.items, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: Container(
          height: 68,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: PColors.surface,
            borderRadius: BorderRadius.circular(34),
            border: Border.all(color: PColors.line),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: PColors.dark ? 0.4 : 0.07), blurRadius: 28, offset: const Offset(0, 10))],
          ),
          child: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth / items.length;
            return Stack(children: [
              // gliding highlight
              AnimatedPositioned(
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutBack,
                left: w * index + 3,
                top: 0,
                bottom: 0,
                width: w - 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3D7BFF), PColors.blue]),
                    boxShadow: [BoxShadow(color: PColors.blue.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6))],
                  ),
                ),
              ),
              Row(children: [
                for (var i = 0; i < items.length; i++)
                  SizedBox(
                    width: w,
                    child: Semantics(
                      button: true,
                      selected: i == index,
                      label: items[i].$3,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(i),
                        child: _NavItem(icon: items[i].$1, selectedIcon: items[i].$2, label: items[i].$3, selected: i == index),
                      ),
                    ),
                  ),
              ]),
            ]);
          }),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon, selectedIcon;
  final String label;
  final bool selected;
  const _NavItem({required this.icon, required this.selectedIcon, required this.label, required this.selected});

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      // Pop + slight tilt when a tab becomes selected.
      TweenAnimationBuilder<double>(
        key: ValueKey(selected),
        tween: Tween(begin: selected && !reduce ? 0.0 : 1.0, end: 1.0),
        duration: const Duration(milliseconds: 520),
        curve: Curves.elasticOut,
        builder: (_, t, child) => Transform.rotate(
          angle: selected ? (1 - t) * -0.35 : 0,
          child: Transform.scale(scale: selected ? 0.6 + 0.4 * t : 1, child: child),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Icon(selected ? selectedIcon : icon, key: ValueKey(selected), size: 23, color: selected ? Colors.white : PColors.slate),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: selected
            ? Padding(
                padding: const EdgeInsets.only(top: 3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: reduce ? 1.0 : 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 6 * (1 - t)), child: child)),
                  child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.1)),
                ),
              )
            : const SizedBox(width: 0, height: 0),
      ),
    ]);
  }
}
