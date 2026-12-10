import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/copy_service.dart';
import '../theme.dart';
import '../widgets/brand.dart';

final _usd = NumberFormat.compactSimpleCurrency(name: 'USD', decimalDigits: 1);

String _signed(double v) => '${v >= 0 ? '+' : '−'}${_usd.format(v.abs())}';

/// Follow top on-chain traders. Data: CoinGecko on-chain top traders (beta), through the Worker.
/// Following only watches public wallet activity. Nothing is bought or sold for the person.
class CopyScreen extends StatefulWidget {
  final CopyService service;
  const CopyScreen({super.key, required this.service});
  @override
  State<CopyScreen> createState() => _CopyScreenState();
}

class _CopyScreenState extends State<CopyScreen> {
  String _network = 'solana';
  String _token = 'jupiter-exchange-solana';
  final _custom = TextEditingController();
  Future<List<Trader>>? _f;
  List<Followed> _following = [];

  static const _presets = {
    'solana': [('Jupiter', 'jupiter-exchange-solana'), ('dogwifhat', 'dogwifcoin')],
    'base': [('Brett', 'brett-based')],
  };

  @override
  void initState() {
    super.initState();
    _load();
    _refreshFollowing();
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _load() => setState(() => _f = widget.service.topTraders(_network, _token));

  Future<void> _refreshFollowing() async {
    final l = await widget.service.followed();
    if (mounted) setState(() => _following = l);
  }

  bool _isFollowing(String address) => _following.any((f) => f.network == _network && f.address == address);

  Future<void> _toggle(Trader t) async {
    HapticFeedback.selectionClick();
    final f = Followed(_network, t.address, t.name);
    if (_isFollowing(t.address)) {
      await widget.service.unfollow(f);
    } else {
      await widget.service.follow(f);
    }
    await _refreshFollowing();
  }

  void _open(String network, String address, String label) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TradesSheet(service: widget.service, network: network, address: address, label: label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Copy trading')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 40), children: [
              Text('Follow top traders', style: display(28)),
              const SizedBox(height: 6),
              Text('See which wallets made the most on a token and what they traded lately. You choose every buy yourself.', style: TextStyle(color: PColors.slate, height: 1.35)),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                segments: const [ButtonSegment(value: 'solana', label: Text('Solana')), ButtonSegment(value: 'base', label: Text('Base'))],
                selected: {_network},
                onSelectionChanged: (s) {
                  _network = s.first;
                  _token = _presets[_network]!.first.$2;
                  _load();
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final p in _presets[_network]!)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(p.$1),
                        selected: _token == p.$2,
                        onSelected: (_) {
                          _token = p.$2;
                          _load();
                        },
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _custom,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) {
                  final t = v.trim();
                  if (t.isEmpty) return;
                  _token = t;
                  _load();
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'Token address or CoinGecko name',
                  suffixIcon: IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () {
                      final t = _custom.text.trim();
                      if (t.isEmpty) return;
                      _token = t;
                      _load();
                    },
                  ),
                ),
              ),
              if (_following.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text('Following', style: display(19, weight: FontWeight.w700)),
                const SizedBox(height: 10),
                for (final f in _following)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PCard(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _Avatar(f.name ?? f.address),
                        title: Text(f.name ?? '${f.address.substring(0, 4)}…${f.address.substring(f.address.length - 4)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(f.network == 'solana' ? 'Solana' : 'Base', style: TextStyle(color: PColors.slate)),
                        trailing: Icon(Icons.chevron_right_rounded, color: PColors.slate),
                        onTap: () => _open(f.network, f.address, f.name ?? 'Followed wallet'),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 22),
              Text('Top by profit', style: display(19, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              FutureBuilder<List<Trader>>(
                future: _f,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()));
                  }
                  if (snap.hasError) {
                    final msg = snap.error is ApiException ? (snap.error as ApiException).message : 'Trader data is unavailable right now.';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(children: [
                        Icon(Icons.query_stats_rounded, size: 40, color: PColors.slate),
                        const SizedBox(height: 10),
                        Text(msg, textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
                        const SizedBox(height: 14),
                        FilledButton(onPressed: _load, child: const Text('Try again')),
                      ]),
                    );
                  }
                  final list = snap.data ?? const <Trader>[];
                  if (list.isEmpty) {
                    return Padding(padding: const EdgeInsets.symmetric(vertical: 28), child: Text('No traders found for this token yet.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)));
                  }
                  return Column(children: [
                    for (var i = 0; i < list.length; i++)
                      _Enter(
                        index: i,
                        child: _TraderRow(
                          rank: i + 1,
                          trader: list[i],
                          following: _isFollowing(list[i].address),
                          onFollow: () => _toggle(list[i]),
                          onOpen: () => _open(_network, list[i].address, list[i].label),
                        ),
                      ),
                  ]);
                },
              ),
              const SizedBox(height: 18),
              Text(
                'Past results do not predict future ones. This is beta on-chain data: a wallet may be a bot, a fund or an exchange. It is information, not advice.',
                style: TextStyle(color: PColors.slate, fontSize: 12, height: 1.4),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Fade and slide a row in, one after another.
class _Enter extends StatelessWidget {
  final int index;
  final Widget child;
  const _Enter({required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final delay = (index.clamp(0, 8)) * 55;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + delay),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) {
        final v = ((t * (380 + delay) - delay) / 380).clamp(0.0, 1.0);
        return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c));
      },
      child: child,
    );
  }
}

