import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api.dart';
import '../services/coincircuit_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/amount_pad.dart';
import '../widgets/asset_ui.dart';
import '../widgets/brand.dart';
import '../widgets/hi.dart';
import '../widgets/pill_button.dart';
import '../widgets/stock_widgets.dart';

/// "Ask someone to pay": creates a CoinCircuit payment link for an amount. Send it to anyone and they pay it.
class PayLinkScreen extends StatefulWidget {
  const PayLinkScreen({super.key});
  @override
  State<PayLinkScreen> createState() => _PayLinkScreenState();
}

class _PayLinkScreenState extends State<PayLinkScreen> {
  final _cc = CoinCircuitService(WorkerApi());
  final _note = TextEditingController();
  String _amt = '';
  bool _busy = false;
  String? _error, _url;

  double get _usd => double.tryParse(_amt) ?? 0;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_usd < 1) {
      setState(() => _error = 'Enter at least \$1.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await context.read<AppState>().auth.idToken();
      final r = await _cc.payLink(_usd, _note.text.trim(), token);
      HapticFeedback.mediumImpact();
      if (mounted) setState(() => _url = r.url);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'Could not create the link. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  String get _message {
    final n = _note.text.trim();
    return '${n.isEmpty ? 'Please pay me' : n}: ${money(_usd)}\n$_url';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PColors.mist,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: AnimatedSwitcher(duration: const Duration(milliseconds: 260), child: _url == null ? _form() : _done()),
          ),
        ),
      ),
    );
  }

  Widget _form() {
    return Column(key: const ValueKey('form'), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Row(children: [RoundHi(Hi.back, onTap: () => Navigator.maybePop(context)), const Spacer(), Tag('Powered by CoinCircuit', bg: PColors.blueTint, fg: PColors.blue)]),
      ),
      const Spacer(),
      Text('Ask someone to pay', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text('\$${_amt.isEmpty ? '0' : _amt}', style: display(68, color: _amt.isEmpty ? PColors.line : PColors.ink)),
      if (_error != null) Padding(padding: const EdgeInsets.fromLTRB(28, 8, 28, 0), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: PColors.loss, fontWeight: FontWeight.w600))),
      const Spacer(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            HIcon(Hi.note, color: PColors.slate, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _note,
                maxLength: 60,
                decoration: InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, counterText: '', hintText: 'What is it for? Like “Rent top-up”', hintStyle: TextStyle(color: PColors.slate)),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: AmountPad(color: PColors.ink, height: 52, onKey: (k) => setState(() => _amt = applyAmountKey(_amt, k)))),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
        child: PillButton(_busy ? 'Creating link…' : 'Create payment link', icon: Hi.link, onTap: _busy ? null : _create),
      ),
    ]);
  }

  Widget _done() {
    return ListView(key: const ValueKey('done'), padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
      Row(children: [RoundHi(Hi.back, onTap: () => setState(() => _url = null)), const Spacer()]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28)),
        child: Column(children: [
          Container(width: 52, height: 52, decoration: BoxDecoration(color: PColors.blueTint, shape: BoxShape.circle), child: Center(child: HIcon(Hi.tickCircle, color: PColors.blue, size: 26))),
          const SizedBox(height: 14),
          Text('Your link is ready', style: display(24)),
          const SizedBox(height: 4),
          Text('Send it to anyone. When they pay ${money(_usd)}, it is credited to you.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate, height: 1.4)),
          const SizedBox(height: 18),
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: PColors.line)), child: QrImageView(data: _url!, size: 170, backgroundColor: Colors.white)),
          const SizedBox(height: 14),
          SelectableText(_url!, textAlign: TextAlign.center, style: TextStyle(color: PColors.blue, fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      ),
      const SizedBox(height: 16),
      PillButton('Share link', icon: Hi.share, onTap: () => Share.share(_message)),
      const SizedBox(height: 10),
      PillButton('Copy link', style: PillStyle.outline, icon: Hi.copy, onTap: () async {
        await Clipboard.setData(ClipboardData(text: _url!));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied')));
      }),
      const SizedBox(height: 14),
      Text('Payments made through the link first land in Potfolio\'s CoinCircuit balance, so they can take a little while to show in your wallet.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate, fontSize: 12.5, height: 1.45)),
    ]);
  }
}
