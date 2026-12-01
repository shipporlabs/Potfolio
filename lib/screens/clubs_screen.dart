import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api.dart';
import '../services/clubs_service.dart';
import '../theme.dart';

final _fmt = NumberFormat('#,##0.0');

/// Football club valuations (read-only). A value is a score that moves with results and
/// player ratings, not a share price. Trading clubs is not available in Potfolio.
class ClubsScreen extends StatefulWidget {
  final ClubsService service;
  const ClubsScreen({super.key, required this.service});
  @override
  State<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends State<ClubsScreen> {
  late Future<List<Club>> _f = widget.service.list();
  String _q = '', _league = 'All';
  bool _movers = false;

  Future<void> _reload() async {
    setState(() => _f = widget.service.list(refresh: true));
    await _f.catchError((_) => <Club>[]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Football clubs')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: FutureBuilder<List<Club>>(
              future: _f,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                if (snap.hasError) {
                  final msg = snap.error is ApiException ? (snap.error as ApiException).message : 'Club values are unavailable right now.';
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.sports_soccer_rounded, size: 40, color: PColors.slate),
                        const SizedBox(height: 12),
                        Text(msg, textAlign: TextAlign.center, style: TextStyle(color: PColors.slate)),
                        const SizedBox(height: 16),
                        FilledButton(onPressed: _reload, child: const Text('Try again')),
                      ]),
                    ),
                  );
                }
                final all = snap.data ?? const <Club>[];
                final leagues = ['All', ...{for (final c in all) c.league}.where((l) => l.isNotEmpty)];
                var list = all.where((c) => (_league == 'All' || c.league == _league) && (_q.isEmpty || c.name.toLowerCase().contains(_q) || c.code.toLowerCase().contains(_q))).toList();
                list.sort(_movers ? (a, b) => b.change24h.abs().compareTo(a.change24h.abs()) : (a, b) => b.value.compareTo(a.value));
                return RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
                    Text('Live club valuations', style: display(26)),
                    const SizedBox(height: 6),
                    Text('A score that moves with results, goals and player ratings. It is not a share price, and you can’t buy it here.', style: TextStyle(color: PColors.slate, height: 1.35)),
                    const SizedBox(height: 14),
                    TextField(
                      onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search Arsenal, Barcelona, MCI…'),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 40,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final l in leagues)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(label: Text(l), selected: _league == l, onSelected: (_) => setState(() => _league = l)),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Text('${list.length} clubs', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600, fontSize: 13)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => setState(() => _movers = !_movers),
                        icon: const Icon(Icons.swap_vert_rounded, size: 18),
                        label: Text(_movers ? 'Biggest movers' : 'Highest value'),
                      ),
                    ]),
                    for (final c in list) _ClubRow(club: c, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClubDetailScreen(club: c, service: widget.service)))),
                  ]),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final Club club;
  final double size;
  const _Badge(this.club, {this.size = 46});
  @override
  Widget build(BuildContext context) {
    final lum = club.color.computeLuminance();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: club.color, shape: BoxShape.circle),
      child: Text(club.code, style: TextStyle(color: lum > 0.55 ? Colors.black87 : Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.27)),
    );
  }
}

class _Change extends StatelessWidget {
  final double pct;
  const _Change(this.pct);
  @override
  Widget build(BuildContext context) {
    final up = pct >= 0;
    final c = up ? PColors.gain : PColors.loss;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(99)),
      child: Text('${up ? '+' : ''}${pct.toStringAsFixed(1)}%', style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12.5)),
    );
  }
}

