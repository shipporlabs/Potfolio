import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart';
import '../state/app_state.dart';
import '../theme.dart';

class _Msg {
  final bool mine;
  final String text;
  const _Msg(this.mine, this.text);
}

/// Ask questions about stocks and your mix. Educational only: it explains, it does not advise.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  final _api = WorkerApi();
  final _c = TextEditingController();
  final _scroll = ScrollController();
  final _msgs = <_Msg>[];
  bool _busy = false;

  static const _ideas = [
    'How spread out is my mix?',
    'What is a tokenized stock?',
    'What happens if one stock drops 20%?',
    'How much should I start with?',
  ];

  @override
  void dispose() {
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<Map<String, Object>> _holdings(AppState s) {
    final rows = <(String, double)>[];
    for (final st in s.stocks.cached(Market.us)) {
      final h = s.holdings[st.contract];
      if (h == null) continue;
      final units = h.toDouble() / math.pow(10, st.decimals);
      rows.add((st.symbol, units * (st.price ?? 0)));
    }
    final total = rows.fold<double>(0, (a, r) => a + r.$2);
    if (total <= 0) return const [];
    return [for (final r in rows) {'symbol': r.$1, 'weight': (r.$2 / total * 100).round()}];
  }

  Future<void> _ask(String q) async {
    final text = q.trim();
    if (text.isEmpty || _busy) return;
    final s = context.read<AppState>();
    final history = [for (final m in _msgs) {'role': m.mine ? 'user' : 'assistant', 'content': m.text}];
    setState(() {
      _msgs.add(_Msg(true, text));
      _busy = true;
    });
    _c.clear();
    _jump();
    String reply;
    try {
      final j = await _api.post('/insights', {'question': text, 'holdings': _holdings(s), 'history': history});
      reply = (j['reply'] ?? '').toString();
      if (reply.isEmpty) reply = 'I could not answer that. Try asking another way.';
    } on ApiException catch (e) {
      reply = e.message;
    } catch (_) {
      reply = 'Insights is unavailable right now. Try again in a moment.';
    }
    if (!mounted) return;
    setState(() {
      _msgs.add(_Msg(false, reply));
      _busy = false;
    });
    _jump();
  }

  void _jump() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 120, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(children: [
              Expanded(
                child: _msgs.isEmpty
                    ? ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
                        Text('Ask anything about investing', style: display(26)),
                        const SizedBox(height: 6),
                        Text('Plain-English answers about stocks, risk and how your mix is spread. It explains. It never tells you what to buy.', style: TextStyle(color: PColors.slate, height: 1.4)),
                        const SizedBox(height: 18),
                        for (final i in _ideas)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: PColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _ask(i),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: PColors.line)),
                                  child: Row(children: [
                                    const Icon(Icons.auto_awesome_rounded, size: 18, color: PColors.blue),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text(i, style: const TextStyle(fontWeight: FontWeight.w600))),
                                  ]),
                                ),
                              ),
                            ),
                          ),
                      ])
                    : ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
                        for (final m in _msgs) _Bubble(m: m),
                        if (_busy) const _Typing(),
                      ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      maxLength: 400,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _ask,
                      decoration: const InputDecoration(hintText: 'Ask Insights…', counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: _busy ? null : () => _ask(_c.text),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Educational only, not financial advice. Answers can be wrong.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate, fontSize: 11)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Msg m;
  const _Bubble({required this.m});
  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: m.mine ? PColors.blue : PColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: m.mine ? null : Border.all(color: PColors.line),
      ),
      child: Text(m.text, style: TextStyle(color: m.mine ? Colors.white : PColors.navy, height: 1.4)),
    );
    final aligned = Align(alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft, child: bubble);
    if (MediaQuery.of(context).disableAnimations) return aligned;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: c)),
      child: aligned,
    );
  }
}

/// Three dots that pulse while an answer is on its way.
class _Typing extends StatefulWidget {
  const _Typing();
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: PColors.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: PColors.line)),
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, color: PColors.slate.withValues(alpha: 0.35 + 0.65 * math.max(0.0, math.sin((_a.value * 2 * math.pi) - i * 0.9)))),
              ),
          ]),
        ),
      ),
    );
  }
}
