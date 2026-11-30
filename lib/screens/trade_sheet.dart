import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../services/trade_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/stock_widgets.dart';
import 'add_money_screen.dart';

double units(BigInt raw, int decimals) => raw.toDouble() / math.pow(10, decimals);

String fmtUnits(double u) => u >= 100 ? u.toStringAsFixed(2) : (u >= 1 ? u.toStringAsFixed(4) : u.toStringAsPrecision(4));

/// Tokenized stocks are for eligible people outside the US. Asked once.
Future<bool> ensureEligible(BuildContext context) async {
  final s = context.read<AppState>();
  if (s.eligible) return true;
  var ticked = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Before your first trade'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(
            'Tokenized stocks are real shares held by a regulated custodian, issued as tokens on Base. They give price exposure, not voting rights. '
            'They aren’t available to US persons or in places where they aren’t allowed. Prices can fall and you can lose money.',
            style: TextStyle(height: 1.45),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: ticked,
            onChanged: (v) => set(() => ticked = v ?? false),
            title: const Text('I’m not a US person, and tokenized stocks are allowed where I live.', style: TextStyle(fontSize: 14)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: ticked ? () => Navigator.pop(c, true) : null, child: const Text('Continue')),
        ],
      ),
    ),
  );
  if (ok == true) await s.confirmEligible();
  return ok == true;
}

/// Runs a trade job with a live progress dialog, then shows the result.
Future<T?> runTrade<T>(BuildContext context, String title, Future<T> Function(void Function(String step) onStep) job, {String Function(T result)? done, List<String> Function(T result)? hashes}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _TradeProgress<T>(title: title, job: job, done: done, hashes: hashes),
  );
}

class _TradeProgress<T> extends StatefulWidget {
  final String title;
  final Future<T> Function(void Function(String)) job;
  final String Function(T)? done;
  final List<String> Function(T)? hashes;
  const _TradeProgress({super.key, required this.title, required this.job, this.done, this.hashes});
  @override
  State<_TradeProgress<T>> createState() => _TradeProgressState<T>();
}

class _TradeProgressState<T> extends State<_TradeProgress<T>> {
  String _step = 'Starting';
  T? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.job((st) {
      if (mounted) setState(() => _step = st);
    }).then((r) {
      if (mounted) setState(() => _result = r);
    }).catchError((Object e) {
      if (mounted) setState(() => _error = e is TradeFailed ? e.message : 'Something went wrong: $e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final finished = _result != null || _error != null;
    final hashes = _result != null && widget.hashes != null ? widget.hashes!(_result as T) : const <String>[];
    return PopScope(
      canPop: finished,
      child: AlertDialog(
        title: Text(_error != null ? 'That didn’t go through' : (_result != null ? 'Done' : widget.title)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!finished) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 14),
            Text(_step, style: TextStyle(color: PColors.slate)),
            const SizedBox(height: 6),
            Text('Keep the app open. Network fees are on Potfolio.', style: TextStyle(fontSize: 12, color: PColors.slate)),
          ],
          if (_error != null) Text(_error!, style: const TextStyle(height: 1.4)),
          if (_result != null) ...[
            Row(children: [
              const Icon(Icons.check_circle_rounded, color: PColors.gain),
              const SizedBox(width: 10),
              Expanded(child: Text(widget.done?.call(_result as T) ?? 'Your trade went through.', style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35))),
            ]),
            for (final h in hashes.take(6))
              TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                onPressed: () => launchUrl(Uri.parse('${AppConfig.explorer}/tx/$h'), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text('Basescan · ${h.substring(0, 10)}…'),
              ),
          ],
        ]),
        actions: [
          if (finished) FilledButton(onPressed: () => Navigator.of(context).pop(_result), child: const Text('Close')),
        ],
      ),
    );
  }
}

