import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/asset_ui.dart';
import '../widgets/hi.dart';
import '../widgets/pill_button.dart';
import '../widgets/stock_widgets.dart';
import 'transfer_screen.dart';

/// Compose a gift of a stock for a friend or family member and share the invite.
/// The invite is a message with a link to Potfolio. Delivering the stock itself to their
/// wallet needs claim links, which are not live yet, and the screen says so.
class GiftScreen extends StatefulWidget {
  const GiftScreen({super.key});
  @override
  State<GiftScreen> createState() => _GiftScreenState();
}

class _GiftScreenState extends State<GiftScreen> {
  final _to = TextEditingController();
  final _note = TextEditingController(text: 'Your first share. Welcome to investing.');
  int _amount = 25;
  int _stock = 0;

  static const _amounts = [10, 25, 50, 100];

  @override
  void dispose() {
    _to.dispose();
    _note.dispose();
    super.dispose();
  }

  List<Stock> _stocks(AppState s) {
    final all = s.stocks.cached(Market.us);
    final inv = all.where((x) => x.investable).take(8).toList();
    return inv.isNotEmpty ? inv : all.take(8).toList();
  }

  Widget _field(TextEditingController c, String hint, dynamic icon, {int? max, ValueChanged<String>? onChanged}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: PColors.line)),
        child: Row(children: [
          HIcon(icon, size: 19, color: PColors.slate),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: c,
              maxLength: max,
              onChanged: onChanged,
              style: const TextStyle(fontWeight: FontWeight.w600),
              decoration: InputDecoration(counterText: '', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: hint, hintStyle: TextStyle(color: PColors.slate, fontWeight: FontWeight.w500)),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final stocks = _stocks(s);
    final pick = stocks.isEmpty ? null : stocks[_stock.clamp(0, stocks.length - 1)];
    final from = (s.user?.firstName ?? '').trim();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
              Row(children: [RoundHi(Hi.back, onTap: () => Navigator.maybePop(context)), const Spacer()]),
              const SizedBox(height: 16),
              Text('Gift a stock', style: display(34)),
              const SizedBox(height: 4),
              Text('Pick a stock and an amount, then send them an invite.', style: TextStyle(color: PColors.slate)),
              const SizedBox(height: 20),
              _Preview(amount: _amount, stock: pick, note: _note.text, from: from),
              const SizedBox(height: 24),
              Text('Choose a stock', style: display(18, weight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (stocks.isEmpty)
                Text('Stocks are loading. Open Markets once, then come back.', style: TextStyle(color: PColors.slate))
              else
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: stocks.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final on = i == _stock;
                      return GestureDetector(
                        onTap: () => setState(() => _stock = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 84,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: on ? PColors.blue : PColors.line, width: on ? 2 : 1.4)),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            StockLogo(url: stocks[i].logo, fallback: stocks[i].name, size: 38),
                            const SizedBox(height: 6),
                            Text(stocks[i].symbol.replaceAll(RegExp(r'c$'), ''), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 22),
              Text('Amount', style: display(18, weight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: [
                for (final a in _amounts)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: GestureDetector(
                        onTap: () => setState(() => _amount = a),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          decoration: BoxDecoration(color: a == _amount ? PColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(99), border: Border.all(color: a == _amount ? PColors.ink : PColors.line, width: 1.4)),
                          child: Center(child: Text('\$$a', style: TextStyle(fontWeight: FontWeight.w800, color: a == _amount ? Colors.white : PColors.navy))),
                        ),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 22),
              _field(_to, 'Their name, email or phone', Hi.users),
              const SizedBox(height: 12),
              _field(_note, 'Add a message', Hi.note, max: 90, onChanged: (_) => setState(() {})),
              const SizedBox(height: 22),
              PillButton('Share gift invite · ${money(_amount.toDouble())}', style: PillStyle.blue, icon: Hi.gift, onTap: pick == null ? null : () => _share(pick, from)),
              const SizedBox(height: 10),
              PillButton('They already have a wallet', style: PillStyle.outline, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TransferScreen(gift: true)))),
              const SizedBox(height: 14),
              Text(
                'The invite is a message with a link to Potfolio. Nothing is charged or sent from your wallet. To send shares you own straight to a wallet, use the second button.',
                style: TextStyle(color: PColors.slate, fontSize: 12.5, height: 1.45),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _share(Stock st, String from) async {
    final who = _to.text.trim();
    final text = '${from.isEmpty ? 'A friend' : from} wants to gift you ${money(_amount.toDouble())} of ${st.name}'
        '${who.isEmpty ? '' : ', $who'}. “${_note.text.trim()}” Start investing from \$1 on Potfolio: ${AppConfig.siteUrl}';
    try {
      await Share.share(text, subject: 'A gift for you');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open sharing on this device.')));
    }
  }
}

class _Preview extends StatelessWidget {
  final int amount;
  final Stock? stock;
  final String note, from;
  const _Preview({required this.amount, required this.stock, required this.note, required this.from});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
      decoration: BoxDecoration(color: PColors.ink, borderRadius: BorderRadius.circular(32)),
      child: Stack(children: [
        Positioned(right: -6, top: -6, child: Container(width: 54, height: 54, decoration: const BoxDecoration(color: kSun, shape: BoxShape.circle), child: Center(child: HIcon(Hi.gift, color: PColors.ink, size: 26)))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (stock != null) StockLogo(url: stock!.logo, fallback: stock!.name, size: 36),
            const SizedBox(width: 10),
            Text(stock?.name ?? 'Pick a stock', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
          ]),
          const SizedBox(height: 22),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: amount.toDouble()),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => Text('\$${v.round()}', style: display(54, color: Colors.white)),
          ),
          const SizedBox(height: 10),
          Text(note.isEmpty ? ' ' : note, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFC9D6FF), height: 1.4)),
          const SizedBox(height: 14),
          Text(from.isEmpty ? 'From a friend' : 'From $from', style: const TextStyle(color: kSun, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ]),
      ]),
    );
  }
}
