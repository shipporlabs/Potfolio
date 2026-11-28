import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../targets.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/motion.dart';
import '../widgets/stock_widgets.dart';
import 'add_money_screen.dart';
import 'ambition_screen.dart';
import 'create_pot_screen.dart';
import 'pot_detail_screen.dart';
import 'profile_screen.dart';
import 'send_screen.dart';
import 'share_pot_sheet.dart';
import 'shell.dart';
import 'stock_detail_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final value = s.totalValue;
    final invested = s.totalInvested;
    final change = invested > 0 ? (value - invested) / invested * 100 : 0.0;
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
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
                child: Row(children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: PColors.navy,
                    child: Text((s.user?.firstName ?? '').trim().isEmpty ? 'P' : s.user!.firstName.trim()[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 10),
                  Text((s.user?.firstName ?? '').trim().isEmpty ? 'My account' : s.user!.firstName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                ]),
              ),
              const Spacer(),
              _RoundIcon(icon: Icons.search_rounded, tooltip: 'Search stocks', onTap: () => Shell.goTo(context, 1)),
              const SizedBox(width: 8),
              _RoundIcon(icon: Icons.notifications_none_rounded, tooltip: 'Activity', dot: s.activity.any((a) => a.status == 'pending'), onTap: () => Shell.goTo(context, 4)),
            ]),
            const SizedBox(height: 18),
            _BalanceCard(value: s.walletValue, potsChange: change, hasPots: invested > 0),
            const SizedBox(height: 22),
            const _Assets(),
            const SizedBox(height: 12),
            const _AmbitionCard(),
            const SizedBox(height: 12),
            const _ThingsToDo(),
            SectionTitle('Your pots', action: s.myPots.isEmpty ? null : 'See all', onAction: () => Shell.goTo(context, 2)),
            if (s.myPots.isEmpty)
              PCard(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreatePotScreen())),
                child: Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.auto_awesome_rounded, color: PColors.blue),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Create your first pot', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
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
            SectionTitle('Start a goal', action: 'All goals', onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreatePotScreen()))),
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: goalTemplates.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) => _GoalChip(t: goalTemplates[i]),
              ),
            ),
            const SizedBox(height: 8),
            SectionTitle('On Base today', action: 'Markets', onAction: () => Shell.goTo(context, 1)),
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
                    for (final st in show)
                      StockTile(stock: st, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockDetailScreen(stock: st)))),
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
          color: Colors.white,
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

/// Gradient balance card sitting on a dark base with Send / Invest / Receive.
class _BalanceCard extends StatelessWidget {
  final double value;
  final double potsChange;
  final bool hasPots;
  const _BalanceCard({required this.value, required this.potsChange, required this.hasPots});

  @override
  Widget build(BuildContext context) {
    final whole = value.floor();
    final cents = ((value - whole) * 100).round().clamp(0, 99).toString().padLeft(2, '0');
    final wholeStr = whole.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
    return Container(
      decoration: BoxDecoration(color: const Color(0xFF0B0F1A), borderRadius: BorderRadius.circular(30)),
      padding: const EdgeInsets.all(6),
      child: Column(children: [
        Container(
          height: 150,
          padding: const EdgeInsets.fromLTRB(22, 20, 16, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7C8CFF), Color(0xFF4D6BFF), Color(0xFF8E7CF8)]),
            boxShadow: [BoxShadow(color: const Color(0xFF4D6BFF).withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))],
          ),
          child: Stack(children: [
            Positioned(right: -30, top: -40, child: Opacity(opacity: 0.18, child: Container(width: 170, height: 170, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white)))),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Total balance', style: TextStyle(color: Color(0xFFE6EAFF), fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('\$$wholeStr', style: display(40, color: Colors.white)),
                Padding(padding: const EdgeInsets.only(bottom: 5), child: Text('.$cents', style: display(24, color: Colors.white.withValues(alpha: 0.6)))),
              ]),
              const Spacer(),
              Text(hasPots ? '${pct(potsChange)} on your pots' : 'USDC + stocks in your wallet',
                  style: TextStyle(color: hasPots && potsChange < 0 ? const Color(0xFFFFD1D1) : const Color(0xFFC9FFE2), fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 4,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddMoneyScreen())),
                  child: const SizedBox(width: 48, height: 48, child: Icon(Icons.add_rounded, color: PColors.navy)),
                ),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            _CardAction(icon: Icons.north_rounded, label: 'Send', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SendScreen()))),
            Container(width: 1, height: 22, color: Colors.white12),
            _CardAction(icon: Icons.auto_awesome_rounded, label: 'Invest', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CreatePotScreen()))),
            Container(width: 1, height: 22, color: Colors.white12),
            _CardAction(icon: Icons.south_rounded, label: 'Receive', onTap: () => Shell.goTo(context, 3)),
          ]),
        ),
      ]),
    );
  }
}

