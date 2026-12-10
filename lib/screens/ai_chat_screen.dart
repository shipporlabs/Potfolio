import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/ai_service.dart';
import '../services/api.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/asset_ui.dart';
import '../widgets/hi.dart';

/// Chat with Potfolio AI. Education only: it explains, it does not predict prices or tell you what to buy.
class AiChatScreen extends StatefulWidget {
  final String? start;
  const AiChatScreen({super.key, this.start});
  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _ai = AiService(WorkerApi());
  final _in = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMsg> _msgs = [];
  bool _busy = false;

  static const _ideas = ['What is an ETF?', 'How do pots work?', 'What is USDC?', 'Base or Solana?'];

  @override
  void initState() {
    super.initState();
    final s = widget.start;
    if (s != null && s.trim().isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _send(s));
  }

  @override
  void dispose() {
    _in.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 120, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> _send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _busy) return;
    HapticFeedback.selectionClick();
    _in.clear();
    setState(() {
      _msgs.add(ChatMsg(true, t));
      _busy = true;
    });
    _down();
    try {
      final token = await context.read<AppState>().auth.idToken();
      final r = await _ai.ask(_msgs, token);
      if (mounted) setState(() => _msgs.add(ChatMsg(false, r)));
    } catch (e) {
      if (mounted) setState(() => _msgs.add(ChatMsg(false, e is ApiException && e.status == 401 ? 'Sign in to chat with the AI.' : 'I could not reach the AI just now. Try again in a moment.')));
    }
    if (mounted) setState(() => _busy = false);
    _down();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PColors.mist,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(children: [
                  RoundHi(Hi.back, onTap: () => Navigator.maybePop(context)),
                  const SizedBox(width: 12),
                  Text('Potfolio AI', style: display(22)),
                  const SizedBox(width: 8),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: PColors.blueTint, borderRadius: BorderRadius.circular(99)), child: const Text('Beta', style: TextStyle(color: PColors.blue, fontWeight: FontWeight.w800, fontSize: 11))),
                ]),
              ),
              Expanded(
                child: _msgs.isEmpty
                    ? ListView(padding: const EdgeInsets.fromLTRB(20, 30, 20, 20), children: [
                        Center(child: Container(width: 72, height: 72, decoration: const BoxDecoration(color: PColors.blue, shape: BoxShape.circle), child: Center(child: HIcon(Hi.sparkles, color: Colors.white, size: 32)))),
                        const SizedBox(height: 18),
                        Center(child: Text('Ask me anything', style: display(28))),
                        const SizedBox(height: 8),
                        Text('I explain investing, stocks, USDC and how Potfolio works. I can’t predict prices or tell you what to buy.', textAlign: TextAlign.center, style: TextStyle(color: PColors.slate, height: 1.45)),
                        const SizedBox(height: 22),
                        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                          for (final q in _ideas)
                            ActionChip(label: Text(q, style: const TextStyle(fontWeight: FontWeight.w600)), backgroundColor: Colors.white, side: BorderSide.none, shape: const StadiumBorder(), onPressed: () => _send(q)),
                        ]),
                      ])
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: _msgs.length + (_busy ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == _msgs.length) return const _Bubble(mine: false, child: SizedBox(width: 36, height: 14, child: LinearProgressIndicator(minHeight: 3, borderRadius: BorderRadius.all(Radius.circular(3)))));
                          final m = _msgs[i];
                          return _Bubble(mine: m.mine, child: SelectableText(m.text, style: TextStyle(color: m.mine ? Colors.white : PColors.ink, height: 1.4, fontSize: 15)));
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _in,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, hintText: 'Ask Potfolio AI anything…', hintStyle: TextStyle(color: PColors.slate)),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _send(_in.text),
                      child: Container(width: 46, height: 46, decoration: BoxDecoration(color: _busy ? PColors.line : PColors.blue, shape: BoxShape.circle), child: Center(child: HIcon(Hi.up, color: Colors.white, size: 22))),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final bool mine;
  final Widget child;
  const _Bubble({required this.mine, required this.child});
  @override
  Widget build(BuildContext context) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(color: mine ? PColors.blue : Colors.white, borderRadius: BorderRadius.only(topLeft: const Radius.circular(22), topRight: const Radius.circular(22), bottomLeft: Radius.circular(mine ? 22 : 6), bottomRight: Radius.circular(mine ? 6 : 22))),
          child: child,
        ),
      );
}
