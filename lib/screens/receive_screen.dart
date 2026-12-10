import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../services/api.dart';
import '../services/solana_wallet.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/amount_pad.dart';
import '../widgets/asset_ui.dart';
import '../widgets/hi.dart';
import '../widgets/stock_widgets.dart';
import 'wallet_screen.dart';

/// What can be received: USDC on Base (Base wallet), and SOL or USDC on Solana (Solana wallet).
enum ReceiveAsset { usdcBase, usdcSolana, sol }

extension ReceiveAssetX on ReceiveAsset {
  String get title => switch (this) { ReceiveAsset.usdcBase => 'USDC', ReceiveAsset.usdcSolana => 'USDC', ReceiveAsset.sol => 'SOL' };
  String get network => switch (this) { ReceiveAsset.usdcBase => 'Base', ReceiveAsset.usdcSolana => 'Solana', ReceiveAsset.sol => 'Solana' };
  bool get live => true;
  bool get isSolana => this != ReceiveAsset.usdcBase;
  Color get color => switch (this) { ReceiveAsset.usdcBase => const Color(0xFF2775CA), ReceiveAsset.usdcSolana => const Color(0xFF2775CA), ReceiveAsset.sol => const Color(0xFF9945FF) };
}

/// "Request" screen: pick an asset, type an amount, add a note and share a request link or QR.
class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({super.key});
  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  ReceiveAsset _asset = ReceiveAsset.usdcBase;
  String _amt = '';
  final _note = TextEditingController();
  double? _solUsd;

  @override
  void initState() {
    super.initState();
    _loadSol();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadSol() async {
    if (!AppConfig.hasWorker) return;
    try {
      final j = await WorkerApi().get('/crypto/markets', query: {'ids': 'solana'});
      final c = ((j['coins'] as List?) ?? []).whereType<Map>().firstOrNull;
      final p = c?['price'];
      if (mounted && p is num) setState(() => _solUsd = p.toDouble());
    } catch (_) {}
  }

  double get _usd => double.tryParse(_amt) ?? 0;

  String get _approx {
    if (_asset == ReceiveAsset.sol) {
      final p = _solUsd;
      return p == null || p == 0 ? 'SOL price unavailable' : '${(_usd / p).toStringAsFixed(4)} SOL';
    }
    return '${_usd.toStringAsFixed(2)} USDC';
  }

  /// Payment request link: EIP-681 for Base USDC, Solana Pay for SOL and Solana USDC.
  String _link(String addr) {
    final amt = _usd;
    switch (_asset) {
      case ReceiveAsset.usdcBase:
        final chain = AppConfig.isMainnet ? 8453 : 84532;
        final base = 'ethereum:${AppConfig.usdc}@$chain/transfer?address=$addr';
        return amt > 0 ? '$base&uint256=${BigInt.from((amt * 1e6).round())}' : base;
      case ReceiveAsset.usdcSolana:
        return 'solana:$addr?${amt > 0 ? 'amount=${amt.toStringAsFixed(6)}&' : ''}spl-token=${SolanaWallet.usdcMint}';
      case ReceiveAsset.sol:
        final p = _solUsd;
        final sol = (p != null && p > 0 && amt > 0) ? (amt / p) : 0.0;
        return sol > 0 ? 'solana:$addr?amount=${sol.toStringAsFixed(6)}' : 'solana:$addr';
    }
  }

  void _create() {
    final st = context.read<AppState>();
    final addr = _asset.isSolana ? st.solAddress : st.address;
    if (addr == null) return;
    final link = _link(addr);
    HapticFeedback.mediumImpact();
    final note = _note.text.trim();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => _LinkSheet(link: link, amount: _usd, note: note, address: addr, asset: _asset),
    );
  }

  void _pickAsset() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 8), child: Align(alignment: Alignment.centerLeft, child: Text('Choose what to receive', style: display(20)))),
          for (final a in ReceiveAsset.values)
            ListTile(
              leading: CircleAvatar(backgroundColor: a.color, child: Text(a.title[0], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              title: Text('${a.title} on ${a.network}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(a.isSolana ? 'Solana wallet' : 'Base wallet'),
              trailing: a == _asset ? const Icon(Icons.check_rounded, color: PColors.blue) : null,
              onTap: () {
                setState(() => _asset = a);
                Navigator.pop(c);
              },
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppState>();
    final addr = _asset.isSolana ? st.solAddress : st.address;
    final canCreate = addr != null;
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0B),
      body: Stack(children: [
        // soft blue glow, top
        Positioned(
          top: -140,
          left: -60,
          right: -60,
          child: Container(
            height: 420,
            decoration: const BoxDecoration(
              gradient: RadialGradient(radius: 0.75, colors: [Color(0xFF3A5FB8), Color(0x000A0A0B)]),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(children: [
                    RoundHi(Hi.back, onTap: () => Navigator.maybePop(context), bg: const Color(0xFF1B1B1E), fg: Colors.white, size: 42),
                    const Spacer(),
                    GestureDetector(
                      onTap: _pickAsset,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                        decoration: BoxDecoration(color: const Color(0xFF1B1B1E), borderRadius: BorderRadius.circular(30)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          CircleAvatar(radius: 14, backgroundColor: _asset.color, child: Text(_asset.title[0], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
                          const SizedBox(width: 8),
                          Text('Request ${_asset.title}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 4),
                          Text('· ${_asset.network}', style: const TextStyle(color: Color(0xFF8E94A3), fontWeight: FontWeight.w500)),
                          const SizedBox(width: 4),
                          const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 18),
                        ]),
                      ),
                    ),
                    const Spacer(),
                    RoundHi(Hi.wallet, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen())), bg: const Color(0xFF1B1B1E), fg: Colors.white, size: 42),
                  ]),
                ),
                const Spacer(),
                Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 120),
                    transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
                    child: Text('\$${_amt.isEmpty ? '0' : _amt}', key: ValueKey(_amt), style: TextStyle(color: _amt.isEmpty ? const Color(0xFF5B6070) : Colors.white, fontSize: 64, fontWeight: FontWeight.w500, letterSpacing: -2)),
                  ),
                  const BlinkCursor(color: Color(0xFF6C8CFF), height: 56),
                ]),
                const SizedBox(height: 4),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_approx, style: const TextStyle(color: Color(0xFF9096A5), fontSize: 15)),
                  const SizedBox(width: 6),
                  const Icon(Icons.swap_horiz_rounded, size: 16, color: Color(0xFF9096A5)),
                ]),
                const Spacer(),
                if (addr == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: GestureDetector(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen())),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: const Color(0xFF1B1B1E), borderRadius: BorderRadius.circular(16)),
                        child: Row(children: [
                          const Icon(Icons.account_balance_wallet_outlined, color: Color(0xFF9096A5), size: 20),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_asset.isSolana ? 'Create your Solana wallet first. Tap to set it up.' : 'Create your wallet first. Tap to set it up.', style: const TextStyle(color: Color(0xFFC3C7D2), fontSize: 13.5))),
                        ]),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: const Color(0xFF1B1B1E), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      HIcon(Hi.note, color: const Color(0xFF9096A5), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _note,
                          maxLength: 60,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(border: InputBorder.none, counterText: '', hintText: 'Add a note, like “Dinner on Friday”', hintStyle: TextStyle(color: Color(0xFF7D8393))),
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: AmountPad(color: Colors.white, height: 52, onKey: (k) => setState(() => _amt = applyAmountKey(_amt, k)))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
                  child: SizedBox(
                    height: 56,
                    width: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: canCreate ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF4F6FA), Color(0xFFC9D0DC)]) : null,
                        color: canCreate ? null : const Color(0xFF26262A),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(28),
                        onTap: canCreate ? _create : null,
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          HIcon(Hi.link, size: 20, color: canCreate ? PColors.ink : const Color(0xFF6A6F7D)),
                          const SizedBox(width: 8),
                          Text('Create request link', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: canCreate ? PColors.ink : const Color(0xFF6A6F7D))),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _LinkSheet extends StatelessWidget {
  final String link, address, note;
  final double amount;
  final ReceiveAsset asset;
  const _LinkSheet({required this.link, required this.address, required this.note, required this.amount, required this.asset});

  @override
  Widget build(BuildContext context) {
    final what = '${asset.title} on ${asset.network}';
    final label = amount > 0 ? 'Request for ${money(amount)} of $what' : 'Receive $what';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: display(20), textAlign: TextAlign.center),
          if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('“$note”', style: TextStyle(color: PColors.slate))),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: PColors.line)),
            child: QrImageView(data: link, size: 200, backgroundColor: Colors.white),
          ),
          const SizedBox(height: 12),
          SelectableText(address, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
          const SizedBox(height: 6),
          Text('Only send ${asset.title} on ${asset.network} to this address. Other networks and tokens can be lost.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: PColors.slate)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request link copied')));
                },
                icon: HIcon(Hi.copy, size: 18),
                label: const Text('Copy'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => Share.share('${note.isEmpty ? 'Payment request' : note}\n$label\n$link'),
                icon: HIcon(Hi.share, size: 18, color: Colors.white),
                label: const Text('Share'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
