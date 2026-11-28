import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/offramp_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/stock_widgets.dart';
import 'trade_sheet.dart';

/// Send money out: to a local bank / mobile money account (cash out) or to any Base wallet.
class SendScreen extends StatefulWidget {
  final bool toBank;
  const SendScreen({super.key, this.toBank = true});
  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  late bool _bank = widget.toBank;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AppState>().refreshBalances());
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Send money')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: PColors.navy, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                const Icon(Icons.account_balance_wallet_rounded, color: Colors.white),
                const SizedBox(width: 12),
                const Expanded(child: Text('Available USDC', style: TextStyle(color: Color(0xFFA8B6D4)))),
                Text(money(s.usdc ?? 0), style: display(22, color: Colors.white)),
              ]),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Bank account'), icon: Icon(Icons.account_balance_rounded)),
                ButtonSegment(value: false, label: Text('Crypto wallet'), icon: Icon(Icons.qr_code_rounded)),
              ],
              selected: {_bank},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _bank = v.first),
            ),
            const SizedBox(height: 18),
            if (!AppConfig.tradingEnabled)
              const PCard(color: PColors.blueTint, child: Text('Sending money works on Base mainnet. This build is a test version.'))
            else if (s.address == null)
              const PCard(color: PColors.blueTint, child: Text('Create your Base wallet first (Wallet tab).'))
            else
              AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: _bank ? const _ToBank(key: ValueKey('bank')) : const _ToWallet(key: ValueKey('wallet'))),
          ]),
        ),
      ),
    );
  }
}

// ── To a bank or mobile money account ───────────────────────────────────────
class _ToBank extends StatefulWidget {
  const _ToBank({super.key});
  @override
  State<_ToBank> createState() => _ToBankState();
}

class _ToBankState extends State<_ToBank> {
  String _currency = 'NGN';
  Institution? _inst;
  final _acct = TextEditingController();
  final _amt = TextEditingController();
  String? _name;
  bool _verifying = false;
  String? _verifyErr;
  OfframpQuote? _quote;
  Timer? _debounce;
  String? _err;

  @override
  void dispose() {
    _acct.dispose();
    _amt.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  double get _amount => double.tryParse(_amt.text) ?? 0;
  String get _sym => OfframpService.currencies[_currency]!.$3;

  Future<void> _pickBank() async {
    final s = context.read<AppState>();
    List<Institution> list;
    try {
      list = await s.offramp.institutions(_currency);
    } catch (e) {
      setState(() => _err = '$e');
      return;
    }
    if (!mounted) return;
    final picked = await showModalBottomSheet<Institution>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BankPicker(list: list),
    );
    if (picked != null) {
      setState(() {
        _inst = picked;
        _name = null;
      });
      _verify();
    }
  }

  Future<void> _verify() async {
    final acct = _acct.text.trim();
    if (_inst == null || acct.length < (_currency == 'NGN' ? 10 : 6)) return;
    setState(() {
      _verifying = true;
      _verifyErr = null;
      _name = null;
    });
    try {
      final s = context.read<AppState>();
      final n = await s.offramp.verify(_inst!.code, acct, await s.auth.idToken());
      if (mounted) setState(() => _name = n);
    } catch (e) {
      if (mounted) setState(() => _verifyErr = '$e');
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _requote() {
    _debounce?.cancel();
    setState(() => _quote = null);
    if (_amount < 0.5) return;
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final q = await context.read<AppState>().offramp.rate(_amount, _currency);
        if (mounted) setState(() => _quote = q);
      } catch (e) {
        if (mounted) setState(() => _err = '$e');
      }
    });
  }

  Future<void> _go() async {
    final s = context.read<AppState>();
    setState(() => _err = null);
    if (_amount > (s.usdc ?? 0)) {
      setState(() => _err = 'You have ${money(s.usdc ?? 0)} USDC.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Confirm cash out'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _kv('To', _name!),
          _kv('Bank', _inst!.name),
          _kv('Account', _acct.text.trim()),
          _kv('You send', '${money(_amount)} USDC + small payout fee'),
          if (_quote != null) _kv('They receive', '≈ $_sym${_fmt(_quote!.receive)}'),
          const SizedBox(height: 8),
          const Text('Payouts can’t be reversed once sent. Check the name matches.', style: TextStyle(fontSize: 12, color: PColors.slate)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cash out')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await runTrade<String>(
      context,
      'Cashing out',
      (step) => s.cashOut(amount: _amount, currency: _currency, institution: _inst!, account: _acct.text.trim(), accountName: _name!, onStep: step),
      done: (_) => 'Sent. ${_quote != null ? '$_sym${_fmt(_quote!.receive)}' : 'The money'} is on its way to $_name, usually within minutes.',
      hashes: (h) => [h],
    );
    if (r != null && mounted) Navigator.of(context).pop();
  }

  static String _fmt(double v) {
    final s = v.toStringAsFixed(0);
    return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 92, child: Text(k, style: const TextStyle(color: PColors.slate))),
          Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ready = _inst != null && _name != null && _amount >= 0.5 && _amount <= (s.usdc ?? 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Cash out to your bank or mobile money', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in OfframpService.currencies.entries) ...[
            ChoiceChip(
              label: Text('${e.value.$2} ${e.key}'),
              selected: _currency == e.key,
              showCheckmark: false,
              onSelected: (_) => setState(() {
                _currency = e.key;
                _inst = null;
                _name = null;
                _requote();
              }),
            ),
            const SizedBox(width: 8),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      PCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _pickBank,
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Bank or provider', suffixIcon: Icon(Icons.expand_more_rounded)),
              child: Text(_inst?.name ?? 'Choose', style: TextStyle(fontWeight: FontWeight.w600, color: _inst == null ? PColors.slate : PColors.navy)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _acct,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)],
            decoration: InputDecoration(labelText: _inst?.isMobileMoney == true ? 'Phone number' : 'Account number'),
            onChanged: (v) {
              setState(() => _name = null);
              if (v.length >= (_currency == 'NGN' ? 10 : 9)) _verify();
            },
          ),
          const SizedBox(height: 8),
          if (_verifying) const Row(children: [SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 8), Text('Checking account…', style: TextStyle(color: PColors.slate))]),
          if (_name != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFE8F8EF), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.verified_rounded, color: PColors.gain, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_name!, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
          if (_verifyErr != null) Text(_verifyErr!, style: const TextStyle(color: PColors.loss, fontSize: 13)),
        ]),
      ),
      const SizedBox(height: 12),
      PCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _amt,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,6}(\.\d{0,2})?'))],
            style: display(30),
            decoration: InputDecoration(
              labelText: 'Amount in USDC',
              prefixText: '\$ ',
              suffixIcon: TextButton(
                onPressed: () {
                  _amt.text = (((s.usdc ?? 0) * 0.99 * 100).floor() / 100).toStringAsFixed(2);
                  _requote();
                },
                child: const Text('Max'),
              ),
            ),
            onChanged: (_) => _requote(),
          ),
          const SizedBox(height: 10),
          Row(children: [
            const Text('They receive', style: TextStyle(color: PColors.slate)),
            const Spacer(),
            Text(_quote == null ? (_amount >= 0.5 ? '…' : '—') : '≈ $_sym${_fmt(_quote!.receive)}', style: display(20, weight: FontWeight.w800)),
          ]),
          if (_quote != null) Align(alignment: Alignment.centerRight, child: Text('Rate $_sym${_fmt(_quote!.rate)} per \$1', style: const TextStyle(fontSize: 12, color: PColors.slate))),
        ]),
      ),
      if (_err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err!, style: const TextStyle(color: PColors.loss, fontWeight: FontWeight.w600))),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: ready ? _go : null,
        icon: const Icon(Icons.send_rounded),
        label: Text(_quote != null && ready ? 'Cash out $_sym${_fmt(_quote!.receive)}' : 'Cash out'),
      ),
      const SizedBox(height: 10),
      const Text('Usually arrives in minutes. Network fee on us; a small payout fee is added to what you send.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: PColors.slate)),
    ]);
  }
}

