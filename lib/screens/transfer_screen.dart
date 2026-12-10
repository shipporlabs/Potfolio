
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
import '../widgets/pill_button.dart';
import '../widgets/stock_widgets.dart';
import 'gift_screen.dart';
import 'receipt_screen.dart';
import 'send_screen.dart';

String _short(String a) => a.length > 12 ? '${a.substring(0, 6)}…${a.substring(a.length - 4)}' : a;

/// Step 1 of sending: who are you paying today? Paste a Base wallet, or head to a bank.
/// Send USDC or gift shares you already hold; a gift moves the shares out of your wallet.
class TransferScreen extends StatefulWidget {
  final bool gift;
  const TransferScreen({super.key, this.gift = false});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  late bool _gift = widget.gift;
  final _to = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _to.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = context.read<AppState>();
      s.refreshBalances();
      s.refreshHoldings();
    });
  }

  @override
  void dispose() {
    _to.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _valid => AppState.isAddress(_to.text.trim());

  Future<void> _paste() async {
    final d = await Clipboard.getData('text/plain');
    if (d?.text != null) _to.text = d!.text!.trim();
  }

  void _next() {
    final to = _to.text.trim();
    if (!_valid) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Paste the recipient’s Base wallet address (starts with 0x).')));
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _AmountScreen(gift: _gift, to: to)));
  }

  @override
  Widget build(BuildContext context) {
    final txt = _to.text.trim();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
              Row(children: [RoundHi(Hi.back, onTap: () => Navigator.maybePop(context)), const Spacer()]),
              const SizedBox(height: 18),
              Text(_gift ? 'Who are you gifting today?' : 'Who are you paying today?', style: display(30)),
              const SizedBox(height: 16),
              PillTabs(labels: const ['Send USDC', 'Gift a stock'], icons: [Hi.up, Hi.gift], index: _gift ? 1 : 0, onChanged: (i) => setState(() => _gift = i == 1)),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.only(left: 16, right: 6),
                decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: txt.isNotEmpty && !_valid ? PColors.loss : PColors.line)),
                child: Row(children: [
                  HIcon(Hi.search, size: 20, color: PColors.slate),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _to,
                      focusNode: _focus,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      decoration: InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: 'Base wallet address (0x…)', hintStyle: TextStyle(color: PColors.slate, fontWeight: FontWeight.w500)),
                    ),
                  ),
                  TextButton(onPressed: _paste, child: const Text('Paste', style: TextStyle(fontWeight: FontWeight.w800))),
                ]),
              ),
              if (txt.isNotEmpty && !_valid)
                Padding(padding: const EdgeInsets.only(top: 8, left: 16), child: Text('That doesn’t look like a Base address yet.', style: TextStyle(color: PColors.loss, fontSize: 12.5))),
              const SizedBox(height: 22),
              Row(children: [
                Expanded(child: _Tile(icon: Hi.users, label: 'New person', sub: 'Paste a wallet', onTap: () => _focus.requestFocus())),
                const SizedBox(width: 12),
                Expanded(child: _Tile(icon: Hi.bank, label: 'To a bank', sub: 'Cash out USDC', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SendScreen(toBank: true))))),
              ]),
              if (_gift) ...[
                const SizedBox(height: 12),
                _Tile(icon: Hi.gift, label: 'Someone without a wallet', sub: 'Send a gift link', wide: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GiftScreen()))),
              ],
              const SizedBox(height: 28),
              PillButton('Continue', onTap: _valid ? _next : null),
              const SizedBox(height: 14),
              Text(
                _gift ? 'The shares leave your wallet and land in theirs. It can’t be undone, so check the address.' : 'Sent on Base. Potfolio pays the network fee. It can’t be undone.',
                textAlign: TextAlign.center,
                style: TextStyle(color: PColors.slate, fontSize: 12.5, height: 1.4),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final dynamic icon;
  final String label, sub;
  final VoidCallback onTap;
  final bool wide;
  const _Tile({required this.icon, required this.label, required this.sub, required this.onTap, this.wide = false});
  @override
  Widget build(BuildContext context) => Material(
        color: PColors.surface,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Container(
            width: wide ? double.infinity : null,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: PColors.line)),
            child: Row(children: [
              Container(width: 44, height: 44, decoration: BoxDecoration(color: PColors.blueTint, shape: BoxShape.circle), child: Center(child: HIcon(icon, color: PColors.blue, size: 22))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(sub, style: TextStyle(color: PColors.slate, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Step 2: the blue amount screen.
class _AmountScreen extends StatefulWidget {
  final bool gift;
  final String to;
  const _AmountScreen({required this.gift, required this.to});
  @override
  State<_AmountScreen> createState() => _AmountScreenState();
}

class _AmountScreenState extends State<_AmountScreen> {
  String _amt = '';
  final _note = TextEditingController();
  int _pick = 0;
  bool _busy = false;

  static const _quick = [50, 100, 200, 500];
  static const _glass = Color(0x24FFFFFF);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _gift => widget.gift;
  double get _usd => double.tryParse(_amt) ?? 0;

  double _available(AppState s, List<({Stock stock, double qty, double value})> held) {
    if (!_gift) return s.usdc ?? 0;
    if (held.isEmpty) return 0;
    return held[_pick.clamp(0, held.length - 1)].value;
  }

  void _toast(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _review() async {
    final s = context.read<AppState>();
    final held = s.heldStocks;
    if (_usd <= 0) return _toast('Enter an amount.');
    if (_gift && held.isEmpty) return _toast('Buy a stock first, then you can gift it.');
    final avail = _available(s, held);
    if (_usd > avail + 0.005) return _toast(_gift ? 'You hold ${money(avail)} of that stock.' : 'You have ${money(avail)} USDC.');
    final st = _gift ? held[_pick.clamp(0, held.length - 1)].stock : null;
    final go = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _CheckScreen(gift: _gift, stock: st, usd: _usd, to: widget.to, from: s.address ?? '', note: _note.text.trim(), balanceAfter: avail - _usd),
    ));
    if (go == true && mounted) await _run(s, st, widget.to);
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
    Navigator.of(context, rootNavigator: true).pop();
    setState(() => _busy = false);
    if (err != null) {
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
      await Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => ReceiptScreen(item: item)), (r) => r.isFirst);
    } else {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final held = s.heldStocks;
    final avail = _available(s, held);
    const w = Colors.white;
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
                  RoundHi(Hi.back, onTap: () => Navigator.maybePop(context), bg: _glass, fg: w, size: 42),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                    decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(99)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 30, height: 30, decoration: const BoxDecoration(color: w, shape: BoxShape.circle), child: Center(child: HIcon(Hi.wallet, size: 16, color: PColors.blue))),
                      const SizedBox(width: 8),
                      Text(_short(widget.to), style: const TextStyle(color: w, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  const Spacer(),
                  const SizedBox(width: 42),
                ]),
                const SizedBox(height: 18),
                Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('\$${_amt.isEmpty ? '0' : _amt}', style: TextStyle(color: _amt.isEmpty ? const Color(0x99FFFFFF) : w, fontSize: 64, fontWeight: FontWeight.w500, letterSpacing: -2)),
                    const BlinkCursor(color: kSun, height: 54),
                  ]),
                ),
                const SizedBox(height: 4),
                Center(child: Text(_gift ? 'Gift value · you hold ${money(avail)}' : 'Available ${money(avail)} USDC', style: const TextStyle(color: Color(0xFFD5DEFF)))),
                const SizedBox(height: 14),
                Row(children: [
                  for (final q in _quick)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: GestureDetector(
                          onTap: () => setState(() => _amt = '$q'),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(color: _amt == '$q' ? w : _glass, borderRadius: BorderRadius.circular(99)),
                            child: Center(child: Text('\$$q', style: TextStyle(fontWeight: FontWeight.w700, color: _amt == '$q' ? PColors.blue : w))),
                          ),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 14),
                if (_gift && held.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(22)),
                    child: const Text('You don’t hold any stocks yet. Buy one in Markets, then you can gift it from here.', style: TextStyle(color: w, height: 1.35)),
                  )
                else
                  _FromPicker(
                    gift: _gift,
                    held: held,
                    usdc: s.usdc ?? 0,
                    pick: _pick,
                    onPick: (i) => setState(() => _pick = i),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: _note,
                  maxLength: 60,
                  style: const TextStyle(color: w),
                  decoration: InputDecoration(
                    counterText: '',
                    filled: true,
                    fillColor: _glass,
                    prefixIcon: Padding(padding: const EdgeInsets.all(14), child: HIcon(Hi.note, size: 18, color: const Color(0xFFD5DEFF))),
                    hintText: _gift ? 'Add a note for them' : 'Add a remark (optional)',
                    hintStyle: const TextStyle(color: Color(0xFFB9C6FF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 8),
                AmountPad(color: w, tint: _glass, height: 52, onKey: (k) => setState(() => _amt = applyAmountKey(_amt, k))),
                const SizedBox(height: 8),
                PillButton('Review payment', style: PillStyle.sun, onTap: _busy ? null : _review),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Pay from" dropdown: your USDC, or the stock you are gifting.
class _FromPicker extends StatelessWidget {
  final bool gift;
  final List<({Stock stock, double qty, double value})> held;
  final double usdc;
  final int pick;
  final ValueChanged<int> onPick;
  const _FromPicker({required this.gift, required this.held, required this.usdc, required this.pick, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final i = held.isEmpty ? 0 : pick.clamp(0, held.length - 1);
    final title = gift ? held[i].stock.symbol : 'USDC on Base';
    final sub = gift ? '${held[i].qty.toStringAsFixed(3)} shares · ${money(held[i].value)}' : money(usdc);
    final leading = gift
        ? StockLogo(url: held[i].stock.logo, fallback: held[i].stock.name, size: 36)
        : Container(width: 36, height: 36, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Center(child: HIcon(Hi.wallet, size: 18, color: PColors.blue)));
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(99)),
      child: Row(children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            Text(sub, style: const TextStyle(color: Color(0xFFD5DEFF), fontSize: 12.5)),
          ]),
        ),
        if (gift && held.length > 1) const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
      ]),
    );
    if (!gift || held.length < 2) return tile;
    return GestureDetector(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            for (var k = 0; k < held.length; k++)
              ListTile(
                leading: StockLogo(url: held[k].stock.logo, fallback: held[k].stock.name, size: 40),
                title: Text(held[k].stock.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${held[k].qty.toStringAsFixed(3)} · ${money(held[k].value)}'),
                trailing: k == i ? Icon(Icons.check_rounded, color: PColors.blue) : null,
                onTap: () {
                  onPick(k);
                  Navigator.pop(c);
                },
              ),
          ]),
        ),
      ),
      child: tile,
    );
  }
}

