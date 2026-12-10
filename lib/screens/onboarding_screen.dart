import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/chain_logos.dart';
import '../widgets/hi.dart';
import '../widgets/illustrations.dart';
import '../widgets/pill_button.dart';

/// Four-step welcome: who we are, the AI that builds a portfolio, one place for stocks,
/// crypto and football, and sending, gifting and cashing out.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with SingleTickerProviderStateMixin {
  final _c = PageController();
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  int _i = 0;
  static const _n = 4;

  @override
  void dispose() {
    _c.dispose();
    _float.dispose();
    super.dispose();
  }

  void _finish() => context.read<AppState>().finishOnboarding();

  void _next() {
    if (_i < _n - 1) {
      _c.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    } else {
      _finish();
    }
  }

  void _back() => _c.previousPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final sky = [Colors.white, PColors.mist];
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: sky)),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(children: [
                SizedBox(
                  height: 56,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      AnimatedOpacity(
                        opacity: _i == 0 ? 0 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: RoundGlass(icon: Hi.back, onTap: _i == 0 ? null : _back),
                      ),
                      const Spacer(),
                      if (_i > 0 && _i < _n - 1) TextButton(onPressed: _finish, child: Text('Skip', style: TextStyle(color: PColors.navy, fontWeight: FontWeight.w700))),
                    ]),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _c,
                    onPageChanged: (i) => setState(() => _i = i),
                    children: [
                      _Welcome(onCreate: _next, onLogin: _finish),
                      const _AiPage(),
                      const _OnePlacePage(),
                      const _MovePage(),
                    ],
                  ),
                ),
                if (_i > 0) Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: PColors.surface.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var k = 0; k < _n; k++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: k == _i ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(color: k == _i ? PColors.navy : PColors.navy.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(8)),
                      ),
                  ]),
                ),
                if (_i > 0) Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                  child: Row(children: [
                    if (_i > 0) ...[
                      SizedBox(
                        width: 100,
                        height: 58,
                        child: OutlinedButton(
                          onPressed: _back,
                          style: OutlinedButton.styleFrom(backgroundColor: PColors.surface, foregroundColor: PColors.navy, side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(29))),
                          child: const Text('Back', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 58,
                        child: FilledButton(
                          onPressed: _next,
                          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(29))),
                          child: Text(_i == 0 ? 'Get started' : (_i == _n - 1 ? 'Open Potfolio' : 'Next')),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round frosted button.
class RoundGlass extends StatelessWidget {
  final dynamic icon;
  final VoidCallback? onTap;
  const RoundGlass({super.key, required this.icon, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: PColors.surface.withValues(alpha: 0.7),
        shape: CircleBorder(side: BorderSide(color: PColors.line)),
        child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 44, height: 44, child: Center(child: HIcon(icon, size: 20)))),
      );
}

class _Title extends StatelessWidget {
  final String title, body;
  const _Title(this.title, this.body);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Column(children: [
          Text(title, textAlign: TextAlign.center, style: display(32)),
          const SizedBox(height: 12),
          Text(body, textAlign: TextAlign.center, style: TextStyle(fontSize: 16.5, height: 1.45, color: PColors.slate)),
        ]),
      );
}

/// First screen: white, one big coin illustration, a short headline and two pills.
class _Welcome extends StatelessWidget {
  final VoidCallback onCreate, onLogin;
  const _Welcome({required this.onCreate, required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text('potfolio', style: display(30, color: PColors.navy)),
      const Spacer(),
      const HeroCoins(size: 300),
      const Spacer(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Column(children: [
          Text('Money that talks back.', textAlign: TextAlign.center, style: display(40)),
          const SizedBox(height: 12),
          Text('Ask the AI, invest in stocks, send, gift and cash out. One wallet, one chat.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16.5, height: 1.45, color: PColors.slate)),
        ]),
      ),
      const SizedBox(height: 26),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(children: [
          PillButton('Create account', onTap: onCreate),
          const SizedBox(height: 10),
          PillButton('Login', style: PillStyle.outline, onTap: onLogin),
        ]),
      ),
      const SizedBox(height: 18),
    ]);
  }
}

class _FloatCard extends StatelessWidget {
  final Widget child;
  final double angle;
  const _FloatCard({required this.child, this.angle = 0});
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(22), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 10))]),
          child: child,
        ),
      );
}

Widget _miniLine(Color c) => SizedBox(width: 64, height: 26, child: CustomPaint(painter: _LinePainter(c)));