class _BankPicker extends StatefulWidget {
  final List<Institution> list;
  const _BankPicker({required this.list});
  @override
  State<_BankPicker> createState() => _BankPickerState();
}

class _BankPickerState extends State<_BankPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final items = widget.list.where((i) => i.name.toLowerCase().contains(_q.toLowerCase())).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search banks'), onChanged: (v) => setState(() => _q = v)),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: items.length,
            itemBuilder: (_, i) => ListTile(
              leading: CircleAvatar(backgroundColor: PColors.blueTint, child: Icon(items[i].isMobileMoney ? Icons.phone_iphone_rounded : Icons.account_balance_rounded, color: PColors.blue, size: 18)),
              title: Text(items[i].name),
              onTap: () => Navigator.pop(context, items[i]),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── To any Base wallet ──────────────────────────────────────────────────────
class _ToWallet extends StatefulWidget {
  const _ToWallet({super.key});
  @override
  State<_ToWallet> createState() => _ToWalletState();
}

class _ToWalletState extends State<_ToWallet> {
  final _to = TextEditingController();
  final _amt = TextEditingController();

  @override
  void dispose() {
    _to.dispose();
    _amt.dispose();
    super.dispose();
  }

  double get _amount => double.tryParse(_amt.text) ?? 0;

  Future<void> _go() async {
    final s = context.read<AppState>();
    final to = _to.text.trim();
    final r = await runTrade<String>(
      context,
      'Sending USDC',
      (step) => s.sendUsdc(to, _amount, onStep: step),
      done: (_) => 'Sent ${money(_amount)} USDC.',
      hashes: (h) => [h],
    );
    if (r != null && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final validTo = AppState.isAddress(_to.text);
    final ready = validTo && _amount >= 0.01 && _amount <= (s.usdc ?? 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Send USDC to any wallet on Base', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      PCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _to,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Wallet address (0x…)',
              errorText: _to.text.isNotEmpty && !validTo ? 'Not a valid Base address' : null,
              suffixIcon: IconButton(
                tooltip: 'Paste',
                icon: const Icon(Icons.content_paste_rounded),
                onPressed: () async {
                  final d = await Clipboard.getData('text/plain');
                  if (d?.text != null) setState(() => _to.text = d!.text!.trim());
                },
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amt,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,6}(\.\d{0,2})?'))],
            style: display(30),
            decoration: InputDecoration(
              labelText: 'Amount in USDC',
              prefixText: '\$ ',
              suffixIcon: TextButton(
                onPressed: () => setState(() => _amt.text = (((s.usdc ?? 0) * 100).floor() / 100).toStringAsFixed(2)),
                child: const Text('Max'),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      const GuardianNote('Only send to a Base address that accepts USDC (e.g. Coinbase, Binance on Base, MetaMask on Base). Crypto sent to the wrong network can’t be recovered.', title: 'Check the network'),
      const SizedBox(height: 16),
      FilledButton.icon(onPressed: ready ? _go : null, icon: const Icon(Icons.north_east_rounded), label: Text(ready ? 'Send ${money(_amount)} USDC' : 'Send USDC')),
      const SizedBox(height: 8),
      const Text('Network fee on us.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: PColors.slate)),
    ]);
  }
}