class _ClubRow extends StatelessWidget {
  final Club club;
  final VoidCallback onTap;
  const _ClubRow({required this.club, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          _Badge(club),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(club.short, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              Text(club.league, style: TextStyle(color: PColors.slate, fontSize: 12.5)),
            ]),
          ),
          SizedBox(width: 70, height: 28, child: CustomPaint(painter: _SparkPainter(club.spark, club.change24h >= 0 ? PColors.gain : PColors.loss))),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_fmt.format(club.value), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 3),
            _Change(club.change24h),
          ]),
        ]),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  final bool fill;
  _SparkPainter(this.v, this.color, {this.fill = false});
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final lo = v.reduce((a, b) => a < b ? a : b), hi = v.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo) == 0 ? 1.0 : (hi - lo);
    final pad = fill ? 6.0 : 2.0;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = size.width * i / (v.length - 1);
      final y = pad + (size.height - pad * 2) * (1 - (v[i] - lo) / span);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    if (fill) {
      final area = Path.from(path)..lineTo(size.width, size.height)..lineTo(0, size.height)..close();
      canvas.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withOpacity(0.25), color.withOpacity(0)]).createShader(Offset.zero & size));
    }
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = fill ? 3 : 2..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.v != v || o.color != color;
}

class ClubDetailScreen extends StatefulWidget {
  final Club club;
  final ClubsService service;
  const ClubDetailScreen({super.key, required this.club, required this.service});
  @override
  State<ClubDetailScreen> createState() => _ClubDetailScreenState();
}

class _ClubDetailScreenState extends State<ClubDetailScreen> {
  bool _week = true;
  late Future<List<ClubPlayer>> _players = widget.service.players(widget.club.id);

  @override
  Widget build(BuildContext context) {
    final c = widget.club;
    final series = (_week && c.spark7d.length >= 2) ? c.spark7d : c.spark;
    final change = series.length >= 2 && series.first != 0 ? (series.last - series.first) / series.first * 100 : c.change24h;
    final col = change >= 0 ? PColors.gain : PColors.loss;
    return Scaffold(
      appBar: AppBar(title: Text(c.short)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
              Row(children: [
                _Badge(c, size: 56),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: display(24)),
                  Text(c.league, style: TextStyle(color: PColors.slate)),
                ])),
              ]),
              const SizedBox(height: 18),
              Text('Valuation', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600)),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_fmt.format(c.value), style: display(44)),
                const SizedBox(width: 10),
                Padding(padding: const EdgeInsets.only(bottom: 8), child: _Change(change)),
              ]),
              const SizedBox(height: 14),
              Container(
                height: 200,
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: PColors.line)),
                child: series.length < 2 ? Center(child: Text('Not enough history yet', style: TextStyle(color: PColors.slate))) : CustomPaint(size: Size.infinite, painter: _SparkPainter(series, col, fill: true)),
              ),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                ChoiceChip(label: const Text('24 hours'), selected: !_week, onSelected: (_) => setState(() => _week = false)),
                const SizedBox(width: 8),
                ChoiceChip(label: const Text('7 days'), selected: _week, onSelected: (_) => setState(() => _week = true)),
              ]),
              const SizedBox(height: 22),
              Text('Top players', style: display(19, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('Ratings out of 100, compared within each position.', style: TextStyle(color: PColors.slate, fontSize: 13)),
              const SizedBox(height: 8),
              FutureBuilder<List<ClubPlayer>>(
                future: _players,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                  if (snap.hasError || (snap.data ?? []).isEmpty) return Padding(padding: const EdgeInsets.all(16), child: Text('Player ratings aren’t available right now.', style: TextStyle(color: PColors.slate)));
                  return Column(children: [
                    for (final p in snap.data!.take(10))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Container(width: 44, padding: const EdgeInsets.symmetric(vertical: 4), alignment: Alignment.center, decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(8)), child: Text(p.position, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: PColors.blue))),
                          const SizedBox(width: 12),
                          Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5))),
                          Text(p.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ]),
                      ),
                  ]);
                },
              ),
              const SizedBox(height: 20),
              Text('Valuations come from Mirai and update every few seconds. They are for information only, not investment advice.', style: TextStyle(color: PColors.slate, fontSize: 12.5, height: 1.4)),
            ]),
          ),
        ),
      ),
    );
  }
}