class _LinePainter extends CustomPainter {
  final Color c;
  _LinePainter(this.c);
  @override
  void paint(Canvas canvas, Size s) {
    const pts = [0.7, 0.4, 0.6, 0.3, 0.5, 0.2, 0.35, 0.1];
    final p = Path();
    for (var i = 0; i < pts.length; i++) {
      final x = s.width * i / (pts.length - 1), y = s.height * pts[i];
      i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
    canvas.drawPath(p, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_LinePainter o) => false;
}

Widget _tickerRow(String name, String sub, String price, String ch, Color tint, String letter) => Row(children: [
      CircleAvatar(radius: 20, backgroundColor: tint, child: Text(letter, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: const TextStyle(fontWeight: FontWeight.w800)), Text(sub, style: TextStyle(fontSize: 12.5, color: PColors.slate))])),
      _miniLine(PColors.gain),
      const SizedBox(width: 10),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(price, style: const TextStyle(fontWeight: FontWeight.w800)), Text(ch, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: PColors.gain))]),
    ]);

/// Fades and lifts its child in, after [delay].
class _Rise extends StatelessWidget {
  final Widget child;
  final int delay;
  const _Rise({required this.child, this.delay = 0});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 520 + delay),
        curve: Interval(delay / (520 + delay), 1, curve: Curves.easeOutCubic),
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 24), child: c)),
        child: child,
      );
}

BoxDecoration _cardBox() => BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(32), border: Border.all(color: PColors.line));

/// Page 2: the Guardian builds an explained mix. The pot shown is an example.
class _AiPage extends StatelessWidget {
  const _AiPage();

