import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models.dart';
import '../services/api.dart';
import '../services/copy_service.dart';
import '../state/app_state.dart';
import '../targets.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/hi.dart';
import '../widgets/motion.dart';
import '../widgets/stock_widgets.dart';
import 'add_money_screen.dart';
import 'ambition_screen.dart';
import 'copy_screen.dart';
import 'create_pot_screen.dart';
import 'insights_screen.dart';
import 'pot_detail_screen.dart';
import 'profile_screen.dart';
import 'receive_screen.dart';
import 'transfer_screen.dart';
import 'share_pot_sheet.dart';
import 'shell.dart';
import 'stock_detail_screen.dart';
import 'wallet_screen.dart';

void _push(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

/// Home: one big balance, four round actions, a swipeable promo strip, then assets, pots and movers.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final value = s.totalValue;
    final invested = s.totalInvested;
    final change = invested > 0 ? (value - invested) / invested * 100 : 0.0;
    final name = (s.user?.firstName ?? '').trim();
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await s.stocks.list(Market.us, refresh: true);
            await s.refreshPots();
            await s.refreshBalances();
            await s.refreshHoldings();
          },
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
            Row(children: [
              InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () => _push(context, const ProfileScreen()),
                child: Row(children: [
                  CircleAvatar(
                    radius: 21,
                    backgroundColor: PColors.ink,
                    child: Text(name.isEmpty ? 'P' : name[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Welcome back', style: TextStyle(fontSize: 12, color: PColors.slate)),
                    Text(name.isEmpty ? 'My account' : name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ]),
                ]),
              ),
              const Spacer(),
              _RoundIcon(icon: Icons.search_rounded, tooltip: 'Search stocks', onTap: () => Shell.goTo(context, 1)),
              const SizedBox(width: 8),
              _RoundIcon(icon: Icons.notifications_none_rounded, tooltip: 'Activity', dot: s.activity.any((a) => a.status == 'pending'), onTap: () => Shell.goTo(context, 3)),
            ]),
            const SizedBox(height: 26),
            _HeroBalance(potsChange: change, hasPots: invested > 0),
            const SizedBox(height: 24),
            const _Actions(),
            const SizedBox(height: 24),
            const _Promo(),
            const SizedBox(height: 14),
            const _ThingsToDo(),
            const SizedBox(height: 6),
            const _AssetCards(),
            SectionTitle('Your pots', action: s.myPots.isEmpty ? null : 'See all', onAction: () => Shell.goTo(context, 2)),
            if (s.myPots.isEmpty)
              PCard(
                onTap: () => _push(context, const CreatePotScreen()),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.auto_awesome_rounded, color: PColors.blue),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Create your first pot', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('Pick a goal and the Guardian builds an explained mix.', style: TextStyle(fontSize: 13, color: PColors.slate)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ]),
              )
            else
              ...s.myPots.take(3).map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PotCard(pot: p, prices: s.stocks.priceMap()),
                  )),
            const SizedBox(height: 8),
            SectionTitle('Market movers', action: 'Markets', onAction: () => Shell.goTo(context, 1)),
            FutureBuilder<List<Stock>>(
              future: s.stocks.list(Market.us),
              builder: (context, snap) {
                final list = (snap.data ?? []).where((x) => x.investable).take(6).toList();
                final show = list.isNotEmpty ? list : (snap.data ?? []).take(6).toList();
                if (snap.connectionState == ConnectionState.waiting && show.isEmpty) {
                  return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                }
                return PCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Column(children: [
                    for (final st in show) StockTile(stock: st, onTap: () => _push(context, StockDetailScreen(stock: st))),
                  ]),
                );
              },
            ),
            const SizedBox(height: 16),
            const _LearnCard(),
          ]),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool dot;
  const _RoundIcon({required this.icon, required this.tooltip, required this.onTap, this.dot = false});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: PColors.surface,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(alignment: Alignment.center, children: [
                Icon(icon, size: 22, color: PColors.navy),
                if (dot) Positioned(right: 11, top: 10, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: PColors.clay, shape: BoxShape.circle))),
              ]),
            ),
          ),
        ),
      );
}


