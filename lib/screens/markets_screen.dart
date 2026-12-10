import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/stock_widgets.dart';
import '../services/api.dart';
import '../services/clubs_service.dart';
import '../config.dart';
import 'clubs_screen.dart';
import 'copy_screen.dart';
import '../services/copy_service.dart';
import 'stock_detail_screen.dart';

/// Markets: search, market switcher, featured "on Base" cards, sector filters
/// and a clean list with real company logos.
class MarketsScreen extends StatefulWidget {
  const MarketsScreen({super.key});
  @override
  State<MarketsScreen> createState() => _MarketsScreenState();
}

const _sectors = [
  ('all', 'All', Icons.apps_rounded),
  ('tech', 'Tech', Icons.memory_rounded),
  ('finance', 'Finance', Icons.account_balance_rounded),
  ('consumer', 'Consumer', Icons.shopping_bag_outlined),
  ('energy', 'Energy', Icons.bolt_rounded),
  ('health', 'Health', Icons.favorite_border_rounded),
  ('telecom', 'Telecom', Icons.cell_tower_rounded),
  ('industrial', 'Industrial', Icons.factory_outlined),
];

class _MarketsScreenState extends State<MarketsScreen> {
  Market _m = Market.us;
  String _q = '';
  String _sector = 'all';
  bool _watchOnly = false;
  late Future<List<Stock>> _f;
  final _search = TextEditingController();
  final _clubs = ClubsService(WorkerApi());
  final _copy = CopyService(WorkerApi());

  @override
  void initState() {
    super.initState();
    _f = context.read<AppState>().stocks.list(_m);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(Market m) => setState(() {
        _m = m;
        _sector = 'all';
        _f = context.read<AppState>().stocks.list(m);
      });

  void _open(Stock st) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockDetailScreen(stock: st)));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: FutureBuilder<List<Stock>>(
              future: _f,
              builder: (context, snap) {
                final all = snap.data ?? const <Stock>[];
                final sectorsHere = {for (final x in all) x.sector};
                var list = all;
                if (_q.isNotEmpty) list = list.where((x) => x.name.toLowerCase().contains(_q) || x.symbol.toLowerCase().contains(_q)).toList();
                if (_sector != 'all') list = list.where((x) => x.sector == _sector).toList();
                if (_watchOnly) list = list.where((x) => s.watchlist.contains(x.symbol)).toList();
                final featured = all.where((x) => x.investable && x.price != null).take(8).toList();
                final searching = _q.isNotEmpty || _watchOnly || _sector != 'all';

                return RefreshIndicator(
                  onRefresh: () async => setState(() => _f = s.stocks.list(_m, refresh: true)),
                  child: CustomScrollView(slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      sliver: SliverList.list(children: [
                        Row(children: [
                          Expanded(child: Text('Markets', style: display(30))),
                          _WatchToggle(on: _watchOnly, onTap: () => setState(() => _watchOnly = !_watchOnly)),
                        ]),
                        const SizedBox(height: 4),
                        Text(_m == Market.us ? 'Real US shares, tokenized on Base. Buy from \$1.' : '${_m.label} stocks to watch. Trading on Base is US-only for now.',
                            style: TextStyle(color: PColors.slate)),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _search,
                          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search_rounded),
                            hintText: 'Search Apple, NVDA, Tesla…',
                            suffixIcon: _q.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () => setState(() {
                                      _search.clear();
                                      _q = '';
                                    }),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _MarketSwitch(value: _m, onChanged: _pick),
                        if (AppConfig.hasWorker) ...[
                          const SizedBox(height: 14),
                          _ClubsBanner(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClubsScreen(service: _clubs)))),
                          const SizedBox(height: 10),
                          _CopyBanner(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CopyScreen(service: _copy)))),
                        ],
                      ]),
                    ),
                    if (snap.connectionState == ConnectionState.waiting && all.isEmpty)
                      const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
                    else ...[
                      if (!searching && featured.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
                            child: Row(children: [
                              Text('On Base', style: display(19, weight: FontWeight.w700)),
                              const SizedBox(width: 8),
                              const Icon(Icons.verified_rounded, size: 18, color: PColors.blue),
                              const Spacer(),
                              Text('Swipe', style: TextStyle(color: PColors.slate, fontSize: 12)),
                            ]),
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height: 150,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              itemCount: featured.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (_, i) => _FeaturedCard(stock: featured[i], index: i, onTap: () => _open(featured[i])),
                            ),
                          ),
                        ),
                      ],
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 62,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                            children: [
                              for (final sec in _sectors)
                                if (sec.$1 == 'all' || sectorsHere.contains(sec.$1))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: _SectorChip(label: sec.$2, icon: sec.$3, selected: _sector == sec.$1, onTap: () => setState(() => _sector = sec.$1)),
                                  ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                          child: Text(
                            _watchOnly ? 'Your watchlist · ${list.length}' : (_q.isNotEmpty ? 'Results · ${list.length}' : 'All stocks · ${list.length}'),
                            style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                      ),
                      if (list.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.all(40),
                            child: Column(children: [
                              Icon(_watchOnly ? Icons.star_outline_rounded : Icons.search_off_rounded, size: 40, color: PColors.slate),
                              const SizedBox(height: 10),
                              Text(_watchOnly ? 'Tap the star on any stock to watch it here.' : 'No stocks match that.',
                                  textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
                            ]),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
                          sliver: SliverList.builder(
                            itemCount: list.length,
                            itemBuilder: (_, i) => _StockRow(stock: list[i], watching: s.watchlist.contains(list[i].symbol), onTap: () => _open(list[i])),
                          ),
                        ),
                    ],
                  ]),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _WatchToggle extends StatelessWidget {
  final bool on;
  final VoidCallback onTap;
  const _WatchToggle({required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: on ? 'Show all' : 'Watchlist',
        child: Material(
          color: on ? PColors.blue : PColors.surface,
          shape: CircleBorder(side: BorderSide(color: on ? PColors.blue : PColors.line)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, color: on ? Colors.white : PColors.navy),
            ),
          ),
        ),
      );
}