/// Buy or sell one tokenized stock.
Future<void> showTradeSheet(BuildContext context, Stock stock, {required bool buy}) async {
  final s = context.read<AppState>();
  if (!AppConfig.tradingEnabled) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Trading runs on Base mainnet. This build is a test version.')));
    return;
  }
  if (s.address == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create your Base wallet first (Home › Receive).')));
    return;
  }
  if (!await ensureEligible(context)) return;
  if (!context.mounted) return;
  await s.refreshBalances();
  final held = await s.holding(stock) ?? BigInt.zero;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: PColors.mist,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _TradeSheet(stock: stock, buy: buy, held: held),
  );
}

class _TradeSheet extends StatefulWidget {
  final Stock stock;
  final bool buy;
  final BigInt held;
  const _TradeSheet({required this.stock, required this.buy, required this.held});
  @override
  State<_TradeSheet> createState() => _TradeSheetState();
}

/// Buy: big amount with a number pad (keyboard works too). Sell: pick a share
/// of your holding. Then an order summary and a single confirm button.
class _TradeSheetState extends State<_TradeSheet> {
  late bool _buy = widget.buy;
  String _amt = '';
  double _pct = 1; // sell: share of holding
  TradeQuote? _quote;
  bool _loading = false;
  String? _err;
  final _focus = FocusNode();

  Stock get st => widget.stock;
  bool get _canSell => widget.held > BigInt.zero;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  double get _usd => double.tryParse(_amt) ?? 0;

  BigInt get _sellRaw => _buy ? BigInt.from((_usd * 1e6).floor()) : (_pct >= 1 ? widget.held : BigInt.from((widget.held.toDouble() * _pct).floor()));