/// Total balance, centred and large: cash plus stocks held. The cents are smaller and lighter.
class _HeroBalance extends StatelessWidget {
  final double potsChange;
  final bool hasPots;
  const _HeroBalance({required this.potsChange, required this.hasPots});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final total = (s.usdc ?? 0) + s.stocksValue;
    final hidden = s.hideBalances;
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('Total balance', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600)),
        IconButton(
          tooltip: hidden ? 'Show balances' : 'Hide balances',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: s.toggleHideBalances,
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded, key: ValueKey(hidden), color: PColors.slate),
          ),
        ),
      ]),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: hidden
            ? Text('••••••', key: const ValueKey('h'), style: display(48))
            : TweenAnimationBuilder<double>(
                key: const ValueKey('v'),
                tween: Tween(begin: 0, end: total),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) {
                  final whole = v.floor();
                  final cents = ((v - whole) * 100).round().clamp(0, 99).toString().padLeft(2, '0');
                  final wholeStr = whole.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
                  return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('\$$wholeStr', style: display(52)),
                    Padding(padding: const EdgeInsets.only(bottom: 7), child: Text('.$cents', style: display(26, color: PColors.slate))),
                  ]);
                },
              ),
      ),
      const SizedBox(height: 4),
      Text(
        hasPots ? '${pct(potsChange)} on your pots' : 'Add money to get started',
        style: TextStyle(fontWeight: FontWeight.w600, color: !hasPots ? PColors.slate : (potsChange >= 0 ? PColors.gain : PColors.loss)),
      ),
    ]);
  }
}

/// Four round actions under the balance.
class _Actions extends StatelessWidget {
  const _Actions();
  @override
  Widget build(BuildContext context) {
    final items = <(dynamic, String, Widget)>[
      (Hi.add, 'Add', const AddMoneyScreen()),
      (Hi.up, 'Send', const TransferScreen()),
      (Hi.gift, 'Gift', const TransferScreen(gift: true)),
      (Hi.down, 'Receive', const ReceiveScreen()),
    ];
    return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      for (var i = 0; i < items.length; i++)
        _PopIn(
          index: i,
          child: Semantics(
            button: true,
            label: items[i].$2,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _push(context, items[i].$3),
              child: SizedBox(
                width: 72,
                child: Column(children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: PColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: PColors.line),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: PColors.dark ? 0.3 : 0.05), blurRadius: 14, offset: const Offset(0, 6))],
                    ),
                    child: Center(child: HIcon(items[i].$1, color: PColors.navy, size: 24)),
                  ),
                  const SizedBox(height: 8),
                  Text(items[i].$2, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Scale-and-fade entrance, one after another.
class _PopIn extends StatelessWidget {
  final int index;
  final Widget child;
  const _PopIn({required this.index, required this.child});
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final delay = index * 70;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + delay),
      curve: Curves.easeOutBack,
      builder: (_, t, c) {
        final v = ((t * (420 + delay) - delay) / 420).clamp(0.0, 1.0);
        return Opacity(opacity: v, child: Transform.scale(scale: 0.8 + 0.2 * v, child: c));
      },
      child: child,
    );
  }
}

class _PromoData {
  final String title, body, cta;
  final List<Color> colors;
  final IconData icon;
  final VoidCallback Function(BuildContext) go;
  const _PromoData(this.title, this.body, this.cta, this.colors, this.icon, this.go);
}

/// A swipeable strip of three promos with a dot indicator. It moves on by itself every few
/// seconds and stops once the person swipes.
class _Promo extends StatefulWidget {
  const _Promo();
  @override
  State<_Promo> createState() => _PromoState();
}

