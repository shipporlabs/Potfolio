import 'package:cloud_firestore/cloud_firestore.dart';

import 'config.dart';
import 'targets.dart';

enum Market { us, ng, eu, uk, ke }

extension MarketX on Market {
  String get code => name.toUpperCase();
  String get label => const {
        Market.us: 'US',
        Market.ng: 'Nigeria',
        Market.eu: 'Europe',
        Market.uk: 'UK',
        Market.ke: 'Kenya',
      }[this]!;
  String get flag => const {
        Market.us: '🇺🇸',
        Market.ng: '🇳🇬',
        Market.eu: '🇪🇺',
        Market.uk: '🇬🇧',
        Market.ke: '🇰🇪',
      }[this]!;
  String get currency => const {
        Market.us: 'USD',
        Market.ng: 'NGN',
        Market.eu: 'EUR',
        Market.uk: 'GBP',
        Market.ke: 'KES',
      }[this]!;
}

double? _d(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  if (v is Map) return _d(v['value'] ?? v['amount']);
  return null;
}

class Stock {
  final String symbol;
  final String name;
  final Market market;
  final String exchange;
  final String sector;
  final String? domain;
  final String? contract; // tokenized stock contract on Base (US only)
  final int decimals; // token decimals (tokenized stocks are usually 18)
  final double? price;
  final double? changePct;
  final DateTime? priceAt;
  final String? logoUrl;

  const Stock({
    required this.symbol,
    required this.name,
    required this.market,
    required this.exchange,
    this.sector = 'other',
    this.domain,
    this.contract,
    this.decimals = 18,
    this.price,
    this.changePct,
    this.priceAt,
    this.logoUrl,
  });

  /// Investable onchain today: only Coinbase tokenized US stocks on Base.
  bool get investable => contract != null && contract!.isNotEmpty;

  /// Logo URL. Goes through the Worker's /logo proxy when one is configured:
  /// the source hosts don't send CORS headers (so Flutter web can't draw them)
  /// and can be slow or blocked on some networks.
  String get logo {
    if (AppConfig.hasWorker) {
      // The Worker tries the issuer image, stock-logo CDNs and the company site icon.
      final q = <String, String>{'sym': symbol, 'm': market.name.toUpperCase(), if (domain != null) 'd': domain!};
      return Uri.parse('${AppConfig.workerUrl}/logo/s').replace(queryParameters: q).toString();
    }
    return (logoUrl != null && logoUrl!.isNotEmpty)
        ? logoUrl!
        : (domain != null ? 'https://www.google.com/s2/favicons?domain=$domain&sz=128' : '');
  }

  String get currency => market.currency;

  Stock copyWith({double? price, double? changePct, DateTime? priceAt, String? contract, String? logoUrl}) => Stock(
        symbol: symbol,
        name: name,
        market: market,
        exchange: exchange,
        sector: sector,
        domain: domain,
        contract: contract ?? this.contract,
        decimals: decimals,
        price: price ?? this.price,
        changePct: changePct ?? this.changePct,
        priceAt: priceAt ?? this.priceAt,
        logoUrl: logoUrl ?? this.logoUrl,
      );

  factory Stock.fromJson(Map<String, dynamic> j, Market m) => Stock(
        symbol: (j['symbol'] ?? '').toString(),
        name: (j['name'] ?? j['symbol'] ?? '').toString(),
        market: m,
        exchange: (j['exchange'] ?? '').toString(),
        sector: (j['sector'] ?? 'other').toString(),
        domain: j['domain'] as String?,
        contract: (j['contract'] as String?)?.toLowerCase(),
        decimals: (_d(j['decimals']) ?? 18).toInt(),
        price: _d(j['price']),
        changePct: _d(j['changePct']),
        priceAt: j['priceAt'] != null ? DateTime.tryParse(j['priceAt'].toString()) : null,
        logoUrl: j['logo'] as String?,
      );
}

enum Goal { wealth, tech, income, longTerm }

extension GoalX on Goal {
  String get label => const {
        Goal.wealth: 'Build wealth',
        Goal.tech: 'Tech growth',
        Goal.income: 'Dividend income',
        Goal.longTerm: 'Long term',
      }[this]!;
  String get blurb => const {
        Goal.wealth: 'A balanced mix across sectors.',
        Goal.tech: 'Big tech names that can grow over years.',
        Goal.income: 'Steady companies that tend to pay dividends.',
        Goal.longTerm: 'Household names to hold for a decade.',
      }[this]!;
}

class Allocation {
  final String symbol;
  final String name;
  final double weight; // 0-100
  final String reason;
  final double? entryPrice;
  final String? logo;
  const Allocation({required this.symbol, required this.name, required this.weight, required this.reason, this.entryPrice, this.logo});

