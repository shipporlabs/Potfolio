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
import '../widgets/illustrations.dart';
import '../widgets/stock_widgets.dart';
import 'ai_chat_screen.dart';
import 'clubs_screen.dart';
import 'markets_screen.dart';
import 'receive_screen.dart';

/// The Markets tab: a calm hub of white cards. Tap a round icon to open that market's list.
class MarketsHub extends StatelessWidget {
  const MarketsHub({super.key});

  /// Which list opens (Stocks 0, Crypto 1, Football 2). Kept so older callers still compile.
  static final ValueNotifier<int> tab = ValueNotifier<int>(0);

  /// Opens a market list on top of the hub.
  static void open(BuildContext context, int i) {
    tab.value = i;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MarketListScreen(initial: i)));
  }

  Widget _card(String title, Widget child, {String? action, VoidCallback? onAction}) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: display(18, weight: FontWeight.w700))),
            if (action != null) GestureDetector(onTap: onAction, child: Text(action, style: const TextStyle(color: PColors.blue, fontWeight: FontWeight.w700, fontSize: 13.5))),
          ]),
          const SizedBox(height: 14),
          child,
        ]),
      );

  Widget _tile(BuildContext context, dynamic icon, Color color, String label, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(children: [
            Orb3D(icon: icon, color: color, size: 60),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PColors.mist,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
              Container(
                padding: const EdgeInsets.fromLTRB(22, 18, 8, 10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Markets', style: display(32)),
                      const SizedBox(height: 6),
                      Text('Stocks, crypto and football clubs in one calm place.', style: TextStyle(color: PColors.slate, height: 1.4)),
                    ]),
                  ),
                  const CoinStack3D(size: 128),
                ]),
              ),
              _card(
                'Explore',
                Row(children: [
                  _tile(context, Hi.candles, PColors.blue, 'Stocks', () => MarketsHub.open(context, 0)),
                  _tile(context, Hi.bitcoin, const Color(0xFFF7931A), 'Crypto', () => MarketsHub.open(context, 1)),
                  _tile(context, Hi.football, const Color(0xFF12A594), 'Football', () => MarketsHub.open(context, 2)),
                  _tile(context, Hi.sparkles, const Color(0xFF7A5CFF), 'Ask AI', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AiChatScreen()))),
                ]),
              ),
              _card('Trending crypto', const _Trending(), action: 'See all', onAction: () => MarketsHub.open(context, 1)),
              _card(
                'Learn',
                GestureDetector(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AiChatScreen(start: 'How do markets work? Explain it simply.'))),
                  child: Row(children: [
                    Orb3D(icon: Hi.sparkles, color: const Color(0xFF7A5CFF), size: 48),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('How do markets work?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                      const SizedBox(height: 2),
                      Text('Ask the AI in plain English.', style: TextStyle(color: PColors.slate, fontSize: 13)),
                    ])),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
              Text('For information only, not investment advice. Crypto and football are view-only for now.', style: TextStyle(color: PColors.slate, fontSize: 12.5, height: 1.4)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Three crypto rows for the hub, from the same Worker route the crypto list uses.
class _Trending extends StatefulWidget {
  const _Trending();
  @override
  State<_Trending> createState() => _TrendingState();
}

class _TrendingState extends State<_Trending> {
  late final Future<List<Map>> _f = _load();

  Future<List<Map>> _load() async {
    if (!AppConfig.hasWorker) return [];
    final j = await WorkerApi().get('/crypto/markets', query: {'ids': 'bitcoin,ethereum,solana'});
    return ((j['coins'] as List?) ?? []).whereType<Map>().toList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map>>(
      future: _f,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
        final coins = snap.data ?? [];
        if (snap.hasError || coins.isEmpty) return Text('Prices are unavailable right now.', style: TextStyle(color: PColors.slate));
        return Column(children: [
          for (final c in coins)
            AssetRow(
              leading: CoinIcon(url: '${c['image'] ?? ''}', symbol: '${c['symbol']}', size: 42),
              title: '${c['name']}',
              subtitle: '${c['symbol']}'.toUpperCase(),
              price: () {
                final p = (c['price'] as num).toDouble();
                return p >= 1 ? money(p) : '\$${p.toStringAsPrecision(3)}';
              }(),
              change: ((c['change24h'] ?? 0) as num).toDouble(),
              onTap: () => MarketsHub.open(context, 1),
            ),
        ]);
      },
    );
  }
}

/// The full lists: Stocks, Crypto and Football, opened from the hub.
class MarketListScreen extends StatefulWidget {
  final int initial;
  const MarketListScreen({super.key, this.initial = 0});
  @override
  State<MarketListScreen> createState() => _MarketListState();
}

class _MarketListState extends State<MarketListScreen> {
  late int _i = widget.initial;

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
                padding: const EdgeInsets.fromLTRB(16, 8, 20, 4),
                child: Row(children: [
                  RoundHi(Hi.back, onTap: () => Navigator.maybePop(context)),
                  const SizedBox(width: 12),
                  Expanded(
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
                ]),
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