class _PromoState extends State<_Promo> {
  final _pc = PageController();
  Timer? _t;
  int _i = 0;
  late final List<_PromoData> _slides = [
    _PromoData('Your ambition deserves an investment strategy', 'Name a goal and see what it takes each month.', 'Start', const [Color(0xFF3D7BFF), PColors.blue, Color(0xFF0A1A3A)], Icons.flag_rounded,
        (c) => () => _push(c, const AmbitionScreen())),
    if (AppConfig.hasWorker)
      _PromoData('Follow top traders', 'See what profitable wallets trade on Solana and Base.', 'Explore', const [Color(0xFF8E7CF8), Color(0xFF5B45D6), Color(0xFF1B1348)], Icons.groups_rounded,
          (c) => () => _push(c, CopyScreen(service: CopyService(WorkerApi())))),
    _PromoData('Ask Insights', 'Plain-English answers about stocks and your mix.', 'Ask', const [Color(0xFFFF9A6B), PColors.clay, Color(0xFF7A2E16)], Icons.auto_awesome_rounded,
        (c) => () => _push(c, const InsightsScreen())),
  ];

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_pc.hasClients) return;
      _pc.animateToPage((_i + 1) % _slides.length, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      SizedBox(
        height: 160,
        child: NotificationListener<UserScrollNotification>(
          onNotification: (_) {
            _t?.cancel();
            return false;
          },
          child: PageView.builder(
            controller: _pc,
            itemCount: _slides.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (context, i) {
              final d = _slides[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  borderRadius: BorderRadius.circular(26),
                  clipBehavior: Clip.antiAlias,
                  child: Ink(
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: d.colors)),
                    child: InkWell(
                      onTap: d.go(context),
                      child: Stack(children: [
                        Positioned(right: -24, bottom: -30, child: Icon(d.icon, size: 150, color: Colors.white.withValues(alpha: 0.14))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: display(21, color: Colors.white, weight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Padding(padding: const EdgeInsets.only(right: 70), child: Text(d.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFE6ECFF), height: 1.35))),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                              child: Text(d.cta, style: TextStyle(color: d.colors[1], fontWeight: FontWeight.w800)),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < _slides.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: _i == i ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(color: _i == i ? PColors.blue : PColors.line, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    ]);
  }
}

/// What's in the wallet, as swipeable cards: USDC plus each stock held.
class _AssetCards extends StatelessWidget {
  const _AssetCards();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final held = <(Stock, double)>[];
    for (final st in s.stocks.cached(Market.us)) {
      final h = s.holdings[st.contract];
      if (h != null) held.add((st, h.toDouble() / math.pow(10, st.decimals)));
    }
    final cards = <Widget>[
      _AssetCard(
        leading: const CircleAvatar(radius: 16, backgroundColor: Color(0xFF2775CA), child: Text('\$', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
        title: 'USDC',
        value: s.shown(money(s.usdc ?? 0)),
        sub: 'Digital dollar',
        tint: PColors.blueTint,
        subColor: PColors.slate,
        onTap: () => _push(context, const AddMoneyScreen()),
      ),
      for (final h in held)
        _AssetCard(
          leading: StockLogo(url: h.$1.logo, fallback: h.$1.name, size: 32),
          title: h.$1.symbol,
          value: s.shown(money(h.$2 * (h.$1.price ?? 0))),
          sub: h.$1.changePct == null ? h.$1.name : pct(h.$1.changePct!),
          tint: h.$1.changePct == null ? PColors.blueTint : ((h.$1.changePct ?? 0) >= 0 ? PColors.gain.withValues(alpha: 0.10) : PColors.loss.withValues(alpha: 0.10)),
          subColor: h.$1.changePct == null ? PColors.slate : ((h.$1.changePct ?? 0) >= 0 ? PColors.gain : PColors.loss),
          onTap: () => _push(context, StockDetailScreen(stock: h.$1)),
        ),
      if (held.isEmpty)
        _AssetCard(
          leading: const CircleAvatar(radius: 16, backgroundColor: PColors.blue, child: Icon(Icons.add_chart_rounded, size: 18, color: Colors.white)),
          title: 'First stock',
          value: 'From \$1',
          sub: 'On Base',
          tint: PColors.clayTint,
          subColor: PColors.clay,
          onTap: () => Shell.goTo(context, 1),
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('My assets', style: display(20, weight: FontWeight.w700)),
        const Spacer(),
        TextButton(onPressed: () => Shell.goTo(context, 1), child: const Text('See all')),
      ]),
      SizedBox(
        height: 132,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: cards.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _PopIn(index: i, child: cards[i]),
        ),
      ),
      const SizedBox(height: 18),
    ]);
  }
}

class _AssetCard extends StatelessWidget {
  final Widget leading;
  final String title, value, sub;
  final Color tint, subColor;
  final VoidCallback onTap;
  const _AssetCard({required this.leading, required this.title, required this.value, required this.sub, required this.tint, required this.subColor, required this.onTap});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 158,
        child: Material(
          color: tint,
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  leading,
                  const SizedBox(width: 8),
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                ]),
                const Spacer(),
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: display(22)),
                const SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: subColor)),
              ]),
            ),
          ),
        ),
      );
}

