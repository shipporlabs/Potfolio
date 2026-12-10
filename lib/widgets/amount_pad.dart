import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Applies a keypad press to an amount string. Keys: 0-9, '.', 'back'.
/// Keeps at most [decimals] decimals and [maxLen] characters.
String applyAmountKey(String cur, String key, {int decimals = 2, int maxLen = 10}) {
  if (key == 'back') return cur.isEmpty ? cur : cur.substring(0, cur.length - 1);
  if (key == '.') {
    if (decimals == 0 || cur.contains('.')) return cur;
    return cur.isEmpty ? '0.' : '$cur.';
  }
  if (cur.length >= maxLen) return cur;
  if (cur.contains('.') && cur.split('.')[1].length >= decimals) return cur;
  if (cur == '0') return key;
  return '$cur$key';
}

/// 3x4 number pad. [tint] is the key background (use a translucent white on blue).
class AmountPad extends StatelessWidget {
  final ValueChanged<String> onKey;
  final Color color;
  final Color? tint;
  final double height;
  const AmountPad({super.key, required this.onKey, required this.color, this.tint, this.height = 56});

  @override
  Widget build(BuildContext context) {
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'back'];
    return Column(children: [
      for (var r = 0; r < 4; r++)
        Row(children: [
          for (var c = 0; c < 3; c++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Material(
                  color: tint ?? Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onKey(keys[r * 3 + c]);
                    },
                    child: SizedBox(
                      height: height,
                      child: Center(
                        child: keys[r * 3 + c] == 'back'
                            ? Icon(Icons.backspace_outlined, color: color, size: 22)
                            : Text(keys[r * 3 + c], style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w500)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
    ]);
  }
}

/// A blinking text cursor.
class BlinkCursor extends StatefulWidget {
  final Color color;
  final double height;
  const BlinkCursor({super.key, required this.color, this.height = 44});
  @override
  State<BlinkCursor> createState() => _BlinkCursorState();
}

class _BlinkCursorState extends State<BlinkCursor> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _c, child: Container(width: 2.5, height: widget.height, margin: const EdgeInsets.only(left: 3), color: widget.color));
}
