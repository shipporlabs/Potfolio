import 'api.dart';

class ChatMsg {
  final bool mine;
  final String text;
  const ChatMsg(this.mine, this.text);
}

/// Potfolio AI: short plain-English answers about investing and the app. Education only.
class AiService {
  final WorkerApi _api;
  AiService(this._api);

  Future<String> ask(List<ChatMsg> history, String? token) async {
    final msgs = [for (final m in history.length > 10 ? history.sublist(history.length - 10) : history) {'role': m.mine ? 'user' : 'assistant', 'content': m.text}];
    final j = await _api.post('/ai/chat', {'messages': msgs}, token: token);
    final r = j is Map ? j['reply'] : null;
    if (r is! String || r.trim().isEmpty) throw ApiException('The AI did not answer. Try again.');
    return r.trim();
  }
}
