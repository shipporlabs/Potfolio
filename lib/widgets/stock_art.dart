import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Original 3D-style stock art, drawn in code, with its motion.
/// Animations stop when the device asks to reduce motion.

/// The banner on the Stocks screen: isometric bars that grow in, then breathe,
/// with a spinning coin and an arrow tracing the rise.
class StockHero extends StatefulWidget {
  const StockHero({super.key});
  @override
  State<StockHero> createState() => _StockHeroState();
}

class _StockHeroState extends State<StockHero> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return Container(
      height: 164,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0A1A3A), Color(0xFF0052FF)]),
      ),
      child: Row(children: [
        const Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: 20),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Own the companies you know', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.2)),
              SizedBox(height: 8),
              Text('Tokenized US stocks on Base. From \$1.', style: TextStyle(color: Color(0xFFC9D6F5), fontSize: 13)),
            ]),
          ),
        ),
        SizedBox(
          width: 158,
          height: 164,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([_intro, _loop]),
              builder: (_, __) => CustomPaint(painter: _BarsPainter(still ? 1 : _intro.value, still ? 0 : _loop.value)),
            ),
          ),
        ),
      ]),
    );
  }
}

class _BarsPainter extends CustomPainter {
  final double grow, t;
  _BarsPainter(this.grow, this.t);

  /// One isometric block standing on [base] (its front bottom corner).
  void _block(Canvas c, Offset base, double w, double h, Color color) {
    final d = w * 0.5;
    final left = Path()
      ..moveTo(base.dx, base.dy)
      ..lineTo(base.dx - w, base.dy - d)
      ..lineTo(base.dx - w, base.dy - d - h)
      ..lineTo(base.dx, base.dy - h)
      ..close();
    final right = Path()
      ..moveTo(base.dx, base.dy)
      ..lineTo(base.dx + w, base.dy - d)
      ..lineTo(base.dx + w, base.dy - d - h)
      ..lineTo(base.dx, base.dy - h)
      ..close();
    final top = Path()
      ..moveTo(base.dx, base.dy - h)
      ..lineTo(base.dx - w, base.dy - d - h)
      ..lineTo(base.dx, base.dy - 2 * d - h)
      ..lineTo(base.dx + w, base.dy - d - h)
      ..close();
    c.drawPath(left, Paint()..color = color);
    c.drawPath(right, Paint()..color = Color.lerp(color, Colors.black, 0.28)!);
    c.drawPath(top, Paint()..color = Color.lerp(color, Colors.white, 0.42)!);
  }

  @override
  void paint(Canvas canvas, Size s) {
    const heights = [30.0, 52.0, 76.0];
    const colors = [Color(0xFF7FA8FF), Color(0xFFFFC94A), Color(0xFF2FD39A)];
    final tips = <Offset>[];
    for (var i = 0; i < 3; i++) {
      final g = Curves.easeOutBack.transform(((grow - i * 0.18) / 0.64).clamp(0.0, 1.0));
      final h = heights[i] * g + math.sin((t + i * 0.22) * 2 * math.pi) * 3;
      final base = Offset(32.0 + i * 42, s.height - 16 - i * 2);
      canvas.drawOval(Rect.fromCenter(center: base.translate(0, 2), width: 44, height: 10), Paint()..color = Colors.black26);
      _block(canvas, base, 17, math.max(0, h), colors[i]);
      tips.add(base.translate(0, -math.max(0, h) - 30));
    }
    // arrow tracing the rise
    final line = Path()..moveTo(tips[0].dx, tips[0].dy);
    for (final p in tips.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final metric = line.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * Curves.easeInOut.transform(grow));
    canvas.drawPath(drawn, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = Colors.white);
    final end = metric.getTangentForOffset(metric.length * Curves.easeInOut.transform(grow))?.position ?? tips.first;
    canvas.drawCircle(end, 5 + math.sin(t * 4 * math.pi), Paint()..color = Colors.white);
    // spinning coin
    final ctr = Offset(34, 34 + math.sin(t * 2 * math.pi) * 5);
    final turn = math.cos(t * 2 * math.pi).abs().clamp(0.18, 1.0);
    final face = Rect.fromCenter(center: ctr, width: 34 * turn, height: 34);
    canvas.drawOval(face.translate(3, 3), Paint()..color = const Color(0xFFC98A12));
    canvas.drawOval(face, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFEBA8), Color(0xFFFFC23D)]).createShader(face));
    canvas.drawOval(face.deflate(5 * turn), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = Colors.white70);
  }

  @override
  bool shouldRepaint(covariant _BarsPainter old) => old.grow != grow || old.t != t;
}

/// Slides and fades a list item in, slightly later for each position.
class Entrance extends StatelessWidget {
  final int index;
  final Widget child;
  const Entrance({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final delay = math.min(index, 8) * 45;
    final total = 320 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: c)),
    );
  }
}

/// A floating 3D magnifier for empty and error states.
class EmptyArt extends StatefulWidget {
  const EmptyArt({super.key});
  @override
  State<EmptyArt> createState() => _EmptyArtState();
}

class _EmptyArtState extends State<EmptyArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return SizedBox(
      width: 120,
      height: 120,
      child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _LensPainter(still ? 0 : _c.value))),
    );
  }
}

class _LensPainter extends CustomPainter {
  final double t;
  _LensPainter(this.t);

  @override
  void paint(Canvas canvas, Size s) {
    final bob = math.sin(t * 2 * math.pi) * 6;
    canvas.drawOval(Rect.fromCenter(center: Offset(s.width / 2, s.height - 8), width: 64 - bob, height: 10), Paint()..color = PColors.ink.withValues(alpha: 0.08));
    final o = Offset(52, 48 + bob);
    final handle = Paint()..strokeWidth = 15..strokeCap = StrokeCap.round..color = const Color(0xFF0039B3);
    canvas.drawLine(o.translate(22, 22), o.translate(42, 42), handle);
    final lens = Rect.fromCircle(center: o, radius: 34);
    canvas.drawCircle(o, 30, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFFFFF), Color(0xFFCFE0FF)]).createShader(lens));
    canvas.drawCircle(o, 32, Paint()..style = PaintingStyle.stroke..strokeWidth = 9..color = PColors.blue);
    canvas.drawArc(Rect.fromCircle(center: o, radius: 21), math.pi * 1.05, math.pi * 0.45, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _LensPainter old) => old.t != t;
}
