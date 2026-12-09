import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/stock_widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final stocks = _stocks(s);
    final pick = stocks.isEmpty ? null : stocks[_stock.clamp(0, stocks.length - 1)];
    final from = (s.user?.firstName ?? '').trim();
    return Scaffold(
      appBar: AppBar(title: const Text('Gift a stock')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
              _Preview(amount: _amount, stock: pick, note: _note.text, from: from),
              const SizedBox(height: 22),
              Text('Stock', style: display(17, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (stocks.isEmpty)
                Text('Stocks are loading. Open Markets once, then come back.', style: TextStyle(color: PColors.slate))
              else
                SizedBox(
                  height: 40,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < stocks.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(label: Text(stocks[i].name), selected: i == _stock, onSelected: (_) => setState(() => _stock = i)),
                      ),
                  ]),
                ),
              const SizedBox(height: 20),
              Text('Amount', style: display(17, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              Row(children: [
                for (final a in _amounts)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: SizedBox(width: double.infinity, child: Text('\$$a', textAlign: TextAlign.center)),
                        selected: a == _amount,
                        onSelected: (_) => setState(() => _amount = a),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 20),
              TextField(controller: _to, decoration: const InputDecoration(labelText: 'Their name or email or phone', prefixIcon: Icon(Icons.person_outline_rounded))),
              const SizedBox(height: 12),
              TextField(controller: _note, maxLength: 90, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Message')),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: pick == null ? null : () => _share(pick, from),
                icon: const Icon(Icons.card_giftcard_rounded),
                label: Text('Share gift invite · ${money(_amount.toDouble())}'),
              ),
              const SizedBox(height: 12),
              Text(
                'This shares an invite with a link to Potfolio. Sending the stock into their wallet comes with claim links, which are not live yet, so nothing is charged or sent from your wallet.',
                style: TextStyle(color: PColors.slate, fontSize: 12, height: 1.4),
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
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3D7BFF), PColors.blue, Color(0xFF0A1A3A)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (stock != null) StockLogo(url: stock!.logo, fallback: stock!.name, size: 38),
          const SizedBox(width: 10),
          Text(stock?.name ?? 'Pick a stock', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
          const Spacer(),
          const Icon(Icons.card_giftcard_rounded, color: Colors.white70),
        ]),
        const SizedBox(height: 18),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: amount.toDouble()),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Text('\$${v.round()}', style: display(48, color: Colors.white)),
        ),
        const SizedBox(height: 10),
        Text(note.isEmpty ? ' ' : '“$note”', style: const TextStyle(color: Color(0xFFDCE6FF), height: 1.4)),
        const SizedBox(height: 10),
        Text(from.isEmpty ? 'From a friend' : 'From $from', style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ]),
    );
  }
}
