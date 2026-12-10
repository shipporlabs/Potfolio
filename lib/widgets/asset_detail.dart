import 'package:flutter/material.dart';

import '../theme.dart';
import 'asset_ui.dart';
import 'hi.dart';

/// One detail layout for a stock, a coin or a football club: header, big price,
/// chart with range pills, your holding, a few facts, and pill actions at the bottom.
class AssetDetailView extends StatelessWidget {
  final Widget leading;
  final String title, subtitle, priceText;
  final String? priceNote;
  final double? change;
  final String changeLabel;
  final List<double> series;
  final String emptyChart;
  final List<String> ranges;
  final int rangeIndex;
  final ValueChanged<int>? onRange;
  final Widget? holding;
  final List<(String, String)> facts;
  final List<Widget> body;
  final List<Widget> actions;
  final bool watching;
  final VoidCallback? onWatch;
  final String? footnote;

  const AssetDetailView({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.priceText,
    this.priceNote,
    this.change,
    this.changeLabel = 'today',
    this.series = const [],
    this.emptyChart = 'No chart yet',
    this.ranges = const [],
    this.rangeIndex = 0,
    this.onRange,
    this.holding,
    this.facts = const [],
    this.body = const [],
    this.actions = const [],
    this.watching = false,
    this.onWatch,
    this.footnote,
  });

  @override
  Widget build(BuildContext context) {
    final up = (change ?? 0) >= 0;
    final col = change == null ? PColors.blue : (up ? PColors.gain : PColors.loss);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(children: [
                  RoundHi(Hi.back, onTap: () => Navigator.maybePop(context)),
                  Expanded(child: Center(child: Text(subtitle, style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w600)))),
                  onWatch == null
                      ? const SizedBox(width: 44)
                      : RoundHi(watching ? Hi.tickCircle : Hi.eye, onTap: onWatch, fg: watching ? PColors.blue : null),
                ]),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 24), children: [
                  Row(children: [
                    leading,
                    const SizedBox(width: 12),
                    Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: display(22, weight: FontWeight.w700))),
                  ]),
                  const SizedBox(height: 20),
                  Text(priceText, style: display(44)),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (change != null) ...[
                      ChangeChip(change),
                      const SizedBox(width: 4),
                      Text(changeLabel, style: TextStyle(color: PColors.slate, fontSize: 13)),
                    ],
                    if (priceNote != null) Padding(padding: EdgeInsets.only(left: change == null ? 0 : 10), child: Text(priceNote!, style: TextStyle(color: PColors.slate, fontSize: 13))),
                  ]),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 190,
                    child: series.length < 2
                        ? Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: PColors.line)),
                            child: Text(emptyChart, style: TextStyle(color: PColors.slate)),
                          )
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            child: PriceChart(key: ValueKey('${series.length}-${series.last}'), values: series, color: col),
                          ),
                  ),
                  if (ranges.isNotEmpty && onRange != null) ...[
                    const SizedBox(height: 14),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      for (var i = 0; i < ranges.length; i++)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onRange!(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(color: i == rangeIndex ? (PColors.dark ? Colors.white : PColors.ink) : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                            child: Text(ranges[i], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: i == rangeIndex ? (PColors.dark ? PColors.ink : Colors.white) : PColors.slate)),
                          ),
                        ),
                    ]),
                  ],
                  if (holding != null) ...[const SizedBox(height: 18), holding!],
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(22), border: Border.all(color: PColors.line)),
                      child: Column(children: [
                        for (final f in facts)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(children: [
                              Text(f.$1, style: TextStyle(color: PColors.slate)),
                              const SizedBox(width: 16),
                              Expanded(child: Text(f.$2, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
                            ]),
                          ),
                      ]),
                    ),
                  ],
                  ...body,
                  if (footnote != null) ...[
                    const SizedBox(height: 16),
                    Text(footnote!, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: PColors.slate, height: 1.4)),
                  ],
                ]),
              ),
              if (actions.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                  child: Row(children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: actions[i]),
                    ],
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Smooth area chart with a dot on the latest value and a drag read-out.
class PriceChart extends StatefulWidget {
  final List<double> values;
  final Color color;
  const PriceChart({super.key, required this.values, required this.color});
  @override
  State<PriceChart> createState() => _PriceChartState();
}

class _PriceChartState extends State<PriceChart> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();
  double? _touch;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, box) {
      void set(Offset p) => setState(() => _touch = (p.dx / box.maxWidth).clamp(0.0, 1.0));
      return GestureDetector(
        onPanStart: (d) => set(d.localPosition),
        onPanUpdate: (d) => set(d.localPosition),
        onPanEnd: (_) => setState(() => _touch = null),
        onTapUp: (_) => setState(() => _touch = null),
        child: AnimatedBuilder(
          animation: CurvedAnimation(parent: _c, curve: Curves.easeOutCubic),
          builder: (_, __) => CustomPaint(size: Size.infinite, painter: _ChartPainter(widget.values, widget.color, _c.value, _touch)),
        ),
      );
    });
  }
}

class _ChartPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  final double t;
  final double? touch;
  _ChartPainter(this.v, this.color, this.t, this.touch);

  @override
  void paint(Canvas canvas, Size size) {
    final lo = v.reduce((a, b) => a < b ? a : b), hi = v.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo) == 0 ? 1.0 : (hi - lo);
    const padY = 14.0;
    Offset pt(int i) => Offset(size.width * i / (v.length - 1), padY + (size.height - padY * 2) * (1 - (v[i] - lo) / span));
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < v.length; i++) {
      final a = pt(i - 1), b = pt(i), mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    final area = Path.from(path)..lineTo(size.width, size.height)..lineTo(0, size.height)..close();
    canvas.drawPath(area, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)]).createShader(Offset.zero & size));
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    canvas.restore();
    final idx = touch == null ? v.length - 1 : (touch! * (v.length - 1)).round().clamp(0, v.length - 1);
    final p = pt(idx);
    if (touch != null) {
      canvas.drawLine(Offset(p.dx, 0), Offset(p.dx, size.height), Paint()..color = color.withValues(alpha: 0.35)..strokeWidth = 1.2);
    }
    if (t > 0.98) {
      canvas.drawCircle(p, 9, Paint()..color = color.withValues(alpha: 0.18));
      canvas.drawCircle(p, 5, Paint()..color = color);
      canvas.drawCircle(p, 2.2, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => o.t != t || o.touch != touch || o.v != v || o.color != color;
}
