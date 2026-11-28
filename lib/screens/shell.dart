import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/brand.dart';
import 'activity_screen.dart';
import 'home_screen.dart';
import 'markets_screen.dart';
import 'pots_screen.dart';
import 'wallet_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Tabs: 0 Home, 1 Markets, 2 Pots, 3 Wallet, 4 Activity.
  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_ShellState>()?.go(tab);
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  void go(int i) => setState(() => _i = i);

  static const _dest = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.candlestick_chart_outlined, Icons.candlestick_chart, 'Markets'),
    (Icons.pie_chart_outline_rounded, Icons.pie_chart_rounded, 'Pots'),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'Wallet'),
    (Icons.history_rounded, Icons.history_rounded, 'Activity'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    const pages = [HomeScreen(), MarketsScreen(), PotsScreen(), WalletScreen(), ActivityScreen()];
    final body = IndexedStack(index: _i, children: pages);
    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            backgroundColor: Colors.white,
            selectedIndex: _i,
            onDestinationSelected: go,
            labelType: NavigationRailLabelType.all,
            indicatorColor: PColors.blueTint,
            leading: const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: PotfolioMark(size: 36)),
            destinations: [for (final d in _dest) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2, color: PColors.blue), label: Text(d.$3))],
          ),
          const VerticalDivider(width: 1, color: PColors.line),
          Expanded(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: body))),
        ]),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Container(
            height: 62,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              boxShadow: [BoxShadow(color: PColors.navy.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8))],
            ),
            child: Row(children: [
              for (var i = 0; i < _dest.length; i++)
                Expanded(
                  flex: _i == i ? 5 : 3,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => go(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(color: _i == i ? PColors.navy : Colors.transparent, borderRadius: BorderRadius.circular(26)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(_i == i ? _dest[i].$2 : _dest[i].$1, size: 22, color: _i == i ? Colors.white : PColors.slate),
                        if (_i == i) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(_dest[i].$3, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
