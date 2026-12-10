import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web3dart/web3dart.dart' show EthPrivateKey;

import '../config.dart';
import '../models.dart';
import '../services/api.dart';
import '../services/auth_service.dart';
import '../services/checkout_service.dart';
import '../services/guardian_service.dart';
import '../services/pot_repository.dart';
import '../services/solana_wallet.dart';
import '../services/stocks_service.dart';
import '../services/offramp_service.dart';
import '../services/trade_service.dart';
import '../services/wallet_service.dart';

/// App-wide state shared through Provider.
class AppState extends ChangeNotifier {
  final AuthService auth;
  final PotRepository pots;
  final WorkerApi api;
  late final StocksService stocks = StocksService(api);
  late final GuardianService guardian = GuardianService(api);
  late final CheckoutService checkout = CheckoutService(api);
  final WalletService wallet = WalletService();
  final SolanaWallet solWallet = SolanaWallet();
  late final TradeService trade = TradeService(api, wallet, auth.idToken);
  late final OfframpService offramp = OfframpService(api);

  AppState({required this.auth, required this.pots, required this.api}) {
    auth.user.addListener(_onUser);
    _onUser();
  }

  bool onboarded = false;
  bool ready = false;
  String? address;
  double? usdc;
  double? funded;
  List<Pot> myPots = [];
  Set<String> watchlist = {};
  bool sharedOnce = false;
  bool eligible = false; // user confirmed they may hold tokenized stocks
  String themeMode = 'system'; // system | light | dark
  bool hideBalances = false;
  List<ActivityItem> activity = [];
  Map<String, BigInt> holdings = {}; // token contract -> raw units in the wallet
  String? solAddress; // separate Solana wallet (receive and balances only for now)
  double? solSol, solUsdc;

