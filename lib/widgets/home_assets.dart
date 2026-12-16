import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../screens/markets_screen.dart';
import '../screens/stock_detail_screen.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'asset_ui.dart';
import 'stock_widgets.dart';

/// The home screen's stock list: what you hold, then popular tokenized stocks.
class HomeAssets extends StatelessWidget {
  const HomeAssets({super.key});

  Widget _msg(String m) => Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Center(child: Text(m, textAlign: TextAlign.center, style: TextStyle(color: PColors.slate))));
  Widget _wait() => const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()));

  Widget _stocks(BuildContext context, AppState s) {
    final held = s.heldStocks;
    return FutureBuilder<List<Stock>>(
      future: s.stocks.list(Market.us),
      builder: (context, snap) {
        final all = snap.data ?? const <Stock>[];
        final heldSyms = {for (final h in held) h.stock.symbol};
        final popular = all.where((x) => x.investable && !heldSyms.contains(x.symbol)).take(held.isEmpty ? 6 : 3).toList();
        final rows = <Widget>[
          for (final h in held)
            AssetRow(
              leading: StockLogo(url: h.stock.logo, fallback: h.stock.name, size: 44),
              title: h.stock.name,
              subtitle: '${h.qty.toStringAsFixed(3)} ${h.stock.symbol}',
              price: s.hideBalances ? '••••' : money(h.value),
              change: h.stock.changePct,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockDetailScreen(stock: h.stock))),
            ),
          if (held.isNotEmpty && popular.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: Text('Popular', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w700, fontSize: 13))),
          for (final st in popular)
            AssetRow(
              leading: StockLogo(url: st.logo, fallback: st.name, size: 44),
              title: st.name,
              subtitle: st.symbol,
              price: st.price == null ? null : money(st.price!, st.currency),
              change: st.changePct,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockDetailScreen(stock: st))),
            ),
        ];
        if (rows.isEmpty) return snap.connectionState == ConnectionState.waiting ? _wait() : _msg('Stocks are loading. Pull down to refresh.');
        return Column(children: rows);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(s.heldStocks.isNotEmpty ? 'Your stocks' : 'Popular stocks', style: display(20, weight: FontWeight.w700)),
        const Spacer(),
        GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MarketsScreen())),
          child: const Text('See all', style: TextStyle(color: PColors.blue, fontWeight: FontWeight.w700)),
        ),
      ]),
      const SizedBox(height: 6),
      _stocks(context, s),
    ]);
  }
}
