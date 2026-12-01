import 'package:flutter/material.dart';

import 'api.dart';

/// A football club and its live valuation score (from the Worker's /clubs, which reads Mirai).
class Club {
  final int id;
  final String name, short, code, league;
  final Color color;
  final double value, change24h;
  final List<double> spark, spark7d;
  const Club({required this.id, required this.name, required this.short, required this.code, required this.league, required this.color, required this.value, required this.change24h, required this.spark, required this.spark7d});

  static Color _hex(String? h) {
    final s = (h ?? '').replaceAll('#', '');
    final v = int.tryParse(s.length == 6 ? 'FF$s' : s, radix: 16);
    return Color(v ?? 0xFF0052FF);
  }

  static List<double> _list(dynamic v) => v is List ? v.whereType<num>().map((e) => e.toDouble()).toList() : const [];

  factory Club.fromJson(Map<String, dynamic> j) => Club(
        id: (j['id'] as num).toInt(),
        name: (j['name'] ?? '').toString(),
        short: (j['short'] ?? j['name'] ?? '').toString(),
        code: (j['code'] ?? '').toString(),
        league: (j['league'] ?? '').toString(),
        color: _hex(j['color']?.toString()),
        value: (j['value'] as num).toDouble(),
        change24h: ((j['change24h'] ?? 0) as num).toDouble(),
        spark: _list(j['spark']),
        spark7d: _list(j['spark7d']),
      );
}

class ClubPlayer {
  final String name, position;
  final double rating;
  const ClubPlayer(this.name, this.position, this.rating);
}

class ClubsService {
  final WorkerApi _api;
  List<Club>? _cache;
  DateTime? _at;
  ClubsService(this._api);

  Future<List<Club>> list({bool refresh = false}) async {
    if (!refresh && _cache != null && _at != null && DateTime.now().difference(_at!) < const Duration(seconds: 20)) return _cache!;
    final j = await _api.get('/clubs');
    final out = ((j['clubs'] as List?) ?? []).map((e) => Club.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    _cache = out;
    _at = DateTime.now();
    return out;
  }

  Future<List<ClubPlayer>> players(int clubId) async {
    final j = await _api.get('/clubs/players', query: {'club_id': '$clubId'});
    return ((j['players'] as List?) ?? [])
        .whereType<Map>()
        .map((p) => ClubPlayer((p['name'] ?? '').toString(), (p['position'] ?? '').toString(), (p['rating'] as num).toDouble()))
        .toList();
  }
}