class PotCard extends StatelessWidget {
  final Pot pot;
  final Map<String, double> prices;
  const PotCard({super.key, required this.pot, required this.prices});
  @override
  Widget build(BuildContext context) {
    final v = pot.valueNow(prices);
    final ch = pot.invested > 0 ? (v - pot.invested) / pot.invested * 100 : 0.0;
    final plan = pot.plan();
    final hide = context.select<AppState, bool>((s) => s.hideBalances);
    return PCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PotDetailScreen(pot: pot))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          LogoStack(urls: pot.allocations.map((a) => a.logo ?? '').toList(), names: pot.allocations.map((a) => a.name).toList()),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(hide ? '••••' : money(v), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(pct(ch), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ch >= 0 ? PColors.gain : PColors.loss)),
          ]),
        ]),
        const SizedBox(height: 12),
        Text(pot.name, style: display(18, weight: FontWeight.w700)),
        const SizedBox(height: 2),
        if (plan == null) ...[
          Text('${pot.goal.label} · ${pot.allocations.length} stocks', style: TextStyle(fontSize: 13, color: PColors.slate)),
          const SizedBox(height: 12),
          AllocationBar(weights: pot.allocations.map((a) => a.weight).toList(), height: 8),
        ] else ...[
          Text(
            plan.reached
                ? 'Target reached · ${money(plan.target)}'
                : hide
                    ? 'Target ${money(plan.target)}'
                    : '${money(plan.invested)} of ${money(plan.target)} · ${money(plan.perPeriod)}/${pot.frequency.short}',
            style: TextStyle(fontSize: 13, color: PColors.slate),
          ),
          const SizedBox(height: 12),
          AnimatedProgressBar(value: plan.progress, height: 8, background: PColors.line, color: plan.reached ? PColors.gain : PColors.blue),
        ],
      ]),
    );
  }
}

class _Todo {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool done;
  final bool urgent;
  final VoidCallback onTap;
  const _Todo(this.icon, this.title, this.subtitle, {required this.done, required this.onTap, this.urgent = false});
}

/// A short, friendly checklist: setup steps first, then deposits that are due.
class _ThingsToDo extends StatelessWidget {
  const _ThingsToDo();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final items = <_Todo>[];

    // Deposits due in the next 3 days, or pots behind plan.
    for (final p in s.myPots) {
      final plan = p.plan(now);
      if (plan == null || plan.reached || plan.overdue) continue;
      final daysToDue = plan.nextDue.difference(now).inDays;
      if (p.invested <= 0) {
        items.add(_Todo(Icons.savings_rounded, 'Fund ${p.name}', 'Your plan starts with the first deposit',
            done: false, urgent: true, onTap: () => showAddDeposit(context, p)));
      } else if (plan.delta < -0.5 || daysToDue <= 3) {
        items.add(_Todo(
          Icons.savings_rounded,
          'Add ${money(plan.perPeriod)} to ${p.name}',
          plan.delta < -0.5 ? '${money(-plan.delta)} behind plan' : (daysToDue <= 0 ? 'Due today' : 'Due in $daysToDue ${daysToDue == 1 ? 'day' : 'days'}'),
          done: false,
          urgent: plan.delta < -0.5,
          onTap: () => showAddDeposit(context, p),
        ));
      }
      if (items.length >= 2) break;
    }

    final setup = <_Todo>[
      _Todo(Icons.account_balance_wallet_rounded, 'Get your Base wallet', 'Free, takes a second', done: s.address != null, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen()))),
      _Todo(Icons.flag_rounded, 'Start your first goal', 'Rent, phone, japa or your own', done: s.myPots.isNotEmpty,
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreatePotScreen()))),
      _Todo(Icons.add_card_rounded, 'Add money', 'Card or bank, arrives as USDC', done: s.balance > 0,
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddMoneyScreen()))),
      if (s.myPots.isNotEmpty)
        _Todo(Icons.ios_share_rounded, 'Share a pot', 'Friends keep you on track', done: s.sharedOnce, onTap: () => showSharePot(context, s.myPots.first)),
    ];
    final doneCount = setup.where((t) => t.done).length;
    final open = [...items, ...setup.where((t) => !t.done)];
    if (open.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Things to do', style: display(18, weight: FontWeight.w700)),
            const Spacer(),
            Text('$doneCount of ${setup.length} set up', style: TextStyle(fontSize: 12, color: PColors.slate, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 10),
          AnimatedProgressBar(value: setup.isEmpty ? 1 : doneCount / setup.length, height: 6, color: PColors.gain, background: PColors.line),
          const SizedBox(height: 6),
          for (final t in open.take(4))
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: t.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: t.urgent ? PColors.clayTint : PColors.blueTint, borderRadius: BorderRadius.circular(12)),
                    child: Icon(t.icon, size: 20, color: t.urgent ? PColors.clay : PColors.blue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      Text(t.subtitle, style: TextStyle(fontSize: 12, color: t.urgent ? PColors.clay : PColors.slate)),
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: PColors.slate),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _LearnCard extends StatelessWidget {
  const _LearnCard();
  @override
  Widget build(BuildContext context) => PCard(
        color: PColors.cream,
        child: Row(children: [
          PotfolioMark(size: 44, background: PColors.cream),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('What do you actually own?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('Tokenized stocks track a real share held by a custodian. You get the price exposure, not voting rights.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: PColors.slate)),
            ]),
          ),
        ]),
      );
}