  Map<String, dynamic> toJson() => {'symbol': symbol, 'name': name, 'weight': weight, 'reason': reason, 'entryPrice': entryPrice, 'logo': logo};
  factory Allocation.fromJson(Map<String, dynamic> j) => Allocation(
        symbol: j['symbol'] as String,
        name: (j['name'] ?? j['symbol']) as String,
        weight: (_d(j['weight']) ?? 0),
        reason: (j['reason'] ?? '') as String,
        entryPrice: _d(j['entryPrice']),
        logo: j['logo'] as String?,
      );
  Allocation withWeight(double w) => Allocation(symbol: symbol, name: name, weight: w, reason: reason, entryPrice: entryPrice, logo: logo);
}

class GuardianProposal {
  final String summary;
  final List<Allocation> allocations;
  final List<String> risks;
  final bool fromAi;
  const GuardianProposal({required this.summary, required this.allocations, required this.risks, this.fromAi = false});
}

/// One onchain swap made for a pot.
class PotTrade {
  final String symbol;
  final String token; // contract address
  final String side; // buy | sell
  final String units; // raw token amount (BigInt as string) bought or sold
  final double usd; // USDC spent (buy) or received (sell)
  final String hash; // Base transaction hash
  const PotTrade({required this.symbol, required this.token, required this.side, required this.units, required this.usd, required this.hash});
  BigInt get raw => BigInt.tryParse(units) ?? BigInt.zero;
  Map<String, dynamic> toJson() => {'symbol': symbol, 'token': token, 'side': side, 'units': units, 'usd': usd, 'hash': hash};
  factory PotTrade.fromJson(Map<String, dynamic> j) => PotTrade(
        symbol: '${j['symbol'] ?? ''}',
        token: '${j['token'] ?? ''}',
        side: '${j['side'] ?? 'buy'}',
        units: '${j['units'] ?? '0'}',
        usd: _d(j['usd']) ?? 0,
        hash: '${j['hash'] ?? ''}',
      );
}

/// A deposit (or, if negative, a withdrawal) for a pot. When [trades] is not
/// empty the money really moved onchain; otherwise it is a planned amount only.
class Contribution {
  final double amount; // USD
  final DateTime at;
  final List<PotTrade> trades;
  const Contribution(this.amount, this.at, {this.trades = const []});
  bool get onchain => trades.isNotEmpty;
  Map<String, dynamic> toJson() => {'amount': amount, 'at': at.toIso8601String(), if (trades.isNotEmpty) 'trades': trades.map((t) => t.toJson()).toList()};
  factory Contribution.fromJson(Map<String, dynamic> j) => Contribution(
        _d(j['amount']) ?? 0,
        DateTime.tryParse('${j['at'] ?? ''}') ?? DateTime.now(),
        trades: ((j['trades'] as List?) ?? []).map((e) => PotTrade.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );
}

class Pot {
  final String id;
  final String name;
  final Goal goal;
  final double amount; // USD, first deposit
  final List<Allocation> allocations;
  final List<String> risks;
  final DateTime createdAt;
  final String? txHash; // when recorded on Base
  // Savings target (optional, PiggyVest style)
  final double? target;
  final DateTime? targetDate;
  final Frequency frequency;
  final String? templateId;
  final List<Contribution> contributions;

  const Pot({
    required this.id,
    required this.name,
    required this.goal,
    required this.amount,
    required this.allocations,
    required this.risks,
    required this.createdAt,
    this.txHash,
    this.target,
    this.targetDate,
    this.frequency = Frequency.monthly,
    this.templateId,
    this.contributions = const [],
  });

  bool get hasTarget => target != null && target! > 0 && targetDate != null;

  /// Everything the saver has put in: first deposit plus later deposits.
  double get invested => amount + contributions.fold<double>(0, (s, c) => s + c.amount);

  /// Money planned for this pot that hasn't been invested onchain.
  double get paperAmount => amount + contributions.where((c) => !c.onchain).fold<double>(0, (s, c) => s + c.amount);

  /// Net raw units held per token from this pot's onchain trades.
  Map<String, BigInt> get units {
    final m = <String, BigInt>{};
    for (final c in contributions) {
      for (final t in c.trades) {
        m[t.token] = (m[t.token] ?? BigInt.zero) + (t.side == 'sell' ? -t.raw : t.raw);
      }
    }
    m.removeWhere((_, v) => v <= BigInt.zero);
    return m;
  }

  List<PotTrade> get trades => [for (final c in contributions) ...c.trades];

  TargetPlan? plan([DateTime? now]) => hasTarget
      ? TargetPlan(
          target: target!,
          start: amount,
          invested: invested,
          createdAt: createdAt,
          targetDate: targetDate!,
          frequency: frequency,
          now: now ?? DateTime.now(),
        )
      : null;

