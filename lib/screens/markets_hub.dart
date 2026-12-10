import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/clubs_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/asset_detail.dart';
import '../widgets/asset_ui.dart';
import '../widgets/pill_button.dart';
import '../widgets/hi.dart';
import '../widgets/stock_widgets.dart';
import 'clubs_screen.dart';
import 'markets_screen.dart';
import 'receive_screen.dart';

/// The Markets tab: stocks, crypto and football in one place, drawn with the same rows and icons.
class MarketsHub extends StatefulWidget {
  const MarketsHub({super.key});

  /// Set before switching to the Markets tab to open on Stocks (0), Crypto (1) or Football (2).
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);
  @override
  State<MarketsHub> createState() => _MarketsHubState();
}

class _MarketsHubState extends State<MarketsHub> {
  int _i = MarketsHub.tab.value;

  void _sync() {
    if (mounted && _i != MarketsHub.tab.value) setState(() => _i = MarketsHub.tab.value);
  }

  @override
  void initState() {
    super.initState();
    MarketsHub.tab.addListener(_sync);
  }

  @override
  void dispose() {
    MarketsHub.tab.removeListener(_sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PillTabs(
                    labels: const ['Stocks', 'Crypto', 'Football'],
                    icons: [Hi.candles, Hi.coins, Hi.football],
                    index: _i,
                    onChanged: (k) {
                      MarketsHub.tab.value = k;
                      setState(() => _i = k);
                    },
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: IndexedStack(index: _i, children: const [MarketsScreen(), CryptoTab(), FootballTab()]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Coin {
  final String id, symbol, name, image;
  final double price, change;
  final double? cap;
  final List<double> spark;
  _Coin(this.id, this.symbol, this.name, this.image, this.price, this.change, this.cap, this.spark);
}

/// Crypto prices from CoinGecko (through our Worker). View-only for now.
class CryptoTab extends StatefulWidget {
  const CryptoTab({super.key});
  @override
  State<CryptoTab> createState() => _CryptoTabState();
}

class _CryptoTabState extends State<CryptoTab> {
  static const _ids = 'bitcoin,ethereum,solana,binancecoin,ripple,dogecoin,chainlink,avalanche-2,cardano,usd-coin';
  late Future<List<_Coin>> _f = _load();

  Future<List<_Coin>> _load() async {
    if (!AppConfig.hasWorker) throw ApiException('Crypto prices need the Potfolio server.', 0);
    final j = await WorkerApi().get('/crypto/markets', query: {'ids': _ids});
    return ((j['coins'] as List?) ?? [])
        .whereType<Map>()
        .map((c) => _Coin('${c['id']}', '${c['symbol']}', '${c['name']}', '${c['image'] ?? ''}', (c['price'] as num).toDouble(), ((c['change24h'] ?? 0) as num).toDouble(), (c['marketCap'] as num?)?.toDouble(),
            ((c['spark'] as List?) ?? []).whereType<num>().map((e) => e.toDouble()).toList()))
        .toList();
  }

  String _price(double p) => p >= 1 ? money(p) : '\$${p.toStringAsPrecision(3)}';

  void _open(_Coin c) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoinDetailScreen(
          name: c.name,
          symbol: c.symbol,
          image: c.image,
          price: _price(c.price),
          change: c.change,
          spark: c.spark,
          cap: c.cap,
        )));
  }

  Widget _row(_Coin c) => AssetRow(
        leading: CoinIcon(url: c.image, symbol: c.symbol, size: 44),
        title: c.name,
        subtitle: c.symbol,
        price: _price(c.price),
        change: c.change,
        trailingExtra: MiniSpark(c.spark, color: c.change >= 0 ? PColors.gain : PColors.loss),
        onTap: () => _open(c),
      );

  @override
  Widget build(BuildContext context) {
    final usdc = context.watch<AppState>().usdc;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: FutureBuilder<List<_Coin>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (snap.hasError || (snap.data ?? []).isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Crypto prices are unavailable right now.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
                    const SizedBox(height: 14),
                    FilledButton(onPressed: () => setState(() => _f = _load()), child: const Text('Try again')),
                  ]),
                ),
              );
            }
            final all = snap.data!;
            final byChange = [...all]..sort((a, b) => b.change.compareTo(a.change));
            return RefreshIndicator(
              onRefresh: () async {
                setState(() => _f = _load());
                await _f.catchError((_) => <_Coin>[]);
              },
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 110), children: [
                if (usdc != null) ...[
                  const SectionHeader('Your crypto'),
                  AssetRow(
                    leading: const CoinIcon(url: '', symbol: 'USDC', size: 44),
                    title: 'USDC',
                    subtitle: '${usdc.toStringAsFixed(2)} USDC · Base',
                    price: money(usdc),
                    change: 0,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceiveScreen())),
                  ),
                ],
                const SectionHeader('Popular'),
                for (final c in all.take(6)) _row(c),
                const SectionHeader('Top gainers'),
                for (final c in byChange.take(3)) _row(c),
                const SectionHeader('Top losers'),
                for (final c in byChange.reversed.take(3)) _row(c),
                const SizedBox(height: 14),
                Text('Prices from CoinGecko. For information only, not investment advice.', style: TextStyle(color: PColors.slate, fontSize: 12.5)),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// Football clubs and their top players, shown like every other asset.
