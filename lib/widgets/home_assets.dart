import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../screens/clubs_screen.dart';
import '../screens/markets_hub.dart';
import '../screens/stock_detail_screen.dart';
import '../services/api.dart';
import '../services/clubs_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'asset_ui.dart';
import 'hi.dart';
import 'pill_button.dart';
import 'stock_widgets.dart';

class _CoinRow {
  final String id, symbol, name, image;
  final double price, change;
  final List<double> spark;
  final double? cap;
  _CoinRow(this.id, this.symbol, this.name, this.image, this.price, this.change, this.spark, this.cap);
}

/// The home screen's asset list: pill tabs for Stocks, Crypto and Football, one row style for all three.
class HomeAssets extends StatefulWidget {
  const HomeAssets({super.key});
  @override
  State<HomeAssets> createState() => _HomeAssetsState();
}

class _HomeAssetsState extends State<HomeAssets> {
  int _tab = 0;
  Future<List<_CoinRow>>? _coins;
  Future<List<Club>>? _clubs;
  final _svc = ClubsService(WorkerApi());

  Future<List<_CoinRow>> _loadCoins() async {
    if (!AppConfig.hasWorker) throw ApiException('Crypto prices need the Potfolio server.', 0);
    final j = await WorkerApi().get('/crypto/markets', query: {'ids': 'bitcoin,ethereum,solana,binancecoin,ripple,dogecoin'});
    return ((j['coins'] as List?) ?? [])
        .whereType<Map>()
        .map((c) => _CoinRow('${c['id']}', '${c['symbol']}', '${c['name']}', '${c['image'] ?? ''}', (c['price'] as num).toDouble(), ((c['change24h'] ?? 0) as num).toDouble(),
            ((c['spark'] as List?) ?? []).whereType<num>().map((e) => e.toDouble()).toList(), (c['marketCap'] as num?)?.toDouble()))
        .toList();
  }

  void _seeAll() {
    MarketsHub.open(context, _tab);
  }

  String _px(double p) => p >= 1 ? money(p) : '\$${p.toStringAsPrecision(3)}';

  Widget _msg(String m) => Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Center(child: Text(m, textAlign: TextAlign.center, style: TextStyle(color: PColors.slate))));
  Widget _wait() => const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()));

  Widget _stocks(AppState s) {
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

  Widget _crypto() {
    _coins ??= _loadCoins();
    return FutureBuilder<List<_CoinRow>>(
      future: _coins,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return _wait();
        if (snap.hasError) {
          final m = snap.error is ApiException ? (snap.error as ApiException).message : 'Crypto prices are unavailable right now.';
          return _msg(m);
        }
        return Column(children: [
          for (final c in snap.data ?? const <_CoinRow>[])
            AssetRow(
              leading: CoinIcon(url: c.image, symbol: c.symbol, size: 44),
              title: c.name,
              subtitle: c.symbol.toUpperCase(),
              price: _px(c.price),
              change: c.change,
              trailingExtra: MiniSpark(c.spark, color: c.change >= 0 ? PColors.gain : PColors.loss),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CoinDetailScreen(name: c.name, symbol: c.symbol, image: c.image, price: _px(c.price), change: c.change, spark: c.spark, cap: c.cap))),
            ),
        ]);
      },
    );
  }

  Widget _football() {
    _clubs ??= _svc.list();
    return FutureBuilder<List<Club>>(
      future: _clubs,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return _wait();
        if (snap.hasError || (snap.data ?? []).isEmpty) return _msg('Club values are unavailable right now.');
        final list = [...snap.data!]..sort((a, b) => b.value.compareTo(a.value));
        return Column(children: [
          for (final c in list.take(6))
            AssetRow(
              leading: ClubCrest(c, size: 44),
              title: c.short,
              subtitle: c.league,
              price: c.value.toStringAsFixed(1),
              change: c.change24h,
              trailingExtra: MiniSpark(c.spark, color: c.change24h >= 0 ? PColors.gain : PColors.loss),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClubDetailScreen(club: c, service: _svc))),
            ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final held = _tab == 0 && s.heldStocks.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PillTabs(labels: const ['Stocks', 'Crypto', 'Football'], icons: [Hi.candles, Hi.coins, Hi.football], index: _tab, onChanged: (i) => setState(() => _tab = i)),
      const SizedBox(height: 22),
      Row(children: [
        Text(held ? 'Your assets' : (_tab == 0 ? 'Popular stocks' : _tab == 1 ? 'Top coins' : 'Top clubs'), style: display(20, weight: FontWeight.w700)),
        const Spacer(),
        GestureDetector(onTap: _seeAll, child: Text('See all', style: TextStyle(color: PColors.blue, fontWeight: FontWeight.w700))),
      ]),
      const SizedBox(height: 6),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(a), child: c)),
        child: KeyedSubtree(key: ValueKey(_tab), child: switch (_tab) { 0 => _stocks(s), 1 => _crypto(), _ => _football() }),
      ),
      if (_tab != 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(_tab == 1 ? 'Crypto is view-only for now. You can receive SOL and USDC.' : 'Club values are information only. Trading clubs isn’t available.', style: TextStyle(color: PColors.slate, fontSize: 12.5)),
        ),
    ]);
  }
}
