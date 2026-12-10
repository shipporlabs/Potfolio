import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'hi.dart';

/// Original 3D-style illustrations, drawn in code so they stay sharp, tiny and on brand.
/// (They are not taken from any illustration pack.)

/// A glossy round icon: soft gradient, a highlight and a darker lower rim, like a small 3D button.
class Orb3D extends StatelessWidget {
  final dynamic icon;
  final Color color;
  final double size;
  const Orb3D({super.key, required this.icon, required this.color, this.size = 58});

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(color, Colors.white, 0.38)!;
    final dark = Color.lerp(color, const Color(0xFF0A1A3A), 0.28)!;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(center: const Alignment(-0.4, -0.5), radius: 1.05, colors: [light, color, dark], stops: const [0, 0.55, 1]),
          ),
        ),
        Positioned(
          top: size * 0.09,
          left: size * 0.2,
          child: Container(width: size * 0.34, height: size * 0.16, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.38), borderRadius: BorderRadius.circular(size))),
        ),
        HIcon(icon, color: Colors.white, size: size * 0.42),
      ]),
    );
  }
}

/// A stack of coins (silver, with a blue top coin carrying a P).
class CoinStack3D extends StatelessWidget {
  final double size;
  final int coins;
  const CoinStack3D({super.key, this.size = 160, this.coins = 4});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _CoinStackPainter(coins)));
}

class _CoinStackPainter extends CustomPainter {
  final int coins;
  _CoinStackPainter(this.coins);

  void _coin(Canvas c, Offset center, double rx, double ry, double thick, Color top, Color side, {String? mark}) {
    final sideR = Rect.fromCenter(center: center.translate(0, thick / 2), width: rx * 2, height: ry * 2 + thick);
    c.drawRRect(RRect.fromRectAndRadius(sideR, Radius.circular(ry)), Paint()..color = side);
    final topR = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);
    c.drawOval(topR, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(top, Colors.white, 0.45)!, top]).createShader(topR));
    c.drawOval(topR.deflate(rx * 0.16), Paint()..style = PaintingStyle.stroke..strokeWidth = rx * 0.05..color = Colors.white.withValues(alpha: 0.5));
    if (mark != null) {
      final tp = TextPainter(text: TextSpan(text: mark, style: TextStyle(color: Colors.white, fontSize: ry * 1.25, fontWeight: FontWeight.w900, height: 1)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    final rx = s.width * 0.36, ry = rx * 0.34, thick = s.height * 0.075;
    final cx = s.width / 2;
    // ground shadow
    canvas.drawOval(Rect.fromCenter(center: Offset(cx, s.height * 0.9), width: rx * 2.1, height: ry * 1.1), Paint()..color = PColors.ink.withValues(alpha: 0.07));
    final baseY = s.height * 0.78;
    for (var i = 0; i < coins; i++) {
      final y = baseY - i * (thick + 2);
      final last = i == coins - 1;
      _coin(canvas, Offset(cx + (i.isEven ? 0 : rx * 0.06), y), rx, ry, thick, last ? PColors.blue : const Color(0xFFD5DCEA), last ? const Color(0xFF0039B3) : const Color(0xFF9EA9C2), mark: last ? 'P' : null);
    }
  }

  @override
  bool shouldRepaint(covariant _CoinStackPainter old) => old.coins != coins;
}

/// The onboarding hero: one big tilted coin, two small ones and sparkles, gently floating.
class HeroCoins extends StatefulWidget {
  final double size;
  const HeroCoins({super.key, this.size = 300});
  @override
  State<HeroCoins> createState() => _HeroCoinsState();
}

class _HeroCoinsState extends State<HeroCoins> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _HeroPainter(reduce ? 0 : _c.value)),
      ),
    );
  }
}

class _HeroPainter extends CustomPainter {
  final double t;
  _HeroPainter(this.t);

  void _disc(Canvas c, Offset ctr, double r, double tilt, Color a, Color b, String? mark) {
    c.save();
    c.translate(ctr.dx, ctr.dy);
    c.rotate(tilt);
    // edge (thickness)
    final edge = Rect.fromCenter(center: Offset(0, r * 0.1), width: r * 2, height: r * 2);
    c.drawOval(edge, Paint()..color = Color.lerp(b, const Color(0xFF0A1A3A), 0.35)!);
    final face = Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 2);
    c.drawOval(face, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]).createShader(face));
    c.drawOval(face.deflate(r * 0.14), Paint()..style = PaintingStyle.stroke..strokeWidth = r * 0.05..color = Colors.white.withValues(alpha: 0.45));
    c.drawArc(face.deflate(r * 0.05), math.pi * 1.05, math.pi * 0.5, false, Paint()..style = PaintingStyle.stroke..strokeWidth = r * 0.08..strokeCap = StrokeCap.round..color = Colors.white.withValues(alpha: 0.55));
    if (mark != null) {
      final tp = TextPainter(text: TextSpan(text: mark, style: TextStyle(color: Colors.white, fontSize: r * 1.1, fontWeight: FontWeight.w900, height: 1)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    }
    c.restore();
  }

  void _spark(Canvas c, Offset o, double r, Color col) {
    final p = Path()
      ..moveTo(o.dx, o.dy - r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
      ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
      ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r);
    c.drawPath(p, Paint()..color = col);
  }

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    double bob(double phase, double amp) => math.sin((t + phase) * 2 * math.pi) * amp;
    // soft backdrop
    canvas.drawCircle(Offset(w * 0.5, w * 0.52), w * 0.42, Paint()..color = PColors.blue.withValues(alpha: 0.06));
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.5, w * 0.93), width: w * 0.5, height: w * 0.07), Paint()..color = PColors.ink.withValues(alpha: 0.07));
    _disc(canvas, Offset(w * 0.5, w * 0.5 + bob(0, 6)), w * 0.27, -0.28, const Color(0xFF6F9BFF), PColors.blue, 'P');
    _disc(canvas, Offset(w * 0.18, w * 0.7 + bob(0.35, 5)), w * 0.1, 0.4, const Color(0xFFFFE08A), const Color(0xFFFFC94A), null);
    _disc(canvas, Offset(w * 0.83, w * 0.28 + bob(0.7, 5)), w * 0.085, -0.5, const Color(0xFFF2F5FB), const Color(0xFFB9C3D9), null);
    _spark(canvas, Offset(w * 0.2, w * 0.24 + bob(0.2, 3)), w * 0.045, PColors.sky);
    _spark(canvas, Offset(w * 0.84, w * 0.64 + bob(0.6, 3)), w * 0.035, const Color(0xFFFFC94A));
    _spark(canvas, Offset(w * 0.62, w * 0.1 + bob(0.9, 3)), w * 0.028, PColors.blue.withValues(alpha: 0.6));
  }

  @override
  bool shouldRepaint(covariant _HeroPainter old) => old.t != t;
}
