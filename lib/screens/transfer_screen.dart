import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/trade_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/amount_pad.dart';
import '../widgets/asset_ui.dart';
import '../widgets/hi.dart';
import '../widgets/stock_widgets.dart';
import 'gift_screen.dart';
import 'receipt_screen.dart';
import 'send_screen.dart';

/// Send USDC to a wallet, or gift shares you already hold. A gift moves the shares out of
/// your wallet, so what you bought is reduced by what you give.
class TransferScreen extends StatefulWidget {
  final bool gift;
  const TransferScreen({super.key, this.gift = false});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  late bool _gift = widget.gift;
  String _amt = '';
  final _to = TextEditingController();
  final _note = TextEditingController();
  int _pick = 0;
  bool _busy = false;

  static const _quick = [50, 100, 200, 500];
  static const _glass = Color(0x24FFFFFF);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = context.read<AppState>();
      s.refreshBalances();
      s.refreshHoldings();
    });
  }

  @override
  void dispose() {
    _to.dispose();
    _note.dispose();
    super.dispose();
  }

  double get _usd => double.tryParse(_amt) ?? 0;

  double _available(AppState s, List<({Stock stock, double qty, double value})> held) {
    if (!_gift) return s.usdc ?? 0;
    if (held.isEmpty) return 0;
    return held[_pick.clamp(0, held.length - 1)].value;
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData('text/plain');
    if (d?.text != null) setState(() => _to.text = d!.text!.trim());
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _continue() async {
    final s = context.read<AppState>();
    final held = s.heldStocks;
    final to = _to.text.trim();
    if (!AppState.isAddress(to)) return _toast('Paste the recipient’s Base wallet address (starts with 0x).');
    if (_usd <= 0) return _toast('Enter an amount.');
    final avail = _available(s, held);
    if (_usd > avail + 0.005) return _toast(_gift ? 'You hold ${money(avail)} of that stock.' : 'You have ${money(avail)} USDC.');
    if (_gift && held.isEmpty) return _toast('Buy a stock first, then you can gift it.');
    FocusScope.of(context).unfocus();
    final st = _gift ? held[_pick.clamp(0, held.length - 1)].stock : null;
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (c) => _ConfirmSheet(gift: _gift, stock: st, usd: _usd, to: to, from: s.address ?? ''),
    );
    if (go == true && mounted) await _run(s, st, to);
  }

  Future<void> _run(AppState s, Stock? st, String to) async {
    setState(() => _busy = true);
    final step = ValueNotifier<String>('Starting');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Dialog(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(width: 16),
              Flexible(child: ValueListenableBuilder<String>(valueListenable: step, builder: (_, v, __) => Text(v, style: const TextStyle(fontWeight: FontWeight.w600)))),
            ]),
          ),
        ),
      ),
    );
    String? hash;
    String? err;
    try {
      hash = _gift
          ? await s.giftStock(st!, _usd, to, onStep: (m) => step.value = m, note: _note.text.trim())
          : await s.sendUsdc(to, _usd, onStep: (m) => step.value = m);
    } on TradeFailed catch (e) {
      err = e.toString();
    } catch (_) {
      err = 'Something went wrong. Check your connection and try again.';
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // progress dialog
    setState(() => _busy = false);
    if (err != null) {
      // A failed on-chain attempt is logged; show it, otherwise just explain.
      final failed = s.activity.where((a) => a.status == 'failed').toList();
      if (failed.isNotEmpty && DateTime.now().difference(failed.first.at).inSeconds < 120) {
        await ReceiptScreen.open(context, failed.first);
      } else {
        _toast(err.replaceFirst('TradeFailed: ', ''));
      }
      return;
    }
    final item = s.activity.where((a) => a.id == hash).firstOrNull;
    if (item != null) {
      await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ReceiptScreen(item: item)));
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final held = s.heldStocks;
    final avail = _available(s, held);
    final textC = Colors.white;
    return Scaffold(
      backgroundColor: PColors.blue,
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1740F5), Color(0xFF0A2BD8)])),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 18), children: [
                Row(children: [
                  RoundHi(Hi.back, onTap: () => Navigator.maybePop(context), bg: _glass, fg: textC, size: 42),
                  Expanded(child: Center(child: Text(_gift ? 'Gift a stock' : 'Transfer money', style: display(20, color: textC, weight: FontWeight.w700)))),
                  RoundHi(Hi.bank, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SendScreen(toBank: true))), bg: _glass, fg: textC, size: 42),
                ]),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    for (final e in [(false, 'Send USDC'), (true, 'Gift a stock')])
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _gift = e.$1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(color: _gift == e.$1 ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                            child: Center(child: Text(e.$2, style: TextStyle(fontWeight: FontWeight.w700, color: _gift == e.$1 ? PColors.blue : Colors.white))),
                          ),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                if (_gift) ...[
                  if (held.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(18)),
                      child: Row(children: [
                        HIcon(Hi.gift, color: textC),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('You don’t hold any stocks yet. Buy one in Markets, then you can gift it from here.', style: TextStyle(color: Colors.white, height: 1.35))),
                      ]),
                    )
                  else
                    SizedBox(
                      height: 74,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: held.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final h = held[i];
                          final on = i == _pick.clamp(0, held.length - 1);
                          return GestureDetector(
                            onTap: () => setState(() => _pick = i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(color: on ? Colors.white : _glass, borderRadius: BorderRadius.circular(18)),
                              child: Row(children: [
                                StockLogo(url: h.stock.logo, fallback: h.stock.name, size: 38),
                                const SizedBox(width: 10),
                                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(h.stock.symbol, style: TextStyle(fontWeight: FontWeight.w800, color: on ? PColors.ink : Colors.white)),
                                  Text('${h.qty.toStringAsFixed(3)} · ${money(h.value)}', style: TextStyle(fontSize: 12, color: on ? PColors.slate : const Color(0xFFD5DEFF))),
                                ]),
                              ]),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    Container(width: 38, height: 38, decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle), child: Center(child: HIcon(Hi.wallet, color: textC, size: 20))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _to,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(border: InputBorder.none, hintText: 'Base wallet address (0x…)', hintStyle: TextStyle(color: Color(0xFFB9C6FF), fontWeight: FontWeight.w500)),
                      ),
                    ),
                    TextButton(onPressed: _paste, child: const Text('Paste', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                  ]),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                  decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(22)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_gift ? 'Gift value' : 'Amount to send', style: const TextStyle(color: Color(0xFFD5DEFF))),
                    const SizedBox(height: 6),
                    Center(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('\$${_amt.isEmpty ? '0' : _amt}', style: TextStyle(color: _amt.isEmpty ? const Color(0x99FFFFFF) : Colors.white, fontSize: 56, fontWeight: FontWeight.w500, letterSpacing: -2)),
                        const BlinkCursor(color: Color(0xFF3DDC97), height: 50),
                      ]),
                    ),
                    const SizedBox(height: 6),
                    Center(child: Text('Available: ${money(avail)}', style: const TextStyle(color: Color(0xFFD5DEFF)))),
                  ]),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  for (final q in _quick)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          onTap: () => setState(() => _amt = '$q'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(color: _amt == '$q' ? Colors.white : _glass, borderRadius: BorderRadius.circular(14)),
                            child: Center(child: Text('\$$q', style: TextStyle(fontWeight: FontWeight.w700, color: _amt == '$q' ? PColors.blue : Colors.white))),
                          ),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 8),
                if (_gift)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: TextField(
                      controller: _note,
                      maxLength: 60,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        counterText: '',
                        filled: true,
                        fillColor: _glass,
                        hintText: 'Add a note (optional)',
                        hintStyle: const TextStyle(color: Color(0xFFB9C6FF)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                AmountPad(color: Colors.white, tint: _glass, height: 54, onKey: (k) => setState(() => _amt = applyAmountKey(_amt, k))),
                const SizedBox(height: 8),
                SizedBox(
                  height: 56,
                  child: FilledButton(
                    onPressed: _busy ? null : _continue,
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: PColors.ink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                    child: const Text('Continue'),
                  ),
                ),
                if (_gift)
                  TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GiftScreen())),
                    child: const Text('Gift to someone without a wallet', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                const SizedBox(height: 4),
                Text(
                  _gift ? 'The shares leave your wallet and land in theirs. It can’t be undone, so check the address.' : 'Sent on Base. Potfolio pays the network fee. It can’t be undone.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFB9C6FF), fontSize: 12.5),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Check-and-send sheet with a slide-to-confirm control.
class _ConfirmSheet extends StatelessWidget {
  final bool gift;
  final Stock? stock;
  final double usd;
  final String to, from;
  const _ConfirmSheet({required this.gift, required this.stock, required this.usd, required this.to, required this.from});

  String _short(String a) => a.length > 12 ? '${a.substring(0, 6)}…${a.substring(a.length - 4)}' : a;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(28)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Check and send', style: display(20)),
          const SizedBox(height: 14),
          if (gift && stock != null) StockLogo(url: stock!.logo, fallback: stock!.name, size: 52),
          const SizedBox(height: 8),
          Text(gift ? 'Gifting ${stock?.symbol ?? ''}' : 'Sending USDC', style: TextStyle(color: PColors.slate)),
          Text(money(usd), style: display(38)),
          const SizedBox(height: 10),
          _row('From', _short(from)),
          _row('To', _short(to)),
          _row('Network', 'Base'),
          _row('Fee', 'Paid by Potfolio'),
          const SizedBox(height: 10),
          Row(children: [
            HIcon(Hi.shield, size: 18, color: PColors.slate),
            const SizedBox(width: 8),
            Expanded(child: Text('Check the address before you slide. Transfers on Base can’t be reversed.', style: TextStyle(fontSize: 12.5, color: PColors.slate))),
          ]),
          const SizedBox(height: 14),
          _SlideToConfirm(label: 'Slide to send ${money(usd)}', onDone: () => Navigator.pop(context, true)),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        ]),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [Text(k, style: TextStyle(color: PColors.slate)), const Spacer(), Text(v, style: const TextStyle(fontWeight: FontWeight.w700))]),
      );
}

