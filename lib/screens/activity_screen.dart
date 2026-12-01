import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/stock_widgets.dart';

/// Everything that moved: buys, sells, sends and cash outs, grouped by day.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String _filter = 'all';

  static const _filters = [('all', 'All'), ('buy', 'Bought'), ('sell', 'Sold'), ('send', 'Sent'), ('cashout', 'Cashed out')];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AppState>().refreshCashouts());
  }

  String _day(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    if (that == today) return 'Today';
    if (that == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('MMM d, yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final items = s.activity.where((a) => _filter == 'all' || a.kind == _filter).toList()..sort((a, b) => b.at.compareTo(a.at));
    final groups = <String, List<ActivityItem>>{};
    for (final a in items) {
      groups.putIfAbsent(_day(a.at), () => []).add(a);
    }
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await s.refreshCashouts();
            await s.refreshBalances();
          },
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 110), children: [
            Text('Activity', style: display(30)),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in _filters) ...[
                  ChoiceChip(
                    label: Text(f.$2),
                    selected: _filter == f.$1,
                    showCheckmark: false,
                    selectedColor: PColors.ink,
                    labelStyle: TextStyle(color: _filter == f.$1 ? Colors.white : PColors.navy, fontWeight: FontWeight.w600),
                    onSelected: (_) => setState(() => _filter = f.$1),
                  ),
                  const SizedBox(width: 8),
                ],
              ]),
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Column(children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: PColors.blueTint, shape: BoxShape.circle),
                    child: const Icon(Icons.receipt_long_rounded, color: PColors.blue, size: 32),
                  ),
                  const SizedBox(height: 14),
                  Text('Nothing here yet', style: display(20, weight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('Buys, sells, sends and cash outs will show up here.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
                ]),
              ),
            for (final g in groups.entries) ...[
              Padding(padding: const EdgeInsets.fromLTRB(2, 18, 0, 6), child: Text(g.key, style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600))),
              for (final a in g.value) _Row(a: a),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final ActivityItem a;
  const _Row({required this.a});

  (IconData, Color) get _icon => switch (a.kind) {
        'buy' => (Icons.south_west_rounded, PColors.blue),
        'sell' => (Icons.north_east_rounded, PColors.clay),
        'cashout' => (Icons.account_balance_rounded, PColors.navy),
        'receive' => (Icons.south_west_rounded, PColors.gain),
        _ => (Icons.north_east_rounded, PColors.navy),
      };

  @override
  Widget build(BuildContext context) {
    final ic = _icon;
    final pos = a.usd >= 0;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: a.hash == null ? null : () => launchUrl(Uri.parse('${AppConfig.explorer}/tx/${a.hash}'), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(radius: 21, backgroundColor: ic.$2.withValues(alpha: 0.1), child: Icon(ic.$1, color: ic.$2, size: 20)),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(color: PColors.blue, borderRadius: BorderRadius.circular(5), border: Border.all(color: Colors.white, width: 2)),
              ),
            ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 2),
              Text('${a.subtitle} · ${DateFormat('h:mm a').format(a.at)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: PColors.slate)),
              if (a.status != 'done')
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(children: [
                    Icon(a.status == 'pending' ? Icons.schedule_rounded : Icons.error_outline_rounded, size: 13, color: a.status == 'pending' ? const Color(0xFFE0A100) : PColors.loss),
                    const SizedBox(width: 4),
                    Text(a.status == 'pending' ? 'Pending' : 'Failed', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: a.status == 'pending' ? const Color(0xFFE0A100) : PColors.loss)),
                  ]),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${pos ? '+' : '-'}${money(a.usd.abs())}', style: TextStyle(fontWeight: FontWeight.w800, color: pos ? PColors.gain : PColors.navy)),
            if (a.detail != null) Text(a.detail!, style: TextStyle(fontSize: 12, color: PColors.slate)),
          ]),
        ]),
      ),
    );
  }
}
