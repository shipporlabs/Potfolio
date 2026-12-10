import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'hi.dart';

/// Brand sun yellow, used for the slide-to-send control and other "go" moments.
const kSun = Color(0xFFFFC94A);

enum PillStyle { ink, blue, sun, outline, soft }

/// The one button shape used across the app: tall, fully rounded, with a small press animation.
class PillButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final PillStyle style;
  final dynamic icon;
  final double height;
  const PillButton(this.label, {super.key, required this.onTap, this.style = PillStyle.ink, this.icon, this.height = 56});

  @override
  State<PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<PillButton> {
  bool _down = false;

  (Color, Color, Color?) get _c {
    switch (widget.style) {
      case PillStyle.ink:
        return (PColors.dark ? Colors.white : PColors.ink, PColors.dark ? PColors.ink : Colors.white, null);
      case PillStyle.blue:
        return (PColors.blue, Colors.white, null);
      case PillStyle.sun:
        return (kSun, PColors.ink, null);
      case PillStyle.soft:
        return (PColors.blueTint, PColors.blue, null);
      case PillStyle.outline:
        return (Colors.transparent, PColors.navy, PColors.line);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = _c;
    final off = widget.onTap == null;
    return Semantics(
      button: true,
      enabled: !off,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: off ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: off
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              },
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: AnimatedOpacity(
            opacity: off ? 0.45 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              height: widget.height,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(widget.height / 2), border: border == null ? null : Border.all(color: border, width: 1.4)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (widget.icon != null) ...[HIcon(widget.icon, color: fg, size: 20), const SizedBox(width: 8)],
                Text(widget.label, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of pill tabs. The selected one is filled ink; the rest are quiet outlines.
class PillTabs extends StatelessWidget {
  final List<String> labels;
  final List<dynamic>? icons;
  final int index;
  final ValueChanged<int> onChanged;
  const PillTabs({super.key, required this.labels, required this.index, required this.onChanged, this.icons});

  @override
  Widget build(BuildContext context) {
    final onInk = PColors.dark ? PColors.ink : Colors.white;
    final ink = PColors.dark ? Colors.white : PColors.ink;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                decoration: BoxDecoration(
                  color: i == index ? ink : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: i == index ? ink : PColors.line, width: 1.4),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icons != null) ...[HIcon(icons![i], size: 16, color: i == index ? onInk : PColors.slate), const SizedBox(width: 6)],
                  Text(labels[i], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: i == index ? onInk : PColors.navy)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