/// Pill switcher for markets.
class _MarketSwitch extends StatelessWidget {
  final Market value;
  final ValueChanged<Market> onChanged;
  const _MarketSwitch({required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: PColors.line)),
        child: Row(children: [
          for (final m in Market.values)
            GestureDetector(
              onTap: () => onChanged(m),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(color: value == m ? PColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                child: Text('${m.flag}  ${m.label}',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: value == m ? Colors.white : PColors.navy)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _SectorChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _SectorChip({required this.label, required this.icon, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? PColors.blueTint : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: selected ? PColors.blue : PColors.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: selected ? PColors.blue : PColors.slate),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: selected ? PColors.blue : PColors.navy)),
          ]),
        ),
      );
}

/// Colourful card for a tokenized stock you can buy right now.
class _FeaturedCard extends StatelessWidget {
  final Stock stock;
  final int index;
  final VoidCallback onTap;
  const _FeaturedCard({required this.stock, required this.index, required this.onTap});

  static const _palettes = [
    [Color(0xFF0052FF), Color(0xFF3D7BFF)],
    [Color(0xFF0A1A3A), Color(0xFF243B6B)],
    [Color(0xFFD9653B), Color(0xFFF08A5D)],
    [Color(0xFF0B8A5C), Color(0xFF2FB383)],
    [Color(0xFF5B4BDB), Color(0xFF8E7CF8)],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = _palettes[index % _palettes.length];
    final ch = stock.changePct;
    return SizedBox(
      width: 168,
      child: Material(
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors)),
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                StockLogo(url: stock.logo, fallback: stock.name, size: 36),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                  child: Text(ch == null ? '24/7' : pct(ch), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ]),
              const Spacer(),
              Text(stock.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text(money(stock.price!, stock.currency), style: display(20, color: Colors.white)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  final Stock stock;
  final bool watching;
  final VoidCallback onTap;
  const _StockRow({required this.stock, required this.watching, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ch = stock.changePct;
    final Color pillBg;
    final Color pillFg;
    final String pill;
    if (ch != null) {
      pillBg = (ch >= 0 ? PColors.gain : PColors.loss).withValues(alpha: 0.12);
      pillFg = ch >= 0 ? PColors.gain : PColors.loss;
      pill = pct(ch);
    } else if (stock.investable) {
      pillBg = PColors.blueTint;
      pillFg = PColors.blue;
      pill = 'On Base';
    } else {
      pillBg = PColors.mist;
      pillFg = PColors.slate;
      pill = 'Watch';
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(children: [
          StockLogo(url: stock.logo, fallback: stock.name, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(stock.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                if (stock.investable) ...[
                  const SizedBox(width: 5),
                  const Icon(Icons.verified_rounded, size: 15, color: PColors.blue),
                ],
                if (watching) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.star_rounded, size: 15, color: PColors.slate),
                ],
              ]),
              const SizedBox(height: 3),
              Text(stock.symbol, style: TextStyle(fontSize: 12.5, color: PColors.slate, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(stock.price != null ? money(stock.price!, stock.currency) : '—',
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: pillBg, borderRadius: BorderRadius.circular(99)),
              child: Text(pill, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: pillFg)),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _ClubsBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _ClubsBanner({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: PColors.line)),
        child: Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.sports_soccer_rounded, color: PColors.blue)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Football clubs', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('Live club valuations and player ratings', style: TextStyle(color: PColors.slate, fontSize: 13)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: PColors.slate),
        ]),
      ),
    );
  }
}

class _CopyBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _CopyBanner({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: PColors.line)),
        child: Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.groups_rounded, color: PColors.blue)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Copy trading', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              Text('Follow top on-chain traders on Solana and Base', style: TextStyle(color: PColors.slate, fontSize: 13)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: PColors.slate),
        ]),
      ),
    );
  }
}
