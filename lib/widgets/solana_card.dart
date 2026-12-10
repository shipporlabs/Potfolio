import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'brand.dart';
import 'hi.dart';
import 'stock_widgets.dart';

/// The Solana wallet on the Wallet screen: create it, see the address and balances, back up the key.
/// It receives SOL and USDC and shows balances. Sending and swapping on Solana come later.
class SolanaCard extends StatefulWidget {
  const SolanaCard({super.key});
  @override
  State<SolanaCard> createState() => _SolanaCardState();
}

class _SolanaCardState extends State<SolanaCard> {
  bool _busy = false;
  static const _purple = Color(0xFF9945FF);

  Future<void> _create() async {
    setState(() => _busy = true);
    await context.read<AppState>().createSolanaWallet();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _backup() async {
    final s = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Show your Solana private key?'),
        content: const Text('Anyone with this key can move everything in this wallet. Never share it or type it into a website. Write it down and keep it somewhere safe. Potfolio can’t recover it if this device is lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('I understand, show it')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final key = await s.solWallet.exportKey();
    if (!mounted || key == null) return;
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Solana private key', style: display(22)),
          const SizedBox(height: 12),
          SelectableText(key, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          const SizedBox(height: 16),
          const GuardianNote('Keep this offline. It works in Phantom and Solflare. Potfolio doesn’t keep a copy.', title: 'Important'),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final a = s.solAddress;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PCard(
        child: a == null
            ? Column(children: [
                Row(children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: _purple.withValues(alpha: 0.14), shape: BoxShape.circle), child: const Center(child: Text('S', style: TextStyle(color: _purple, fontWeight: FontWeight.w900, fontSize: 18)))),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Solana wallet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                ]),
                const SizedBox(height: 10),
                Text('Receive SOL and USDC on Solana. This is a separate wallet with its own key, made on this device. You back up the key yourself.', style: TextStyle(color: PColors.slate, height: 1.45)),
                const SizedBox(height: 14),
                FilledButton(onPressed: _busy ? null : _create, child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('Create Solana wallet')),
              ])
            : Column(children: [
                Row(children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: _purple.withValues(alpha: 0.14), shape: BoxShape.circle), child: const Center(child: Text('S', style: TextStyle(color: _purple, fontWeight: FontWeight.w900, fontSize: 18)))),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Solana wallet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                  IconButton(tooltip: 'Refresh', onPressed: s.refreshSolana, icon: HIcon(Hi.swap, size: 20)),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _bal('SOL', s.solSol == null ? '—' : s.solSol!.toStringAsFixed(4))),
                  const SizedBox(width: 10),
                  Expanded(child: _bal('USDC', s.solUsdc == null ? '—' : money(s.solUsdc!))),
                ]),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: PColors.line)),
                  child: QrImageView(data: a, size: 160, backgroundColor: Colors.white),
                ),
                const SizedBox(height: 10),
                SelectableText(a, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
                const SizedBox(height: 6),
                Text('Only send SOL and USDC on Solana to this address.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: PColors.slate)),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: a));
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Solana address copied')));
                      },
                      icon: HIcon(Hi.copy, size: 18),
                      label: const Text('Copy'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: OutlinedButton.icon(onPressed: _backup, icon: HIcon(Hi.shield, size: 18), label: const Text('Back up key'))),
                ]),
                const SizedBox(height: 8),
                Text('Sending and swapping on Solana aren’t available yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: PColors.slate)),
              ]),
      ),
    );
  }

  Widget _bal(String k, String v) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: PColors.mist, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(k, style: TextStyle(color: PColors.slate, fontSize: 12.5)), const SizedBox(height: 2), Text(v, style: display(20))]),
      );
}
