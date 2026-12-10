import 'package:flutter/material.dart';

/// Base: a blue disc with the white open ring. Drawn in code at any size.
class BaseLogo extends StatelessWidget {
  final double size;
  const BaseLogo({super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _BasePainter()));
}

class _BasePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = s.width / 2;
    canvas.drawCircle(Offset(r, r), r, Paint()..color = const Color(0xFF0052FF));
    final c = Offset(r, r);
    final white = Paint()..color = Colors.white;
    canvas.drawCircle(c, r * 0.62, white);
    // the notch on the right-hand side
    canvas.drawRect(Rect.fromLTWH(r, r - r * 0.17, r * 0.7, r * 0.34), Paint()..color = const Color(0xFF0052FF));
  }

  @override
  bool shouldRepaint(_BasePainter o) => false;
}

/// Solana: three slanted bars with the purple-to-green gradient.
class SolanaLogo extends StatelessWidget {
  final double size;
  final bool onDark;
  const SolanaLogo({super.key, this.size = 28, this.onDark = false});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size * 0.78, child: CustomPaint(painter: _SolPainter()));
}

class _SolPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final shader = const LinearGradient(colors: [Color(0xFF9945FF), Color(0xFF14F195)], begin: Alignment.topRight, end: Alignment.bottomLeft).createShader(Offset.zero & s);
    final p = Paint()..shader = shader;
    final bh = h * 0.24, gap = h * 0.14, sk = w * 0.16;
    for (var i = 0; i < 3; i++) {
      final y = i * (bh + gap);
      final path = Path();
      if (i == 1) {
        path.moveTo(0, y + bh);
        path.lineTo(sk, y);
        path.lineTo(w, y);
        path.lineTo(w - sk, y + bh);
      } else {
        path.moveTo(sk, y + bh);
        path.lineTo(0, y);
        path.lineTo(w - sk, y);
        path.lineTo(w, y + bh);
      }
      path.close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_SolPainter o) => false;
}

/// A round chip holding a chain logo, for lists and pickers.
class ChainBadge extends StatelessWidget {
  final bool solana;
  final double size;
  const ChainBadge({super.key, required this.solana, this.size = 44});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: solana ? const Color(0xFF0B0B14) : Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE3E8F2))),
        child: Center(child: solana ? SolanaLogo(size: size * 0.5) : BaseLogo(size: size * 0.62)),
      );
}
