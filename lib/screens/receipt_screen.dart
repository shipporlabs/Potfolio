import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/hi.dart';
import '../widgets/pill_button.dart';
import '../widgets/stock_widgets.dart';
import 'send_screen.dart';
import 'transfer_screen.dart';

/// Receipt for any activity item: send, gift, cash out, buy, sell or receive.
/// Also the place to turn USDC into cash (cash out).
class ReceiptScreen extends StatelessWidget {
  final ActivityItem item;
  const ReceiptScreen({super.key, required this.item});

  static Future<void> open(BuildContext context, ActivityItem item) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReceiptScreen(item: item)));

  bool get _failed => item.status == 'failed';
  bool get _pending => item.status == 'pending';

  String get _headline {
    if (_failed) return 'That didn’t go through.';
    return switch (item.kind) {
      'send' => _pending ? 'Sending…' : 'Sent.',
      'gift' => 'Gift sent.',
      'cashout' => _pending ? 'Cash-out started.' : 'Cashed out.',
      'buy' => 'Bought.',
      'sell' => 'Sold.',
      'receive' => 'Received.',
      _ => 'Done.',
    };
  }

  String get _sub {
    if (_failed) return 'Nothing was taken, apart from a tiny network fee.';
    if (_pending) return 'We’ll update this as soon as it lands.';
    return '${money(item.usd.abs())} · ${DateFormat('d MMM, h:mm a').format(item.at)}';
  }

  String get _party => switch (item.kind) {
        'send' || 'gift' => 'To',
        'receive' => 'From',
        'cashout' => 'To',
        _ => 'Asset',
      };

  String get _partyValue => item.kind == 'buy' || item.kind == 'sell' ? item.title.split(' ').skip(1).join(' ') : item.subtitle.replaceFirst('To ', '');

  String get _text {
    final b = StringBuffer('Potfolio receipt\n${item.title}\n${money(item.usd.abs())}');
    if (item.detail != null) b.write(' · ${item.detail}');
    b.write('\n${DateFormat('d MMM yyyy, h:mm a').format(item.at)}');
    if (item.hash != null) b.write('\n${AppConfig.explorer}/tx/${item.hash}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _failed ? PColors.loss : (_pending ? const Color(0xFFE0A100) : PColors.gain);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: HIcon(Hi.close), onPressed: () => Navigator.maybePop(context)),
        actions: [IconButton(icon: HIcon(Hi.share), onPressed: () => Share.share(_text)), const SizedBox(width: 6)],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
              Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.elasticOut,
                  builder: (_, t, child) => Transform.scale(scale: 0.4 + 0.6 * t, child: child),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withValues(alpha: 0.14)),
                    child: Center(
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: accent),
                        child: Center(child: _failed ? const Icon(Icons.close_rounded, color: Colors.white, size: 30) : (_pending ? const Icon(Icons.schedule_rounded, color: Colors.white, size: 28) : HIcon(Hi.tick, color: Colors.white, size: 30))),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(_headline, textAlign: TextAlign.center, style: display(28)),
              const SizedBox(height: 4),
              Text(_sub, textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(32), border: Border.all(color: PColors.line)),
                child: Column(children: [
                  Row(children: [
                    Text('potfolio receipt', style: TextStyle(color: PColors.blue, fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Text(item.id.length > 10 ? '${item.id.substring(0, 6)}…${item.id.substring(item.id.length - 4)}' : item.id, style: TextStyle(color: PColors.slate, fontSize: 12.5)),
                  ]),
                  const SizedBox(height: 12),
                  _Step(done: true, label: item.kind == 'receive' ? 'Left their wallet' : 'Left your wallet', time: item.at),
                  _Step(done: !_pending && !_failed, failed: _failed, last: true, label: _failed ? 'Didn’t land' : (item.kind == 'cashout' ? 'Sent to your bank' : (item.kind == 'receive' ? 'Landed in your wallet' : 'Landed')), time: _pending || _failed ? null : item.at),
                  const _Dash(),
                  _KV(_party, _partyValue),
                  _KV('Date', DateFormat('d MMM yyyy').format(item.at)),
                  _KV('Network', AppConfig.networkName),
                  _KV('Network fee', 'Paid by Potfolio'),
                  if (item.detail != null) _KV(item.kind == 'cashout' ? 'You receive' : 'Amount', item.detail!),
                  if (item.kind == 'gift' && item.ref != null && item.ref!.isNotEmpty) _KV('Note', item.ref!),
                  const _Dash(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      const Text('Total', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const Spacer(),
                      Text(money(item.usd.abs()), style: display(22)),
                    ]),
                  ),
                ]),
              ),
              if (item.kind != 'cashout' && item.kind != 'receive') ...[
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SendScreen(toBank: true))),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      Container(width: 42, height: 42, decoration: BoxDecoration(color: PColors.blue, borderRadius: BorderRadius.circular(14)), child: Center(child: HIcon(Hi.bank, color: Colors.white, size: 22))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Need cash?', style: TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('Cash out USDC to a bank or mobile money account.', style: TextStyle(fontSize: 12.5, color: PColors.slate)),
                        ]),
                      ),
                      Icon(Icons.chevron_right_rounded, color: PColors.slate),
                    ]),
                  ),
                ),
              ],
              if (item.kind == 'send' || item.kind == 'gift') ...[
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TransferScreen(gift: item.kind == 'gift'))),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: PColors.line)),
                    child: Row(children: [
                      HIcon(Hi.swap, size: 20, color: PColors.blue),
                      const SizedBox(width: 12),
                      Expanded(child: Text(item.kind == 'gift' ? 'Repeat this gift' : 'Repeat this payment', style: const TextStyle(fontWeight: FontWeight.w700))),
                      Icon(Icons.chevron_right_rounded, color: PColors.slate),
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              PillButton('Share receipt', style: PillStyle.outline, icon: Hi.share, onTap: () => Share.share(_text)),
              const SizedBox(height: 10),
              PillButton('Done', onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
              if (item.hash != null)
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse('${AppConfig.explorer}/tx/${item.hash}'), mode: LaunchMode.externalApplication),
                  icon: HIcon(Hi.link, size: 16, color: PColors.slate),
                  label: Text('View on Basescan', style: TextStyle(color: PColors.slate)),
                ),
              if (item.hash != null)
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: item.hash!));
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transaction hash copied')));
                  },
                  icon: HIcon(Hi.copy, size: 16, color: PColors.slate),
                  label: Text('Copy transaction hash', style: TextStyle(color: PColors.slate)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final bool done, failed, last;
  final String label;
  final DateTime? time;
  const _Step({required this.done, this.failed = false, this.last = false, required this.label, this.time});
  @override
  Widget build(BuildContext context) {
    final c = failed ? PColors.loss : (done ? PColors.blue : PColors.line);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: c), child: Icon(failed ? Icons.close_rounded : Icons.check_rounded, size: 14, color: Colors.white)),
          if (!last) Expanded(child: Container(width: 2, color: PColors.blue)),
        ]),
        const SizedBox(width: 12),
        Expanded(child: Padding(padding: EdgeInsets.only(bottom: last ? 0 : 16), child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)))),
        if (time != null) Text(DateFormat('HH:mm').format(time!), style: TextStyle(color: PColors.slate, fontSize: 12.5)),
      ]),
    );
  }
}

class _KV extends StatelessWidget {
  final String k, v;
  const _KV(this.k, this.v);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: TextStyle(color: PColors.slate)),
          const SizedBox(width: 16),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}

class _Dash extends StatelessWidget {
  const _Dash();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: LayoutBuilder(builder: (_, c) {
          final n = (c.maxWidth / 8).floor();
          return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (var i = 0; i < n; i++) Container(width: 4, height: 1.2, color: PColors.line)]);
        }),
      );
}
