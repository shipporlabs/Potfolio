import 'api.dart';

class Institution {
  final String name, code, type;
  const Institution(this.name, this.code, this.type);
  bool get isMobileMoney => type.toLowerCase().contains('mobile');
}

class OfframpQuote {
  final double rate, receive;
  final String currency;
  const OfframpQuote(this.rate, this.receive, this.currency);
}

class OfframpOrder {
  final String id, receiveAddress, currency;
  final double amount, total, fee, rate, receive;
  const OfframpOrder({required this.id, required this.receiveAddress, required this.currency, required this.amount, required this.total, required this.fee, required this.rate, required this.receive});
  factory OfframpOrder.fromJson(Map j) => OfframpOrder(
        id: '${j['id']}',
        receiveAddress: '${j['receiveAddress']}',
        currency: '${j['currency'] ?? 'NGN'}',
        amount: (j['amount'] as num).toDouble(),
        total: (j['total'] as num).toDouble(),
        fee: (j['fee'] as num?)?.toDouble() ?? 0,
        rate: (j['rate'] as num).toDouble(),
        receive: (j['receive'] as num).toDouble(),
      );
}

/// Cash out USDC to a bank or mobile-money account (Paycrest, through the Worker).
class OfframpService {
  final WorkerApi _api;
  OfframpService(this._api);

  static const currencies = {
    'NGN': ('Nigeria', '🇳🇬', '₦'),
    'GHS': ('Ghana', '🇬🇭', 'GH₵'),
    'KES': ('Kenya', '🇰🇪', 'KSh'),
    'UGX': ('Uganda', '🇺🇬', 'USh'),
    'TZS': ('Tanzania', '🇹🇿', 'TSh'),
    'MWK': ('Malawi', '🇲🇼', 'MK'),
  };

  final Map<String, List<Institution>> _cache = {};

  Future<List<Institution>> institutions(String currency) async {
    if (_cache[currency] != null) return _cache[currency]!;
    final j = await _api.get('/offramp/institutions', query: {'currency': currency});
    final list = ((j['institutions'] as List?) ?? []).map((e) => Institution('${e['name']}', '${e['code']}', '${e['type'] ?? 'bank'}')).toList();
    return _cache[currency] = list;
  }

  Future<String> verify(String institution, String account, String? token) async {
    final j = await _api.post('/offramp/verify', {'institution': institution, 'accountIdentifier': account}, token: token);
    return '${j['accountName']}';
  }

  Future<OfframpQuote> rate(double amount, String currency) async {
    final j = await _api.get('/offramp/rate', query: {'amount': amount.toStringAsFixed(2), 'currency': currency});
    return OfframpQuote((j['rate'] as num).toDouble(), (j['receive'] as num).toDouble(), '${j['currency']}');
  }

  Future<OfframpOrder> createOrder({
    required double amount,
    required String currency,
    required Institution institution,
    required String account,
    required String accountName,
    required String returnAddress,
    required String? token,
  }) async {
    final j = await _api.post('/offramp/orders', {
      'amount': amount,
      'currency': currency,
      'institution': institution.code,
      'accountIdentifier': account,
      'accountName': accountName,
      'returnAddress': returnAddress,
    }, token: token);
    return OfframpOrder.fromJson(j as Map);
  }

  Future<String> status(String id, String? token) async {
    final j = await _api.get('/offramp/orders/$id', token: token);
    return '${j['status']}';
  }
}
