import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// A wallet that has traded a token, ranked by realised profit (CoinGecko on-chain data, beta).
class Trader {
  final String address;
  final String? name;
  final double realizedPnl, totalBuyUsd, totalSellUsd;
  final double? returnPct;
  final int buys, sells;
  const Trader({required this.address, this.name, required this.realizedPnl, required this.totalBuyUsd, required this.totalSellUsd, this.returnPct, required this.buys, required this.sells});

  String get short => address.length > 11 ? '${address.substring(0, 4)}…${address.substring(address.length - 4)}' : address;
  String get label => (name != null && name!.isNotEmpty) ? name! : short;

  factory Trader.fromJson(Map<String, dynamic> j) => Trader(
        address: (j['address'] ?? '').toString(),
        name: j['name']?.toString(),
        realizedPnl: ((j['realizedPnl'] ?? 0) as num).toDouble(),
        totalBuyUsd: ((j['totalBuyUsd'] ?? 0) as num).toDouble(),
        totalSellUsd: ((j['totalSellUsd'] ?? 0) as num).toDouble(),
        returnPct: (j['returnPct'] as num?)?.toDouble(),
        buys: ((j['buys'] ?? 0) as num).toInt(),
        sells: ((j['sells'] ?? 0) as num).toInt(),
      );
}

class WalletTrade {
  final DateTime? at;
  final bool isBuy;
  final String tx;
  final String? dex;
  final double? usd;
  const WalletTrade({this.at, required this.isBuy, required this.tx, this.dex, this.usd});

  factory WalletTrade.fromJson(Map<String, dynamic> j) => WalletTrade(
        at: DateTime.tryParse((j['at'] ?? '').toString()),
        isBuy: j['kind'] != 'sell',
        tx: (j['tx'] ?? '').toString(),
        dex: j['dex']?.toString(),
        usd: (j['usd'] as num?)?.toDouble(),
      );
}

/// A wallet the person follows. Following only watches public activity: nothing is bought or sold for you.
class Followed {
  final String network, address;
  final String? name;
  const Followed(this.network, this.address, [this.name]);
  String get key => '$network:$address';
}

class CopyService {
  final WorkerApi _api;
  CopyService(this._api);

  Future<List<Trader>> topTraders(String network, String tokenOrCoinId) async {
    final j = await _api.get('/traders', query: {'network': network, 'token': tokenOrCoinId});
    return ((j['traders'] as List?) ?? []).whereType<Map>().map((e) => Trader.fromJson(Map<String, dynamic>.from(e))).where((t) => t.address.isNotEmpty).toList();
  }

  Future<List<WalletTrade>> trades(String network, String address) async {
    final j = await _api.get('/traders/trades', query: {'network': network, 'address': address});
    return ((j['trades'] as List?) ?? []).whereType<Map>().map((e) => WalletTrade.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  static const _k = 'followed_wallets_v1';

  Future<List<Followed>> followed() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_k) ?? []).map((s) {
      final parts = s.split('|');
      if (parts.length < 2) return null;
      return Followed(parts[0], parts[1], parts.length > 2 && parts[2].isNotEmpty ? parts[2] : null);
    }).whereType<Followed>().toList();
  }

  Future<void> _save(List<Followed> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_k, [for (final f in l) '${f.network}|${f.address}|${(f.name ?? '').replaceAll('|', ' ')}']);
  }

  Future<void> follow(Followed f) async {
    final l = await followed();
    if (l.any((e) => e.key == f.key)) return;
    await _save([f, ...l]);
  }

  Future<void> unfollow(Followed f) async => _save((await followed()).where((e) => e.key != f.key).toList());
}