class _Avatar extends StatelessWidget {
  final String seed;
  const _Avatar(this.seed);
  @override
  Widget build(BuildContext context) {
    final c = PColors.chart[seed.hashCode.abs() % 3];
    return CircleAvatar(
      radius: 22,
      backgroundColor: c.withValues(alpha: 0.16),
      child: Text(seed.isEmpty ? '?' : seed.substring(0, 1).toUpperCase(), style: TextStyle(color: c, fontWeight: FontWeight.w800)),
    );
  }
}

class _TraderRow extends StatelessWidget {
  final int rank;
  final Trader trader;
  final bool following;
  final VoidCallback onFollow, onOpen;
  const _TraderRow({required this.rank, required this.trader, required this.following, required this.onFollow, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final up = trader.realizedPnl >= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PCard(
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(16),
          child: Row(children: [
            SizedBox(width: 22, child: Text('$rank', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w700))),
            _Avatar(trader.label),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(trader.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${trader.buys} buys · ${trader.sells} sells', style: TextStyle(color: PColors.slate, fontSize: 12)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_signed(trader.realizedPnl), style: TextStyle(fontWeight: FontWeight.w800, color: up ? PColors.gain : PColors.loss)),
              if (trader.returnPct != null) Text('${trader.returnPct! >= 0 ? '+' : '−'}${trader.returnPct!.abs().toStringAsFixed(0)}% on spend', style: TextStyle(color: PColors.slate, fontSize: 11)),
            ]),
            const SizedBox(width: 6),
            IconButton(
              tooltip: following ? 'Unfollow' : 'Follow',
              onPressed: onFollow,
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon(following ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded, key: ValueKey(following), color: following ? PColors.blue : PColors.slate),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TradesSheet extends StatefulWidget {
  final CopyService service;
  final String network, address, label;
  const _TradesSheet({required this.service, required this.network, required this.address, required this.label});
  @override
  State<_TradesSheet> createState() => _TradesSheetState();
}

class _TradesSheetState extends State<_TradesSheet> {
  late final Future<List<WalletTrade>> _f = widget.service.trades(widget.network, widget.address);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.label, style: display(22)),
            const SizedBox(height: 2),
            Text('Recent trades, last 7 days', style: TextStyle(color: PColors.slate)),
            const SizedBox(height: 12),
            Flexible(
              child: FutureBuilder<List<WalletTrade>>(
                future: _f,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
                  if (snap.hasError) {
                    final msg = snap.error is ApiException ? (snap.error as ApiException).message : 'Trades are unavailable right now.';
                    return Padding(padding: const EdgeInsets.all(24), child: Text(msg, textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)));
                  }
                  final l = snap.data ?? const <WalletTrade>[];
                  if (l.isEmpty) return Padding(padding: const EdgeInsets.all(24), child: Text('No trades in the last 7 days.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)));
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: l.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: PColors.line),
                    itemBuilder: (_, i) {
                      final t = l[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(t.isBuy ? Icons.south_west_rounded : Icons.north_east_rounded, color: t.isBuy ? PColors.gain : PColors.loss),
                        title: Text('${t.isBuy ? 'Bought' : 'Sold'}${t.usd != null ? ' ${_usd.format(t.usd!)}' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text([if (t.dex != null) t.dex!, if (t.at != null) DateFormat('d MMM, HH:mm').format(t.at!.toLocal())].join(' · '), style: TextStyle(color: PColors.slate, fontSize: 12)),
                      );
                    },
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
