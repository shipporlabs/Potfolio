import 'api.dart';

/// Deposit addresses issued through CoinCircuit, by way of the Potfolio server.
class CoinCircuitService {
  final WorkerApi _api;
  CoinCircuitService(this._api);

  /// True when the server has CoinCircuit switched on. [sandbox] means test mode.
  Future<({bool enabled, bool sandbox})> status() async {
    final j = await _api.get('/coincircuit/status');
    return (enabled: j is Map && j['enabled'] == true, sandbox: j is Map && j['sandbox'] == true);
  }

  /// The signed-in user's funding address on [chain] ('base' or 'solana').
  Future<String> funding(String chain, String? token) async {
    final j = await _api.post('/coincircuit/funding', {'chain': chain}, token: token);
    final a = j is Map ? j['address'] : null;
    if (a is! String || a.isEmpty) throw ApiException('No address came back. Try again.');
    return a;
  }
}