  AppUser? get user => auth.user.value;

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    onboarded = p.getBool('onboarded') ?? false;
    watchlist = (p.getStringList('watchlist') ?? []).toSet();
    sharedOnce = p.getBool('shared_once') ?? false;
    eligible = p.getBool('eligible_v1') ?? false;
    themeMode = p.getString('theme_mode') ?? 'system';
    hideBalances = p.getBool('hide_balances') ?? false;
    try {
      solAddress = await solWallet.address();
    } catch (_) {}
    ready = true;
    notifyListeners();
    if (solAddress != null) refreshSolana();
  }

  Future<void> createSolanaWallet() async {
    solAddress = await solWallet.create();
    notifyListeners();
    refreshSolana();
  }

  Future<void> refreshSolana() async {
    final a = solAddress;
    if (a == null) return;
    final b = await solWallet.balances(a);
    if (b != null) {
      solSol = b.sol;
      solUsdc = b.usdc;
      notifyListeners();
    }
  }

  Future<void> toggleHideBalances() async {
    hideBalances = !hideBalances;
    (await SharedPreferences.getInstance()).setBool('hide_balances', hideBalances);
    notifyListeners();
  }

  /// Formats money, or dots when the user has hidden balances.
  String shown(String formatted) => hideBalances ? '••••' : formatted;

  Future<void> setThemeMode(String mode) async {
    themeMode = mode;
    (await SharedPreferences.getInstance()).setString('theme_mode', mode);
    notifyListeners();
  }

  Future<void> finishOnboarding() async {
    onboarded = true;
    (await SharedPreferences.getInstance()).setBool('onboarded', true);
    notifyListeners();
  }

  Future<void> _onUser() async {
    final u = user;
    if (u == null) {
      myPots = [];
      notifyListeners();
      return;
    }
    address = await wallet.address();
    await syncWalletBackup();
    await refreshPots();
    await _loadActivity();
    refreshBalances();
    refreshHoldings();
    stocks.list(Market.us).then((_) => notifyListeners());
  }

  /// Wallets saved to this account but not active on this device (lowercase addresses).
  List<String> otherWallets = [];

  /// true once this device's wallet is confirmed in the account backup; null = unknown.
  bool? walletBackedUp;
  Map<String, Map> _backups = {};
  List<int>? _backupKey;

  /// Keeps the wallet in step with the account: restores it on a new device or
  /// domain, and backs up any wallet that isn't saved yet. Never deletes one.
  Future<void> syncWalletBackup() async {
    if (!AppConfig.hasWorker || user == null) return;
    try {
      final token = await auth.idToken();
      if (token == null) return;
      final r = Map<String, dynamic>.from(await api.get('/wallet/backup', token: token) as Map);
      final key = base64Decode('${r['key']}');
      _backupKey = key;
      _backups = {for (final w in (r['wallets'] as List? ?? const [])) '${(w as Map)['address']}'.toLowerCase(): w};
      final primary = (r['primary'] as String?)?.toLowerCase();

      if (address == null && _backups.isNotEmpty) {
        final pick = _backups[primary] ?? _backups.values.first;
        address = await wallet.importKey(WalletCrypto.decrypt(key, '${pick['iv']}', '${pick['ct']}'));
      }
      // Back up the active wallet and any older ones still on this device.
      final active = await wallet.exportPrivateKey();
      final keys = <String>[
        if (active != null && active.isNotEmpty) active,
        ...await wallet.previousKeys(),
      ];
      for (final hex in keys) {
        final addr = EthPrivateKey.fromHex(hex).address.hexEip55.toLowerCase();
        if (_backups.containsKey(addr)) continue;
        final enc = WalletCrypto.encrypt(key, hex);
        await api.post('/wallet/backup', {'address': addr, ...enc}, token: token);
        _backups[addr] = {'address': addr, ...enc};
      }
      final me = address?.toLowerCase();
      walletBackedUp = me != null && _backups.containsKey(me);
      otherWallets = _backups.keys.where((a) => a != me).toList();
    } catch (e) {
      debugPrint('wallet backup: $e');
      walletBackedUp = false;
    }
    notifyListeners();
  }

  /// Makes another wallet saved to this account the active one on this device.
  Future<void> switchWallet(String addr) async {
    final w = _backups[addr.toLowerCase()];
    final key = _backupKey;
    if (w == null || key == null) throw StateError('That wallet isn’t saved to your account.');
    address = await wallet.importKey(WalletCrypto.decrypt(key, '${w['iv']}', '${w['ct']}'));
    final token = await auth.idToken();
    try {
      await api.post('/wallet/backup', {'address': addr.toLowerCase(), 'iv': w['iv'], 'ct': w['ct'], 'makePrimary': true}, token: token);
    } catch (_) {}
    await _afterWalletChange();
  }

  /// Uses a wallet from a private key the user pastes in.
  Future<void> importWallet(String hex) async {
    address = await wallet.importKey(hex);
    await syncWalletBackup();
    final token = await auth.idToken();
    final me = address!.toLowerCase();
    final w = _backups[me];
    if (w != null) {
      try {
        await api.post('/wallet/backup', {'address': me, 'iv': w['iv'], 'ct': w['ct'], 'makePrimary': true}, token: token);
      } catch (_) {}
    }
    await _afterWalletChange();
  }

  Future<void> _afterWalletChange() async {
    holdings = {};
    usdc = null;
    final u = user;
    if (u != null) {
      try {
        await pots.saveProfile(u.uid, {'walletAddress': address});
      } catch (_) {}
    }
    await syncWalletBackup();
    refreshBalances();
    refreshHoldings();
  }

  Future<void> createWallet() async {
    // A wallet saved to this account always wins over making a new one.
    await syncWalletBackup();
    if (address != null) {
      refreshBalances();
      return;
    }
    address = await wallet.create();
    await syncWalletBackup();
    final u = user;
    if (u != null) {
      try {
        await pots.saveProfile(u.uid, {'name': u.name, 'email': u.email, 'walletAddress': address});
      } catch (_) {}
    }
    notifyListeners();
    refreshBalances();
  }

  /// Money the user holds: wallet USDC plus card/bank credit from checkout.
  double get balance => (usdc ?? 0) + (funded ?? 0);

  /// Money planned for pots but not invested onchain (onchain buys already
  /// left the wallet, so they're not subtracted twice).
  double get inPots => myPots.fold<double>(0, (s, p) => s + p.paperAmount);

  /// What's free to put into a pot. Pots are envelopes over your balance,
  /// so a pot can't hold more than you actually have.
  double get available {
    final v = balance - inPots;
    return v > 0 ? v : 0;
  }

  Future<void> refreshBalances() async {
    if (address != null) usdc = await wallet.usdcBalance(address!);
    funded = await checkout.fundedBalance(await auth.idToken());
    notifyListeners();
  }

  Future<void> refreshPots() async {
    final u = user;
    if (u == null) return;
    try {
      myPots = await pots.list(u.uid);
    } catch (_) {}
    notifyListeners();
  }

  Future<Pot> savePot(Pot p) async {
    if (p.id.isEmpty && p.amount > available + 0.005) throw const NotEnoughMoney();
    final saved = await pots.save(user!.uid, p);
    await refreshPots();
    return saved;
  }

  /// Records a deposit into a pot (PiggyVest-style "add to target").
  Future<Pot> addContribution(Pot p, double amount) async {
    if (amount > available + 0.005) throw const NotEnoughMoney();
    final updated = p.copyWith(contributions: [...p.contributions, Contribution(amount, DateTime.now())]);
    final saved = await pots.save(user!.uid, updated);
    await refreshPots();
    return saved;
  }

  // ── Real trading (Base mainnet) ─────────────────────────────────────────

  bool get canTrade => AppConfig.tradingEnabled && address != null;

  Future<void> confirmEligible() async {
    eligible = true;
    (await SharedPreferences.getInstance()).setBool('eligible_v1', true);
    notifyListeners();
  }

  /// Raw units of a tokenized stock in the user's wallet.
  Future<BigInt?> holding(Stock s) async {
    if (address == null || s.contract == null || s.contract!.isEmpty) return null;
    return wallet.tokenBalance(s.contract!, address!);
  }

  Future<TradeResult> buyStock(Stock s, double usd, {void Function(String)? onStep}) async {
    if (usd > (usdc ?? 0) + 0.000001) throw TradeFailed('You have ${_m(usdc ?? 0)} USDC in your wallet. Add money first.');
    final r = await trade.execute(side: 'buy', token: s.contract!, amount: BigInt.from((usd * 1e6).floor()), onStep: onStep);
    await recordActivity(ActivityItem(id: r.hash, kind: 'buy', title: 'Bought ${s.symbol}', subtitle: s.name, usd: -r.sold.toDouble() / 1e6, detail: '+${_u(r.bought, s.decimals)} ${s.symbol}', hash: r.hash, at: DateTime.now()));
    await refreshBalances();
    refreshHoldings();
    return r;
  }

  Future<TradeResult> sellStock(Stock s, BigInt units, {void Function(String)? onStep}) async {
    final r = await trade.execute(side: 'sell', token: s.contract!, amount: units, onStep: onStep);
    await recordActivity(ActivityItem(id: r.hash, kind: 'sell', title: 'Sold ${s.symbol}', subtitle: s.name, usd: r.bought.toDouble() / 1e6, detail: '-${_u(units, s.decimals)} ${s.symbol}', hash: r.hash, at: DateTime.now()));
    await refreshBalances();
    refreshHoldings();
    return r;
  }

  /// Invests [usd] of wallet USDC into a pot: one swap per stock, by weight.
  /// Whatever succeeded is saved even if a later swap fails.
  Future<Pot> investInPot(Pot p, double usd, {void Function(String)? onStep}) async {
    await refreshBalances();
    if (usd > (usdc ?? 0) + 0.000001) throw TradeFailed('You have ${_m(usdc ?? 0)} USDC in your wallet. Add money first.');
    final universe = await stocks.list(Market.us);
    final contracts = {for (final st in universe) if (st.investable) st.symbol: st.contract!};
    final legs = p.allocations.where((a) => contracts.containsKey(a.symbol)).toList();
    if (legs.isEmpty) throw TradeFailed('None of this pot’s stocks can be bought on Base yet.');
    final totalW = legs.fold<double>(0, (s, a) => s + a.weight);
    final total = BigInt.from((usd * 1e6).floor());
    final trades = <PotTrade>[];
    Object? failure;
    for (var i = 0; i < legs.length; i++) {
      final a = legs[i];
      final part = BigInt.from((usd * a.weight / totalW * 1e6).floor());
      if (part < BigInt.from(500000)) continue; // skip legs under $0.50
      try {
        final r = await trade.execute(
          side: 'buy',
          token: contracts[a.symbol]!,
          amount: part,
          approve: total,
          onStep: (st) => onStep?.call('${a.symbol} (${i + 1} of ${legs.length}): $st'),
        );
        trades.add(PotTrade(symbol: a.symbol, token: contracts[a.symbol]!, side: 'buy', units: r.bought.toString(), usd: part.toDouble() / 1e6, hash: r.hash));
        await recordActivity(ActivityItem(id: r.hash, kind: 'buy', title: 'Bought ${a.symbol}', subtitle: 'For ${p.name}', usd: -part.toDouble() / 1e6, hash: r.hash, at: DateTime.now()));
      } catch (e) {
        failure = e;
        break;
      }
    }
    var saved = p;
    if (trades.isNotEmpty) {
      final spent = trades.fold<double>(0, (s, t) => s + t.usd);
      saved = await pots.save(user!.uid, p.copyWith(contributions: [...p.contributions, Contribution(spent, DateTime.now(), trades: trades)]));
      await refreshPots();
    }
    await refreshBalances();
    if (failure != null) {
      throw TradeFailed(trades.isEmpty ? '$failure' : 'Bought ${trades.length} of ${legs.length} stocks, then: $failure');
    }
    return saved;
  }

  /// Sells everything this pot bought (capped at what the wallet still holds).
  Future<Pot> sellPot(Pot p, {void Function(String)? onStep}) async {
    final units = p.units;
    if (units.isEmpty) throw TradeFailed('This pot has nothing onchain to sell.');
    final bySymbol = {for (final t in p.trades) t.token: t.symbol};
    final trades = <PotTrade>[];
    Object? failure;
    var i = 0;
    for (final e in units.entries) {
      i++;
      final held = await wallet.tokenBalance(e.key, address!) ?? BigInt.zero;
      final amt = held < e.value ? held : e.value;
      if (amt <= BigInt.zero) continue;
      try {
        final r = await trade.execute(side: 'sell', token: e.key, amount: amt, onStep: (st) => onStep?.call('${bySymbol[e.key]} ($i of ${units.length}): $st'));
        trades.add(PotTrade(symbol: bySymbol[e.key] ?? '', token: e.key, side: 'sell', units: amt.toString(), usd: r.bought.toDouble() / 1e6, hash: r.hash));
        await recordActivity(ActivityItem(id: r.hash, kind: 'sell', title: 'Sold ${bySymbol[e.key] ?? 'stock'}', subtitle: 'From ${p.name}', usd: r.bought.toDouble() / 1e6, hash: r.hash, at: DateTime.now()));
      } catch (err) {
        failure = err;
        break;
      }
    }
    var saved = p;
    if (trades.isNotEmpty) {
      final soldShare = trades.length / units.length;
      saved = await pots.save(user!.uid, p.copyWith(contributions: [...p.contributions, Contribution(-p.invested * soldShare, DateTime.now(), trades: trades)]));
      await refreshPots();
    }
    await refreshBalances();
    if (failure != null) throw TradeFailed(trades.isEmpty ? '$failure' : 'Sold ${trades.length} of ${units.length}, then: $failure');
    return saved;
  }

  // ── Activity, holdings, send and cash out ──────────────────────────────

  String get _activityKey => 'activity_v1_${user?.uid ?? 'anon'}';

  Future<void> _loadActivity() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_activityKey);
      activity = raw == null ? [] : (jsonDecode(raw) as List).map((e) => ActivityItem.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      activity = [];
    }
    notifyListeners();
  }

  Future<void> recordActivity(ActivityItem item) async {
    activity = [item, ...activity.where((a) => a.id != item.id)].take(300).toList();
    (await SharedPreferences.getInstance()).setString(_activityKey, jsonEncode(activity.map((a) => a.toJson()).toList()));
    notifyListeners();
  }

  /// Balances of every tokenized stock the user has traded (from pots and the activity log).
  Future<void> refreshHoldings() async {
    if (address == null || !AppConfig.tradingEnabled) return;
    try {
      final universe = await stocks.list(Market.us);
      final bySymbol = {for (final st in universe) if (st.investable) st.symbol: st.contract!};
      final tokens = <String>{
        for (final p in myPots) ...p.trades.map((t) => t.token),
        for (final a in activity)
          if ((a.kind == 'buy' || a.kind == 'sell') && bySymbol[a.title.split(' ').last] != null) bySymbol[a.title.split(' ').last]!,
      };
      final next = <String, BigInt>{};
      for (final t in tokens) {
        final b = await wallet.tokenBalance(t, address!);
        if (b != null && b > BigInt.zero) next[t] = b;
      }
      holdings = next;
      notifyListeners();
    } catch (_) {}
  }

  /// Market value of every stock token in the wallet (pots included).
  double get stocksValue => walletValue - (usdc ?? 0);

  /// Wallet USDC plus the market value of stocks held.
  double get walletValue {
    var v = usdc ?? 0;
    final prices = stocks.priceMap();
    for (final st in stocks.cached(Market.us)) {
      final h = holdings[st.contract];
      if (h != null) v += h.toDouble() / math.pow(10, st.decimals) * (prices[st.symbol] ?? st.price ?? 0);
    }
    return v;
  }

  static bool isAddress(String a) => RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(a.trim());

  /// Sends USDC to any Base address. Network fee is on Potfolio.
  Future<String> sendUsdc(String to, double usd, {void Function(String)? onStep, String? title, String? subtitle, String? ref, String kind = 'send', String? detail}) async {
    if (!isAddress(to)) throw TradeFailed('That isn’t a valid Base wallet address.');
    if (to.toLowerCase() == address?.toLowerCase()) throw TradeFailed('That’s your own wallet.');
    await refreshBalances();
    if (usd > (usdc ?? 0) + 0.000001) throw TradeFailed('You have ${_m(usdc ?? 0)} USDC in your wallet.');
    onStep?.call('Checking network fees');
    await trade.ensureGas(address!);
    onStep?.call('Sending ${_m(usd)} USDC');
    final hash = await wallet.transfer(AppConfig.usdc, to.trim(), BigInt.from((usd * 1e6).round()));
    onStep?.call('Confirming on Base');
    final ok = await wallet.waitFor(hash);
    final short = '${to.substring(0, 6)}…${to.substring(to.length - 4)}';
    await recordActivity(ActivityItem(
      id: hash,
      kind: kind,
      title: title ?? 'Sent USDC',
      subtitle: subtitle ?? 'To $short',
      usd: -usd,
      detail: detail,
      hash: hash,
      status: ok ? (kind == 'cashout' ? 'pending' : 'done') : 'failed',
      ref: ref,
      at: DateTime.now(),
    ));
    await refreshBalances();
    if (!ok) throw TradeFailed('The transfer didn’t go through. Your USDC is still in your wallet.');
    return hash;
  }

  /// Stocks held in the wallet, with the number of shares and their value.
  List<({Stock stock, double qty, double value})> get heldStocks {
    final prices = stocks.priceMap();
    final out = <({Stock stock, double qty, double value})>[];
    for (final st in stocks.cached(Market.us)) {
      final h = holdings[st.contract];
      if (h == null || h <= BigInt.zero) continue;
      final qty = h.toDouble() / math.pow(10, st.decimals);
      out.add((stock: st, qty: qty, value: qty * (prices[st.symbol] ?? st.price ?? 0)));
    }
    out.sort((a, b) => b.value.compareTo(a.value));
    return out;
  }

  /// Gifts shares to another Base wallet. The shares are transferred out of the user's own
  /// wallet, so the stocks they bought are reduced by exactly what is gifted.
  Future<String> giftStock(Stock st, double usd, String to, {void Function(String)? onStep, String? note}) async {
    if (!isAddress(to)) throw TradeFailed('That isn’t a valid Base wallet address.');
    if (to.toLowerCase() == address?.toLowerCase()) throw TradeFailed('That’s your own wallet.');
    final c = st.contract;
    if (c == null || c.isEmpty) throw TradeFailed('${st.symbol} can’t be gifted yet.');
    await refreshHoldings();
    final have = holdings[c] ?? BigInt.zero;
    final price = stocks.priceMap()[st.symbol] ?? st.price ?? 0;
    if (have <= BigInt.zero) throw TradeFailed('You don’t hold any ${st.symbol}.');
    if (price <= 0) throw TradeFailed('No price for ${st.symbol} right now. Try again in a moment.');
    final haveQty = have.toDouble() / math.pow(10, st.decimals);
    final wantQty = usd / price;
    if (wantQty > haveQty * 1.0000001) throw TradeFailed('You hold ${_m(haveQty * price)} of ${st.symbol}.');
    // Gift everything when the amount is within a rounding step of the whole holding.
    BigInt units;
    if (wantQty >= haveQty * 0.9995) {
      units = have;
    } else {
      final scale = st.decimals >= 6 ? 6 : st.decimals;
      units = BigInt.from((wantQty * math.pow(10, scale)).floor()) * BigInt.from(10).pow(st.decimals - scale);
    }
    if (units <= BigInt.zero) throw TradeFailed('That amount is too small to gift.');
    if (units > have) units = have;
    final qty = units.toDouble() / math.pow(10, st.decimals);
    onStep?.call('Checking network fees');
    await trade.ensureGas(address!);
    onStep?.call('Sending ${qty.toStringAsFixed(4)} ${st.symbol}');
    final hash = await wallet.transfer(c, to.trim(), units);
    onStep?.call('Confirming on Base');
    final ok = await wallet.waitFor(hash);
    final short = '${to.substring(0, 6)}…${to.substring(to.length - 4)}';
    await recordActivity(ActivityItem(
      id: hash,
      kind: 'gift',
      title: 'Gifted ${st.symbol}',
      subtitle: 'To $short',
      usd: -(qty * price),
      detail: '-${qty.toStringAsFixed(4)} ${st.symbol}',
      hash: hash,
      status: ok ? 'done' : 'failed',
      ref: note,
      at: DateTime.now(),
    ));
    await refreshHoldings();
    await refreshBalances();
    if (!ok) throw TradeFailed('The gift didn’t go through. Your shares are still in your wallet.');
    return hash;
  }

  /// Cash out: create a payout order, then send the USDC to its deposit address.
  Future<String> cashOut({
    required double amount,
    required String currency,
    required Institution institution,
    required String account,
    required String accountName,
    void Function(String)? onStep,
  }) async {
    onStep?.call('Locking your rate');
    final o = await offramp.createOrder(
      amount: amount,
      currency: currency,
      institution: institution,
      account: account,
      accountName: accountName,
      returnAddress: address!,
      token: await auth.idToken(),
    );
    final sym = OfframpService.currencies[currency]?.$3 ?? currency;
    return sendUsdc(
      o.receiveAddress,
      o.total,
      onStep: onStep,
      kind: 'cashout',
      title: 'Cash out to ${institution.name}',
      subtitle: '$accountName · ${account.length > 4 ? '•••${account.substring(account.length - 4)}' : account}',
      detail: '≈ $sym${o.receive.toStringAsFixed(0)}',
      ref: o.id,
    );
  }

  /// Updates pending cash-outs from the payout provider.
  Future<void> refreshCashouts() async {
    for (final a in activity.where((a) => a.kind == 'cashout' && a.status == 'pending' && a.ref != null).toList()) {
      try {
        final st = await offramp.status(a.ref!, await auth.idToken());
        final mapped = const {'settled': 'done', 'validated': 'done', 'refunded': 'failed', 'expired': 'failed'}[st];
        if (mapped != null) await recordActivity(a.withStatus(mapped));
      } catch (_) {}
    }
  }

  static String _u(BigInt raw, int decimals) {
    final v = raw.toDouble() / math.pow(10, decimals);
    return v >= 1 ? v.toStringAsFixed(4) : v.toStringAsPrecision(3);
  }

  static String _m(double v) => '\$${v.toStringAsFixed(2)}';

  /// Creates a public read-only snapshot of a pot and returns its link.
  Future<String> sharePotLink(Map<String, dynamic> snapshot) async {
    final j = await api.post('/share', snapshot, token: await auth.idToken());
    final id = (j as Map)['id'].toString();
    await markShared();
    return '${AppConfig.siteUrl}/p/$id';
  }

  Future<void> markShared() async {
    if (sharedOnce) return;
    sharedOnce = true;
    (await SharedPreferences.getInstance()).setBool('shared_once', true);
    notifyListeners();
  }

  Future<void> deletePot(String id) async {
    await pots.delete(user!.uid, id);
    await refreshPots();
  }

  Future<void> toggleWatch(String symbol) async {
    watchlist.contains(symbol) ? watchlist.remove(symbol) : watchlist.add(symbol);
    (await SharedPreferences.getInstance()).setStringList('watchlist', watchlist.toList());
    notifyListeners();
  }

  double get totalInvested => myPots.fold(0, (s, p) => s + p.invested);
  double get totalValue {
    final prices = stocks.priceMap();
    return myPots.fold(0, (s, p) => s + p.valueNow(prices));
  }
}

/// Thrown when a pot would hold more than the user's available balance.
class NotEnoughMoney implements Exception {
  const NotEnoughMoney();
  @override
  String toString() => 'Not enough money available. Add money first.';
}
