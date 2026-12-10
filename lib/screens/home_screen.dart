import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../targets.dart';
import '../theme.dart';
import '../widgets/asset_ui.dart';
import '../widgets/brand.dart';
import '../widgets/home_assets.dart';
import '../widgets/hi.dart';
import '../widgets/motion.dart';
import '../widgets/stock_widgets.dart';
import 'add_money_screen.dart';
import 'ai_chat_screen.dart';
import 'create_pot_screen.dart';
import 'pot_detail_screen.dart';
import 'profile_screen.dart';
import 'receive_screen.dart';
import 'shell.dart';
import 'transfer_screen.dart';

void _push(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

/// Home: avatar and bell, a big balance, four outline actions, then Stocks / Crypto / Football pills over one asset list.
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
      backgroundColor: PColors.mist,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: RefreshIndicator(
              onRefresh: () async {
                await s.stocks.list(Market.us, refresh: true);
                await s.refreshPots();
                await s.refreshBalances();
                await s.refreshHoldings();
              },
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
                Row(children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(30),
                    onTap: () => _push(context, const ProfileScreen()),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 22,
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
                  RoundHi(Hi.bell, onTap: () => Shell.goTo(context, 3)),
                  const SizedBox(width: 8),
                  RoundHi(Hi.qr, onTap: () => _push(context, const ReceiveScreen())),
                ]),
                const SizedBox(height: 28),
                _HeroBalance(potsChange: change, hasPots: invested > 0),
                const SizedBox(height: 26),
                const _Actions(),
                const SizedBox(height: 22),
                const _AskAiBar(),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
                  child: const HomeAssets(),
                ),
                const SizedBox(height: 26),
                SectionTitle('Your pots', action: s.myPots.isEmpty ? null : 'See all', onAction: () => Shell.goTo(context, 2)),
                if (s.myPots.isEmpty)
                  PCard(
                    onTap: () => _push(context, const CreatePotScreen()),
                    child: Row(children: [
                      Container(width: 48, height: 48, decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(16)), child: Center(child: HIcon(Hi.sparkles, color: PColors.blue))),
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
                  ...s.myPots.take(3).map((p) => Padding(padding: const EdgeInsets.only(bottom: 10), child: PotCard(pot: p, prices: s.stocks.priceMap()))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Total balance, left-aligned and large. The cents are smaller and lighter.
class _HeroBalance extends StatelessWidget {
  final double potsChange;
  final bool hasPots;
  const _HeroBalance({required this.potsChange, required this.hasPots});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final total = (s.usdc ?? 0) + s.stocksValue;
    final hidden = s.hideBalances;
    final good = potsChange >= 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GestureDetector(
        onTap: s.toggleHideBalances,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Total balance', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600)),
          const SizedBox(width: 6),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: HIcon(hidden ? Hi.eyeOff : Hi.eye, key: ValueKey(hidden), size: 18, color: PColors.slate),
          ),
        ]),
      ),
      const SizedBox(height: 4),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: hidden
            ? Text('••••••', key: const ValueKey('h'), style: display(52))
            : TweenAnimationBuilder<double>(
                key: const ValueKey('v'),
                tween: Tween(begin: 0, end: total),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) {
                  final whole = v.floor();
                  final cents = ((v - whole) * 100).round().clamp(0, 99).toString().padLeft(2, '0');
                  final wholeStr = whole.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
                  return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('\$$wholeStr', style: display(54)),
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('.$cents', style: display(26, color: PColors.slate))),
                  ]);
                },
              ),
      ),
      const SizedBox(height: 6),
      if (hasPots)
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: (good ? PColors.gain : PColors.loss).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
            child: Text(pct(potsChange), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: good ? PColors.gain : PColors.loss)),
          ),
          const SizedBox(width: 8),
          Text('on your pots', style: TextStyle(color: PColors.slate, fontSize: 13)),
        ])
      else
        Text('Add money to get started', style: TextStyle(fontWeight: FontWeight.w600, color: PColors.slate)),
    ]);
  }
}

/// Four circular outline actions under the balance.
class _Actions extends StatelessWidget {
  const _Actions();
  @override
  Widget build(BuildContext context) {
    final items = <(dynamic, String, Widget)>[
      (Hi.up, 'Send', const TransferScreen()),
      (Hi.add, 'Add', const AddMoneyScreen()),
      (Hi.gift, 'Gift', const TransferScreen(gift: true)),
      (Hi.down, 'Receive', const ReceiveScreen()),
    ];
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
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
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: PColors.navy.withValues(alpha: 0.85), width: 1.6)),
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

/// "Ask Potfolio AI anything…": opens the chat. Typing here sends the first message.
class _AskAiBar extends StatefulWidget {
  const _AskAiBar();
  @override
  State<_AskAiBar> createState() => _AskAiBarState();
}

class _AskAiBarState extends State<_AskAiBar> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go([String? text]) {
    final t = (text ?? _c.text).trim();
    _c.clear();
    FocusScope.of(context).unfocus();
    _push(context, AiChatScreen(start: t.isEmpty ? null : t));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
      child: Row(children: [
        HIcon(Hi.sparkles, color: PColors.blue, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _c,
            textInputAction: TextInputAction.send,
            onSubmitted: _go,
            decoration: InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: 'Ask Potfolio AI anything…', hintStyle: TextStyle(color: PColors.slate)),
          ),
        ),
        GestureDetector(
          onTap: _go,
          child: Container(width: 44, height: 44, decoration: const BoxDecoration(color: PColors.blue, shape: BoxShape.circle), child: Center(child: HIcon(Hi.up, color: Colors.white, size: 21))),
        ),
      ]),
    );
  }
}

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