/// Valuations are read-only for now: trading clubs needs Mirai trading access.
class FootballTab extends StatefulWidget {
  const FootballTab({super.key});
  @override
  State<FootballTab> createState() => _FootballTabState();
}

class _FootballTabState extends State<FootballTab> {
  final _svc = ClubsService(WorkerApi());
  late Future<List<Club>> _f = _svc.list();

  void _open(Club c) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClubDetailScreen(club: c, service: _svc)));

  Widget _row(Club c) => AssetRow(
        leading: ClubCrest(c, size: 44),
        title: c.short,
        subtitle: c.league,
        price: c.value.toStringAsFixed(1),
        change: c.change24h,
        trailingExtra: MiniSpark(c.spark, color: c.change24h >= 0 ? PColors.gain : PColors.loss),
        onTap: () => _open(c),
      );

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: FutureBuilder<List<Club>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
            if (snap.hasError || (snap.data ?? []).isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Club values are unavailable right now.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
                    const SizedBox(height: 14),
                    FilledButton(onPressed: () => setState(() => _f = _svc.list(refresh: true)), child: const Text('Try again')),
                  ]),
                ),
              );
            }
            final all = [...snap.data!]..sort((a, b) => b.value.compareTo(a.value));
            final byChange = [...all]..sort((a, b) => b.change24h.compareTo(a.change24h));
            return RefreshIndicator(
              onRefresh: () async {
                setState(() => _f = _svc.list(refresh: true));
                await _f.catchError((_) => <Club>[]);
              },
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 110), children: [
                const SectionHeader('Top clubs'),
                for (final c in all.take(6)) _row(c),
                const SectionHeader('Risers today'),
                for (final c in byChange.take(3)) _row(c),
                const SectionHeader('Fallers today'),
                for (final c in byChange.reversed.take(3)) _row(c),
                const SizedBox(height: 14),
                Text('Club values are a score that moves with results and player ratings. They come from Mirai, are read-only here, and are not investment advice. Tap a club to see its top players.', style: TextStyle(color: PColors.slate, fontSize: 12.5, height: 1.4)),
              ]),
            );
          },
        ),
      ),
    );
  }
}


/// A coin, drawn with the same detail layout as stocks and clubs. View-only: trading crypto isn't live.
class CoinDetailScreen extends StatelessWidget {
  final String name, symbol, image, price;
  final double change;
  final double? cap;
  final List<double> spark;
  const CoinDetailScreen({super.key, required this.name, required this.symbol, required this.image, required this.price, required this.change, required this.spark, this.cap});

  @override
  Widget build(BuildContext context) {
    return AssetDetailView(
      leading: CoinIcon(url: image, symbol: symbol, size: 48),
      title: name,
      subtitle: symbol.toUpperCase(),
      priceText: price,
      change: change,
      changeLabel: '24h',
      series: spark,
      emptyChart: 'No chart yet',
      facts: [
        ('Symbol', symbol.toUpperCase()),
        if (cap != null) ('Market cap', '\$${NumberFormat.compact().format(cap)}'),
        ('Chart', 'Last 7 days'),
        ('Trading', 'Not live yet'),
      ],
      body: [
        const SizedBox(height: 14),
        Text('Buying and selling crypto in the app isn’t live yet. You can already receive SOL and USDC.', style: TextStyle(color: PColors.slate, fontSize: 13, height: 1.4)),
      ],
      footnote: 'Prices from CoinGecko. For information only, not investment advice.',
      actions: [
        PillButton('Receive SOL or USDC', style: PillStyle.blue, icon: Hi.down, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceiveScreen()))),
      ],
    );
  }
}
