import 'package:flutter/material.dart';

import '../services/clubs_service.dart';
import '../theme.dart';
import 'hi.dart';
import 'stock_widgets.dart';

/// One look for every asset class: stocks, crypto and football clubs share the same
/// row, the same round icon, the same price and the same change chip.

/// Triangle + percent, green up and red down.
class ChangeChip extends StatelessWidget {
  final double? pctValue;
  final String? fallback;
  const ChangeChip(this.pctValue, {super.key, this.fallback});

  @override
  Widget build(BuildContext context) {
    final v = pctValue;
    if (v == null) {
      return Text(fallback ?? '', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: PColors.slate));
    }
    final up = v >= 0;
    final c = up ? PColors.gain : PColors.loss;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded, color: c, size: 22),
      Text('${v.abs().toStringAsFixed(2)}%', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c)),
    ]);
  }
}

/// Round crypto icon (CoinGecko image) with a letter fallback.
class CoinIcon extends StatelessWidget {
  final String url, symbol;
  final double size;
  const CoinIcon({super.key, required this.url, required this.symbol, this.size = 44});
  @override
  Widget build(BuildContext context) => StockLogo(url: url, fallback: symbol, size: size);
}

/// A club badge. Shows the real badge when the Worker has one (TheSportsDB), and otherwise a crest we
/// draw in the club's colour with its code.
class ClubCrest extends StatelessWidget {
  final Club club;
  final double size;
  const ClubCrest(this.club, {super.key, this.size = 44});

  Widget _drawn() {
    final dark = ThemeData.estimateBrightnessForColor(club.color) == Brightness.dark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: club.color,
        borderRadius: BorderRadius.only(topLeft: Radius.circular(size * 0.22), topRight: Radius.circular(size * 0.22), bottomLeft: Radius.circular(size * 0.5), bottomRight: Radius.circular(size * 0.5)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 2),
      ),
      child: Text(club.code.isEmpty ? club.short.substring(0, club.short.length.clamp(0, 3)).toUpperCase() : club.code.toUpperCase(),
          style: TextStyle(color: dark ? Colors.white : PColors.ink, fontWeight: FontWeight.w900, fontSize: size * 0.28, letterSpacing: 0.2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ClubMedia>(
      future: ClubMedia.of(club.name),
      builder: (context, snap) {
        final url = snap.data?.badge;
        if (url == null) return _drawn();
        return Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.1),
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: PColors.line)),
          child: Image.network(url, fit: BoxFit.contain, cacheWidth: (size * 3).round(), gaplessPlayback: true, errorBuilder: (_, __, ___) => _drawn()),
        );
      },
    );
  }
}

/// Player avatar: initials on the club colour. Player photos are not used.
class PlayerAvatar extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  final String? photoUrl;
  const PlayerAvatar({super.key, required this.name, required this.color, this.size = 44, this.photoUrl});
  @override
  Widget build(BuildContext context) {
    final initials = _initials(context);
    final u = photoUrl;
    if (u == null) return initials;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: ColoredBox(
          color: color.withValues(alpha: 0.25),
          child: Image.network(u, fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: (size * 3).round(), gaplessPlayback: true, errorBuilder: (_, __, ___) => initials),
        ),
      ),
    );
  }

  Widget _initials(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    final ini = parts.isEmpty ? '?' : (parts.length == 1 ? parts.first[0] : '${parts.first[0]}${parts.last[0]}').toUpperCase();
    final dark = ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.9)),
      child: Text(ini, style: TextStyle(color: dark ? Colors.white : PColors.ink, fontWeight: FontWeight.w800, fontSize: size * 0.34)),
    );
  }
}

/// The shared row. [leading] is a StockLogo, CoinIcon, ClubCrest or PlayerAvatar.
class AssetRow extends StatelessWidget {
  final Widget leading;
  final String title, subtitle;
  final String? price;
  final double? change;
  final String? changeFallback;
  final Widget? trailingExtra;
  final VoidCallback? onTap;
  const AssetRow({super.key, required this.leading, required this.title, required this.subtitle, this.price, this.change, this.changeFallback, this.trailingExtra, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: PColors.slate, fontWeight: FontWeight.w500)),
            ]),
          ),
          if (trailingExtra != null) ...[trailingExtra!, const SizedBox(width: 10)],
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (price != null) Text(price!, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
            ChangeChip(change, fallback: changeFallback),
          ]),
        ]),
      ),
    );
  }
}

/// Section header: title on the left, "See all" on the right.
class SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;
  const SectionHeader(this.title, {super.key, this.onSeeAll});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
        child: Row(children: [
          Expanded(child: Text(title, style: display(18, weight: FontWeight.w700))),
          if (onSeeAll != null) GestureDetector(onTap: onSeeAll, child: Text('See all', style: TextStyle(color: PColors.blue, fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Round tinted icon button used for header actions.
class RoundHi extends StatelessWidget {
  final dynamic icon;
  final VoidCallback? onTap;
  final Color? bg, fg;
  final double size;
  const RoundHi(this.icon, {super.key, this.onTap, this.bg, this.fg, this.size = 44});
  @override
  Widget build(BuildContext context) => Material(
        color: bg ?? PColors.surface,
        shape: CircleBorder(side: BorderSide(color: bg == null ? PColors.line : Colors.transparent)),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: size, height: size, child: Center(child: HIcon(icon, size: size * 0.46, color: fg ?? PColors.navy)))),
      );
}

/// Tiny line chart for rows.
class MiniSpark extends StatelessWidget {
  final List<double> values;
  final Color color;
  final double width, height;
  const MiniSpark(this.values, {super.key, required this.color, this.width = 64, this.height = 26});
  @override
  Widget build(BuildContext context) => SizedBox(width: width, height: height, child: CustomPaint(painter: _MiniSparkPainter(values, color)));
}

class _MiniSparkPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  _MiniSparkPainter(this.v, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    // Thin the series so long sparklines stay cheap to draw.
    final step = (v.length / 40).ceil().clamp(1, 1000);
    final pts = [for (var i = 0; i < v.length; i += step) v[i]];
    var lo = pts.first, hi = pts.first;
    for (final x in pts) {
      if (x < lo) lo = x;
      if (x > hi) hi = x;
    }
    final span = hi - lo == 0 ? 1.0 : hi - lo;
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final x = size.width * i / (pts.length - 1);
      final y = 2 + (size.height - 4) * (1 - (pts[i] - lo) / span);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_MiniSparkPainter o) => o.v != v || o.color != color;
}