  static const _mix = [
    ('Apple', 'Steady, widely held', 0.35, Color(0xFF0052FF)),
    ('Nvidia', 'Growth', 0.30, Color(0xFF4D86FF)),
    ('Tesla', 'Higher risk', 0.20, Color(0xFFD9653B)),
    ('USDC', 'Cash buffer', 0.15, Color(0xFF99B9FF)),
  ];

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(children: [
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: _Rise(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: _cardBox(),
                child: Column(children: [
                  Row(children: [
                    Container(width: 40, height: 40, decoration: BoxDecoration(color: PColors.blueTint, shape: BoxShape.circle), child: Center(child: HIcon(Hi.sparkles, color: PColors.blue, size: 20))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Long-term pot', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text('Built by the Guardian', style: TextStyle(color: PColors.slate, fontSize: 12.5))])),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: PColors.clayTint, borderRadius: BorderRadius.circular(99)), child: Text('Example', style: TextStyle(color: PColors.clay, fontWeight: FontWeight.w800, fontSize: 11.5))),
                  ]),
                  const SizedBox(height: 18),
                  Row(children: [
                    SizedBox(
                      width: 118,
                      height: 118,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 1100),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => CustomPaint(painter: _DonutPainter([for (final m in _mix) m.$3], [for (final m in _mix) m.$4], v)),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(children: [
                        for (final m in _mix)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(children: [
                              Container(width: 10, height: 10, decoration: BoxDecoration(color: m.$4, shape: BoxShape.circle)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(m.$1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                              Text('${(m.$3 * 100).round()}%', style: TextStyle(color: PColors.slate, fontWeight: FontWeight.w700, fontSize: 13)),
                            ]),
                          ),
                      ]),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: _Rise(
              delay: 260,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(24)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  HIcon(Hi.robot, color: PColors.blue, size: 22),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Spread across four holdings, so no single pick decides your result. Every choice comes with a plain reason.', style: TextStyle(fontWeight: FontWeight.w600, height: 1.4))),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const _Title('Let the Guardian build your portfolio', 'Tell it your goal. It suggests a mix and explains each pick. You approve before anything is bought.'),
          const SizedBox(height: 12),
        ]),
      );
}

class _DonutPainter extends CustomPainter {
  final List<double> parts;
  final List<Color> colors;
  final double t;
  _DonutPainter(this.parts, this.colors, this.t);
  @override
  void paint(Canvas canvas, Size s) {
    final rect = Rect.fromLTWH(9, 9, s.width - 18, s.height - 18);
    var start = -math.pi / 2;
    final total = parts.fold<double>(0, (a, b) => a + b);
    for (var i = 0; i < parts.length; i++) {
      final sweep = parts[i] / total * 2 * math.pi * t;
      canvas.drawArc(rect, start + 0.04, math.max(0, sweep - 0.08), false, Paint()..color = colors[i]..style = PaintingStyle.stroke..strokeWidth = 18..strokeCap = StrokeCap.round);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.t != t;
}

/// Page 3: stocks, crypto and football in one wallet, on Base and Solana.
class _OnePlacePage extends StatefulWidget {
  const _OnePlacePage();
  @override
  State<_OnePlacePage> createState() => _OnePlaceState();
}

class _OnePlaceState extends State<_OnePlacePage> {
  int _tab = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 2200), (_) => setState(() => _tab = (_tab + 1) % 3));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = <List<Widget>>[
      [_tickerRow('Tesla', 'Stock on Base', '\$212.40', '+1.8%', const Color(0xFFE31937), 'T'), const SizedBox(height: 12), _tickerRow('Apple', 'Stock on Base', '\$231.40', '+1.2%', const Color(0xFF1D1D1F), 'A')],
      [_tickerRow('Bitcoin', 'Crypto', '\$98,120', '+0.9%', const Color(0xFFF7931A), 'B'), const SizedBox(height: 12), _tickerRow('Solana', 'Crypto', '\$152.10', '+3.1%', const Color(0xFF9945FF), 'S')],
      [_tickerRow('Arsenal', 'Football club', '71.4', '+2.3%', const Color(0xFFD62828), 'AR'), const SizedBox(height: 12), _tickerRow('Real Madrid', 'Football club', '74.9', '+0.6%', const Color(0xFF3A5BD9), 'RM')],
    ];
    return SingleChildScrollView(
      child: Column(children: [
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: _Rise(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: _cardBox(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _PageTabs(index: _tab),
                const SizedBox(height: 16),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0.05, 0), end: Offset.zero).animate(a), child: c)),
                  child: Column(key: ValueKey(_tab), children: rows[_tab]),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: _Rise(
            delay: 240,
            child: Row(children: [
              Expanded(child: _ChainChip(logo: const BaseLogo(size: 26), name: 'Base', sub: 'USDC and stocks')),
              const SizedBox(width: 10),
              Expanded(child: _ChainChip(logo: const SolanaLogo(size: 26), name: 'Solana', sub: 'SOL and USDC')),
            ]),
          ),
        ),
        const SizedBox(height: 22),
        const _Title('Stocks, crypto and football in one wallet', 'Hold tokenized stocks on Base, receive SOL and USDC on Solana, and follow clubs and their players.'),
        const SizedBox(height: 12),
      ]),
    );
  }
}

class _PageTabs extends StatelessWidget {
  final int index;
  const _PageTabs({required this.index});
  @override
  Widget build(BuildContext context) {
    const labels = ['Stocks', 'Crypto', 'Football'];
    return Row(children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(color: i == index ? PColors.ink : Colors.transparent, borderRadius: BorderRadius.circular(99), border: Border.all(color: i == index ? PColors.ink : PColors.line, width: 1.4)),
            child: Text(labels[i], style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: i == index ? Colors.white : PColors.navy)),
          ),
        ),
    ]);
  }
}

class _ChainChip extends StatelessWidget {
  final Widget logo;
  final String name, sub;
  const _ChainChip({required this.logo, required this.name, required this.sub});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: PColors.line)),
        child: Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: PColors.mist, shape: BoxShape.circle), child: Center(child: logo)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: const TextStyle(fontWeight: FontWeight.w800)), Text(sub, style: TextStyle(color: PColors.slate, fontSize: 11.5))])),
        ]),
      );
}

class _MovePage extends StatelessWidget {
  const _MovePage();
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(children: [
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: _FloatCard(angle: 0.015, child: Column(children: [
              Container(width: 64, height: 64, decoration: BoxDecoration(shape: BoxShape.circle, color: PColors.gain.withValues(alpha: 0.14)), child: Center(child: HIcon(Hi.tick, color: PColors.gain, size: 32))),
              const SizedBox(height: 10),
              Text('Gift sent.', style: display(24)),
              const SizedBox(height: 4),
              Text('0.25 AAPL landed in 3 seconds', style: TextStyle(color: PColors.slate)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [HIcon(Hi.bank, color: PColors.blue), const SizedBox(width: 10), const Expanded(child: Text('Need cash? Cash out to a bank in a few taps.', style: TextStyle(fontWeight: FontWeight.w600)))]),
              ),
            ])),
          ),
          const SizedBox(height: 26),
          const _Title('Send, gift and cash out', 'Gift shares you own, send to any wallet, and turn USDC into cash. You approve every step.'),
        ]),
      );
}
