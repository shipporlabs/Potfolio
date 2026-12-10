import 'package:flutter/material.dart';

import '../config.dart';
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

/// Badge and player photos for one club, from the Worker (TheSportsDB). Empty when the Worker has no
/// image key yet, in which case the app keeps its drawn crests and initials.
class ClubMedia {
  final String? badge;
  final Map<String, String> photos; // normalised player name -> image url
  const ClubMedia(this.badge, this.photos);
  static const empty = ClubMedia(null, {});

  static String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  String? photoFor(String name) {
    final n = norm(name);
    final exact = photos[n];
    if (exact != null) return exact;
    // Fall back to a unique surname match ("K. Havertz" vs "Kai Havertz").
    final last = n.split(' ').last;
    final hits = photos.entries.where((e) => e.key.split(' ').last == last).toList();
    return hits.length == 1 ? hits.first.value : null;
  }

  static final Map<String, Future<ClubMedia>> _cache = {};

  /// Cached per club for the life of the app. Never throws.
  static Future<ClubMedia> of(String club, {bool players = false}) {
    if (!AppConfig.hasWorker) return Future.value(empty);
    return _cache.putIfAbsent('$club|$players', () async {
      try {
        final j = await WorkerApi().get('/clubs/media', query: {'name': club, if (players) 'players': '1'});
        final ps = <String, String>{};
        for (final p in ((j['players'] as List?) ?? []).whereType<Map>()) {
          final n = norm('${p['name']}');
          final u = p['photo'];
          if (n.isNotEmpty && u is String) ps[n] = u;
        }
        final b = j['badge'];
        return ClubMedia(b is String ? b : null, ps);
      } catch (_) {
        return empty;
      }
    });
  }
}