  void _reset() {
    _quote = null;
    _err = null;
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      _reset();
      if (k == '<') {
        if (_amt.isNotEmpty) _amt = _amt.substring(0, _amt.length - 1);
        return;
      }
      if (k == '.') {
        if (_amt.contains('.')) return;
        _amt = _amt.isEmpty ? '0.' : '$_amt.';
        return;
      }
      final dot = _amt.indexOf('.');
      if (dot >= 0 && _amt.length - dot > 2) return; // 2 decimals max
      if (dot < 0 && _amt.replaceAll('.', '').length >= 7) return;
      _amt = (_amt == '0') ? k : '$_amt$k';
    });
  }

  void _setAmt(double v) => setState(() {
        _reset();
        _amt = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
      });

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (!_buy || e is KeyUpEvent) return KeyEventResult.ignored;
    final ch = e.character;
    if (ch != null && RegExp(r'^[0-9.]$').hasMatch(ch)) {
      _key(ch);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _key('<');
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter && !_loading) {
      _quote == null ? _review() : _confirm();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _review() async {
    final s = context.read<AppState>();
    final amt = _sellRaw;
    String? err;
    if (_buy && amt < BigInt.from(1000000)) err = 'The smallest buy is \$1.';
    if (_buy && amt.toDouble() / 1e6 > (s.usdc ?? 0) + 0.000001) err = 'You have ${money(s.usdc ?? 0)} cash. Add money or pick a smaller amount.';
    if (!_buy && amt <= BigInt.zero) err = 'You don’t hold any ${st.symbol}.';
    if (err != null) {
      setState(() => _err = err);
      return;
    }
    setState(() {
      _loading = true;
      _err = null;
      _quote = null;
    });
    try {
      final q = await s.trade.quote(side: _buy ? 'buy' : 'sell', token: st.contract!, amount: amt, taker: s.address!);
      if (mounted) setState(() => _quote = q);
    } catch (e) {
      if (mounted) setState(() => _err = e is TradeFailed ? e.message : '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    final s = context.read<AppState>();
    final amt = _sellRaw;
    final nav = Navigator.of(context);
    final r = await runTrade<TradeResult>(
      context,
      _buy ? 'Buying ${st.name}' : 'Selling ${st.name}',
      (step) => _buy ? s.buyStock(st, amt.toDouble() / 1e6, onStep: step) : s.sellStock(st, amt, onStep: step),
      done: (r) => _buy
          ? 'You bought ${fmtUnits(units(r.bought, st.decimals))} ${st.symbol} for ${money(r.sold.toDouble() / 1e6)}.'
          : 'You sold ${fmtUnits(units(r.sold, st.decimals))} ${st.symbol} for ${money(r.bought.toDouble() / 1e6)}.',
      hashes: (r) => [r.hash],
    );
    if (r != null) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cash = s.usdc ?? 0;
    final heldU = units(widget.held, st.decimals);
    final price = st.price;
    final q = _quote;

    // Live estimate before a quote, firm numbers after.
    final String hero;
    final String sub;
    if (_buy) {
      hero = _amt.isEmpty ? '\$0' : '\$$_amt';
      final est = q != null ? units(q.buyAmount, st.decimals) : (price != null && price > 0 ? _usd / price : null);
      sub = est == null || _usd == 0 ? 'Enter an amount' : '${q == null ? '≈ ' : ''}${fmtUnits(est)} ${st.symbol}';
    } else {
      final u = units(_sellRaw, st.decimals);
      hero = '${fmtUnits(u)} ${st.symbol}';
      final usd = q != null ? q.buyAmount.toDouble() / 1e6 : (price != null ? u * price : null);
      sub = usd == null ? 'Selling ${(_pct * 100).round()}% of your ${st.symbol}' : '${q == null ? '≈ ' : ''}${money(usd)}';
    }

    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Header
            Row(children: [
              StockLogo(url: st.logo, fallback: st.name, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(st.name, style: display(20, weight: FontWeight.w700)),
                  Text(price != null ? '${st.symbol} · ${money(price)}' : st.symbol, style: TextStyle(color: PColors.slate, fontSize: 13)),
                ]),
              ),
              if (_canSell) _BuySellToggle(buy: _buy, onChanged: (b) => setState(() {
                    _buy = b;
                    _reset();
                  })),
            ]),
            const SizedBox(height: 22),

            // Amount
            Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                child: FittedBox(
                  key: ValueKey(hero),
                  fit: BoxFit.scaleDown,
                  child: Text(hero, style: display(56, color: (_buy && _amt.isEmpty) ? PColors.slate : PColors.navy)),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(child: Text(sub, style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600))),
            const SizedBox(height: 14),

            // Balance + quick picks
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: PColors.line)),
                child: Text(
                  _buy ? 'Cash available  ${money(cash)}' : 'You own  ${fmtUnits(heldU)} ${st.symbol}${price != null ? '  ·  ${money(heldU * price)}' : ''}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              for (final c in (_buy ? const [5.0, 10.0, 25.0, 50.0] : const [0.25, 0.5, 0.75]))
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: _Pick(
                      label: _buy ? '\$${c.toStringAsFixed(0)}' : '${(c * 100).round()}%',
                      selected: _buy ? _usd == c : _pct == c,
                      onTap: () => _buy ? _setAmt(c) : setState(() {
                        _pct = c;
                        _reset();
                      }),
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _Pick(
                    label: _buy ? 'Max' : 'All',
                    selected: _buy ? (cash >= 1 && _usd == (cash * 100).floor() / 100) : _pct == 1,
                    onTap: () => _buy
                        ? _setAmt((cash * 100).floor() / 100)
                        : setState(() {
                            _pct = 1;
                            _reset();
                          }),
                  ),
                ),
              ),
            ]),

            if (_buy && cash < 1) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddMoneyScreen())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add money to buy'),
              ),
            ],

            // Summary or keypad
            const SizedBox(height: 14),
            AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: q != null
                  ? _Summary(stock: st, buy: _buy, quote: q)
                  : (_buy ? _Keypad(onKey: _key) : const SizedBox(width: double.infinity)),
            ),
            if (_err != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: PColors.loss.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const Icon(Icons.error_outline_rounded, color: PColors.loss, size: 20),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_err!, style: const TextStyle(color: PColors.loss, fontWeight: FontWeight.w600))),
                  ]),
                ),
              ),
            const SizedBox(height: 14),
            Row(children: [
              if (q != null) ...[
                OutlinedButton(
                  onPressed: _loading ? null : () => setState(_reset),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(56, 56), backgroundColor: PColors.surface),
                  child: const Text('Edit'),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: _loading ? null : (q == null ? _review : _confirm),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), backgroundColor: q != null && !_buy ? PColors.clay : null),
                  child: _loading
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Text(q == null ? 'Review order' : (_buy ? 'Buy ${money(_usd)} of ${st.symbol}' : 'Sell for ${money(q.buyAmount.toDouble() / 1e6)}')),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Text('Prices move. You get at least the minimum shown or the trade doesn’t go through. Network fees are on us. Not financial advice.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: PColors.slate, height: 1.4)),
          ]),
        ),
      ),
    );
  }
}