class _SlideToConfirm extends StatefulWidget {
  final String label;
  final VoidCallback onDone;
  const _SlideToConfirm({required this.label, required this.onDone});
  @override
  State<_SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<_SlideToConfirm> {
  double _x = 0;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    const h = 58.0;
    return LayoutBuilder(builder: (_, c) {
      final max = c.maxWidth - h;
      return Container(
        height: h,
        decoration: BoxDecoration(color: PColors.blue, borderRadius: BorderRadius.circular(h / 2)),
        child: Stack(alignment: Alignment.centerLeft, children: [
          Center(child: Opacity(opacity: (1 - _x / (max == 0 ? 1 : max)).clamp(0.2, 1), child: Text(widget.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)))),
          Positioned(
            left: _x,
            child: GestureDetector(
              onHorizontalDragUpdate: (d) => setState(() => _x = (_x + d.delta.dx).clamp(0.0, max)),
              onHorizontalDragEnd: (_) {
                if (!_done && _x > max * 0.85) {
                  _done = true;
                  setState(() => _x = max);
                  HapticFeedback.mediumImpact();
                  widget.onDone();
                } else {
                  setState(() => _x = 0);
                }
              },
              child: Container(width: h - 8, height: h - 8, margin: const EdgeInsets.all(4), decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: const Icon(Icons.arrow_forward_rounded, color: PColors.blue)),
            ),
          ),
        ]),
      );
    });
  }
}