class _CardAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _CardAction({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

/// What's in the wallet: USDC plus each stock held.
class _Assets extends StatelessWidget {
  const _Assets();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final stocks = s.stocks.cached(Market.us);
    final held = <(Stock, double)>[];
    for (final st in stocks) {
      final h = s.holdings[st.contract];
      if (h != null) held.add((st, h.toDouble() / math.pow(10, st.decimals)));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Assets', style: display(20, weight: FontWeight.w700)),
        const Spacer(),
        TextButton(onPressed: () => Shell.goTo(context, 1), child: const Text('View all')),
      ]),
      _AssetRow(
        leading: const CircleAvatar(radius: 20, backgroundColor: Color(0xFF2775CA), child: Text('\$', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18))),
        title: 'USDC',
        sub: 'Digital dollar',
        value: money(s.usdc ?? 0),
        units: '${(s.usdc ?? 0).toStringAsFixed(2)} USDC',
      ),
      for (final h in held)
        _AssetRow(
          leading: StockLogo(url: h.$1.logo, fallback: h.$1.name, size: 40),
          title: h.$1.name,
          sub: h.$1.changePct == null ? h.$1.symbol : pct(h.$1.changePct!),
          subColor: h.$1.changePct == null ? null : (h.$1.changePct! >= 0 ? PColors.gain : PColors.loss),
          value: money(h.$2 * (h.$1.price ?? 0)),
          units: '${h.$2 >= 1 ? h.$2.toStringAsFixed(4) : h.$2.toStringAsPrecision(3)} ${h.$1.symbol}',
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StockDetailScreen(stock: h.$1))),
        ),
      if (held.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Shell.goTo(context, 1),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: PColors.line)),
              child: const Row(children: [
                Icon(Icons.add_chart_rounded, color: PColors.blue),
                SizedBox(width: 10),
                Expanded(child: Text('Buy your first stock. From \$1, on Base.', style: TextStyle(fontWeight: FontWeight.w600))),
                Icon(Icons.chevron_right_rounded, color: PColors.slate),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _AssetRow extends StatelessWidget {
  final Widget leading;
  final String title, sub, value, units;
  final Color? subColor;
  final VoidCallback? onTap;
  const _AssetRow({required this.leading, required this.title, required this.sub, required this.value, required this.units, this.subColor, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(sub, style: TextStyle(fontSize: 12, color: subColor ?? PColors.slate, fontWeight: subColor == null ? FontWeight.w400 : FontWeight.w600)),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text(units, style: const TextStyle(fontSize: 12, color: PColors.slate)),
            ]),
          ]),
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
    return PCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PotDetailScreen(pot: pot))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          LogoStack(urls: pot.allocations.map((a) => a.logo ?? '').toList(), names: pot.allocations.map((a) => a.name).toList()),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(v), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(pct(ch), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ch >= 0 ? PColors.gain : PColors.loss)),
          ]),
        ]),
        const SizedBox(height: 12),
        Text(pot.name, style: display(18, weight: FontWeight.w700)),
        const SizedBox(height: 2),
        if (plan == null) ...[
          Text('${pot.goal.label} · ${pot.allocations.length} stocks', style: const TextStyle(fontSize: 13, color: PColors.slate)),
          const SizedBox(height: 12),
          AllocationBar(weights: pot.allocations.map((a) => a.weight).toList(), height: 8),
        ] else ...[
          Text(
            plan.reached
                ? 'Target reached · ${money(plan.target)}'
                : '${money(plan.invested)} of ${money(plan.target)} · ${money(plan.perPeriod)}/${pot.frequency.short}',
            style: const TextStyle(fontSize: 13, color: PColors.slate),
          ),
          const SizedBox(height: 12),
          AnimatedProgressBar(value: plan.progress, height: 8, background: PColors.line, color: plan.reached ? PColors.gain : PColors.blue),
        ],
      ]),
    );
  }
}

class _GoalChip extends StatelessWidget {
  final GoalTemplate t;
  const _GoalChip({required this.t});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        child: PCard(
          padding: const EdgeInsets.all(8),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CreatePotScreen(template: t))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Center(child: FloatingArt(t.art, height: 78, animate: false))),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                Text(t.isCustom ? 'Set your own' : money(t.target).replaceAll('.00', ''), style: const TextStyle(fontSize: 12, color: PColors.slate)),
              ]),
            ),
          ]),
        ),
      );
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
      _Todo(Icons.account_balance_wallet_rounded, 'Get your Base wallet', 'Free, takes a second', done: s.address != null, onTap: () => Shell.goTo(context, 3)),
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
            Text('$doneCount of ${setup.length} set up', style: const TextStyle(fontSize: 12, color: PColors.slate, fontWeight: FontWeight.w600)),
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
                  const Icon(Icons.chevron_right_rounded, color: PColors.slate),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Entry to "What will it take?", the starting point of the app.
class _AmbitionCard extends StatelessWidget {
  const _AmbitionCard();
  @override
  Widget build(BuildContext context) => Material(
        color: PColors.blue,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AmbitionScreen())),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('What will it take?', style: display(22, color: Colors.white, weight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('Name an ambition, like \$100k in 10 years. See the monthly plan and the strategy behind it.',
                      style: TextStyle(color: Color(0xFFDCE6FF), height: 1.4)),
                ]),
              ),
              const SizedBox(width: 12),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: const Icon(Icons.arrow_forward_rounded, color: PColors.blue),
              ),
            ]),
          ),
        ),
      );
}

class _LearnCard extends StatelessWidget {
  const _LearnCard();
  @override
  Widget build(BuildContext context) => const PCard(
        color: PColors.cream,
        child: Row(children: [
          PotfolioMark(size: 44, background: PColors.cream),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('What do you actually own?', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text('Tokenized stocks track a real share held by a custodian. You get the price exposure, not voting rights.',
                  style: TextStyle(fontSize: 13, height: 1.45, color: PColors.slate)),
            ]),
          ),
        ]),
      );
}