/// Step 3: the "Check and send" ticket with a slide-to-send control.
class _CheckScreen extends StatelessWidget {
  final bool gift;
  final Stock? stock;
  final double usd, balanceAfter;
  final String to, from, note;
  const _CheckScreen({required this.gift, required this.stock, required this.usd, required this.to, required this.from, required this.note, required this.balanceAfter});

  @override
  Widget build(BuildContext context) {
    final what = gift ? 'Gifting ${stock?.symbol ?? ''}' : 'Sending USDC';
    return Scaffold(
      backgroundColor: PColors.mist,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(children: [
                Row(children: [
                  RoundHi(Hi.back, onTap: () => Navigator.pop(context, false)),
                  Expanded(child: Center(child: Text('Check and send', style: display(20, weight: FontWeight.w700)))),
                  const SizedBox(width: 44),
                ]),
                const SizedBox(height: 18),
                Expanded(
                  child: SingleChildScrollView(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
                      decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(32), border: Border.all(color: PColors.line)),
                      child: Column(children: [
                        if (gift && stock != null) StockLogo(url: stock!.logo, fallback: stock!.name, size: 56) else Container(width: 56, height: 56, decoration: BoxDecoration(color: PColors.blueTint, shape: BoxShape.circle), child: Center(child: HIcon(Hi.up, color: PColors.blue))),
                        const SizedBox(height: 12),
                        Text(what, style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(money(usd), style: display(46)),
                        const SizedBox(height: 4),
                        Text('to ${_short(to)}', style: TextStyle(color: PColors.slate)),
                        const TicketDash(),
                        _row('From', from.isEmpty ? 'Your Potfolio wallet' : _short(from)),
                        _row('Network', 'Base'),
                        _row('Fee', 'Paid by Potfolio'),
                        _row('Arrives', 'In about a minute'),
                        if (note.isNotEmpty) _row('Note', note),
                        _row(gift ? 'Left in ${stock?.symbol ?? 'stock'}' : 'Balance after', money(balanceAfter < 0 ? 0 : balanceAfter)),
                        const SizedBox(height: 6),
                        Row(children: [
                          HIcon(Hi.shield, size: 18, color: PColors.slate),
                          const SizedBox(width: 8),
                          Expanded(child: Text('Check the address before you slide. Transfers on Base can’t be reversed.', style: TextStyle(fontSize: 12.5, color: PColors.slate))),
                        ]),
                        const SizedBox(height: 8),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SlideToSend(label: 'Slide to send ${money(usd)}', onDone: () => Navigator.pop(context, true)),
                const SizedBox(height: 6),
                TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel payment', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: TextStyle(color: PColors.slate)),
          const SizedBox(width: 16),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Dashed divider with notches, like a paper ticket.
class TicketDash extends StatelessWidget {
  const TicketDash({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: LayoutBuilder(builder: (_, c) {
          final n = (c.maxWidth / 9).floor();
          return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (var i = 0; i < n; i++) Container(width: 5, height: 1.4, color: PColors.line)]);
        }),
      );
}

/// Slide the knob across to confirm. Sun yellow, with an ink knob.
class SlideToSend extends StatefulWidget {
  final String label;
  final VoidCallback onDone;
  const SlideToSend({super.key, required this.label, required this.onDone});
  @override
  State<SlideToSend> createState() => _SlideToSendState();
}

class _SlideToSendState extends State<SlideToSend> {
  double _x = 0;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    const h = 62.0;
    return LayoutBuilder(builder: (_, c) {
      final max = c.maxWidth - h;
      return Container(
        height: h,
        decoration: BoxDecoration(color: kSun, borderRadius: BorderRadius.circular(h / 2)),
        child: Stack(alignment: Alignment.centerLeft, children: [
          Center(child: Opacity(opacity: (1 - _x / (max <= 0 ? 1 : max)).clamp(0.2, 1), child: Text(widget.label, style: const TextStyle(color: PColors.ink, fontWeight: FontWeight.w800, fontSize: 16)))),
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
              child: Container(width: h - 10, height: h - 10, margin: const EdgeInsets.all(5), decoration: const BoxDecoration(color: PColors.ink, shape: BoxShape.circle), child: const Icon(Icons.arrow_forward_rounded, color: Colors.white)),
            ),
          ),
        ]),
      );
    });
  }
}