class _BuySellToggle extends StatelessWidget {
  final bool buy;
  final ValueChanged<bool> onChanged;
  const _BuySellToggle({required this.buy, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: PColors.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final b in [true, false])
            GestureDetector(
              onTap: () => onChanged(b),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(color: buy == b ? (b ? PColors.blue : PColors.clay) : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                child: Text(b ? 'Buy' : 'Sell', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: buy == b ? Colors.white : PColors.navy)),
              ),
            ),
        ]),
      );
}

class _Pick extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Pick({required this.label, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? PColors.blueTint : PColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? PColors.blue : PColors.line),
          ),
          child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: selected ? PColors.blue : PColors.navy)),
        ),
      );
}

class _Keypad extends StatelessWidget {
  final ValueChanged<String> onKey;
  const _Keypad({required this.onKey});
  @override
  Widget build(BuildContext context) {
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', '<'];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.3,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: [
        for (final k in keys)
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onKey(k),
              onLongPress: k == '<' ? () { for (var i = 0; i < 10; i++) { onKey('<'); } } : null,
              child: Center(
                child: k == '<'
                    ? Icon(Icons.backspace_outlined, color: PColors.navy, semanticLabel: 'Delete')
                    : Text(k, style: display(26, weight: FontWeight.w700)),
              ),
            ),
          ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  final Stock stock;
  final bool buy;
  final TradeQuote quote;
  const _Summary({required this.stock, required this.buy, required this.quote});

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final st = stock;
    final double perUnit;
    if (buy) {
      final u = units(q.buyAmount, st.decimals);
      perUnit = u > 0 ? q.sellAmount.toDouble() / 1e6 / u : 0;
    } else {
      final u = units(q.sellAmount, st.decimals);
      perUnit = u > 0 ? q.buyAmount.toDouble() / 1e6 / u : 0;
    }
    Widget line(String k, String v, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: PColors.slate))),
            Text(v, style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w600)),
          ]),
        );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: PColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text('Order summary', style: display(16, weight: FontWeight.w700)),
        ),
        line(buy ? 'You pay' : 'You sell', buy ? money(q.sellAmount.toDouble() / 1e6) : '${fmtUnits(units(q.sellAmount, st.decimals))} ${st.symbol}'),
        line(buy ? 'You get about' : 'You receive about', buy ? '${fmtUnits(units(q.buyAmount, st.decimals))} ${st.symbol}' : money(q.buyAmount.toDouble() / 1e6), strong: true),
        if (perUnit > 0) line('Price per share', money(perUnit)),
        line('Minimum', buy ? '${fmtUnits(units(q.minBuyAmount, st.decimals))} ${st.symbol}' : money(q.minBuyAmount.toDouble() / 1e6)),
        if (q.potfolioFee > BigInt.zero) line('Potfolio fee', money(q.potfolioFee.toDouble() / 1e6)),
        line('Network fee', 'Free'),
        if (q.route.isNotEmpty) line('Route', q.route.take(3).join(' · ')),
      ]),
    );
  }
}