  Pot copyWith({String? id, List<Contribution>? contributions, String? txHash}) => Pot(
        id: id ?? this.id,
        name: name,
        goal: goal,
        amount: amount,
        allocations: allocations,
        risks: risks,
        createdAt: createdAt,
        txHash: txHash ?? this.txHash,
        target: target,
        targetDate: targetDate,
        frequency: frequency,
        templateId: templateId,
        contributions: contributions ?? this.contributions,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'goal': goal.name,
        'amount': amount,
        'allocations': allocations.map((a) => a.toJson()).toList(),
        'risks': risks,
        'createdAt': createdAt.toIso8601String(),
        'txHash': txHash,
        'target': target,
        'targetDate': targetDate?.toIso8601String(),
        'frequency': frequency.name,
        'templateId': templateId,
        'contributions': contributions.map((c) => c.toJson()).toList(),
      };

  factory Pot.fromJson(String id, Map<String, dynamic> j) {
    final created = j['createdAt'];
    final td = j['targetDate'];
    return Pot(
      id: id,
      name: (j['name'] ?? 'My pot') as String,
      goal: Goal.values.firstWhere((g) => g.name == j['goal'], orElse: () => Goal.wealth),
      amount: _d(j['amount']) ?? 0,
      allocations: ((j['allocations'] as List?) ?? []).map((e) => Allocation.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      risks: ((j['risks'] as List?) ?? []).map((e) => e.toString()).toList(),
      createdAt: created is Timestamp ? created.toDate() : DateTime.tryParse(created?.toString() ?? '') ?? DateTime.now(),
      txHash: j['txHash'] as String?,
      target: _d(j['target']),
      targetDate: td is Timestamp ? td.toDate() : (td == null ? null : DateTime.tryParse(td.toString())),
      frequency: j['frequency'] == 'weekly' ? Frequency.weekly : Frequency.monthly,
      templateId: j['templateId'] as String?,
      contributions: ((j['contributions'] as List?) ?? []).map((e) => Contribution.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
    );
  }

  /// Current value from entry prices and live prices; null prices count as flat.
  double valueWith(Map<String, double> prices) {
    var v = 0.0;
    for (final a in allocations) {
      final part = amount * a.weight / 100;
      final now = prices[a.symbol];
      final entry = a.entryPrice;
      v += (now != null && entry != null && entry > 0) ? part * now / entry : part;
    }
    return v;
  }

  /// Market value of everything put in. Later deposits are assumed to have
  /// moved like the first one (an estimate until each buy is recorded onchain).
  double valueNow(Map<String, double> prices) => invested * growth(prices);

  /// How the mix has moved since the pot started: 1.0 = flat, 1.05 = up 5%.
  /// Works for pots that started empty too.
  double growth(Map<String, double> prices) {
    var w = 0.0, g = 0.0;
    for (final a in allocations) {
      final now = prices[a.symbol];
      final entry = a.entryPrice;
      w += a.weight;
      g += a.weight * ((now != null && entry != null && entry > 0) ? now / entry : 1);
    }
    return w > 0 ? g / w : 1;
  }

  /// Gain or loss from the market on top of what the saver put in.
  double marketGain(Map<String, double> prices) => valueNow(prices) - invested;
}

/// One line in the Activity feed (kept on the device).
class ActivityItem {
  final String id;
  final String kind; // buy | sell | send | cashout | receive
  final String title; // e.g. "Bought AAPLc"
  final String subtitle; // e.g. "Base" or "GTBank · 0123456789"
  final double usd; // signed: + money in, - money out of the wallet
  final String? detail; // e.g. "+0.0612 AAPLc" or "≈ ₦15,400"
  final String? hash;
  final String status; // done | pending | failed
  final String? ref; // provider order id (cash outs)
  final DateTime at;
  const ActivityItem({required this.id, required this.kind, required this.title, required this.subtitle, required this.usd, this.detail, this.hash, this.status = 'done', this.ref, required this.at});

  ActivityItem withStatus(String s) => ActivityItem(id: id, kind: kind, title: title, subtitle: subtitle, usd: usd, detail: detail, hash: hash, status: s, ref: ref, at: at);

  Map<String, dynamic> toJson() => {'id': id, 'kind': kind, 'title': title, 'subtitle': subtitle, 'usd': usd, 'detail': detail, 'hash': hash, 'status': status, 'ref': ref, 'at': at.toIso8601String()};
  factory ActivityItem.fromJson(Map<String, dynamic> j) => ActivityItem(
        id: '${j['id']}',
        kind: '${j['kind'] ?? 'send'}',
        title: '${j['title'] ?? ''}',
        subtitle: '${j['subtitle'] ?? ''}',
        usd: _d(j['usd']) ?? 0,
        detail: j['detail'] as String?,
        hash: j['hash'] as String?,
        status: '${j['status'] ?? 'done'}',
        ref: j['ref'] as String?,
        at: DateTime.tryParse('${j['at'] ?? ''}') ?? DateTime.now(),
      );
}
