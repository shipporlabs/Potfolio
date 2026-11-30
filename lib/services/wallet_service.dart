import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:pointycastle/export.dart' show AEADParameters, AESEngine, GCMBlockCipher, KeyParameter;
import 'package:web3dart/crypto.dart' show bytesToHex, hexToBytes;
import 'package:web3dart/web3dart.dart';

import '../config.dart';

/// A self-custody Base wallet created on the user's device.
/// The private key never leaves the device; only the address is stored in the cloud.
class WalletService {
  static const _key = 'potfolio_wallet_pk_v1';
  final FlutterSecureStorage _store = const FlutterSecureStorage();
  EthPrivateKey? _cred;

  Future<String?> address() async {
    final c = await _load();
    return c?.address.hexEip55;
  }

  Future<String> create() async {
    final existing = await _load();
    if (existing != null) return existing.address.hexEip55;
    final cred = EthPrivateKey.createRandom(Random.secure());
    await _store.write(key: _key, value: bytesToHex(cred.privateKey, include0x: true));
    _cred = cred;
    return cred.address.hexEip55;
  }

  /// Shown only after an explicit warning, for backup.
  Future<String?> exportPrivateKey() async {
    final k = await _store.read(key: _key);
    if (k == null || k.isEmpty) return null;
    try {
      return normalizeKey(k);
    } catch (_) {
      return k;
    }
  }

  /// Puts [hex] on this device as the active wallet. The wallet it replaces is
  /// kept in a local list (and in the account backup), never thrown away.
  Future<String> importKey(String hex) async {
    final clean = normalizeKey(hex);
    final next = EthPrivateKey.fromHex(clean);
    final cur = await _store.read(key: _key);
    if (cur != null && cur.isNotEmpty && cur.toLowerCase() != clean.toLowerCase()) {
      final old = await _store.read(key: _oldKey);
      final list = old == null ? <String>[] : List<String>.from(jsonDecode(old) as List);
      if (!list.contains(cur)) list.add(cur);
      await _store.write(key: _oldKey, value: jsonEncode(list));
    }
    await _store.write(key: _key, value: clean);
    _cred = next;
    return next.address.hexEip55;
  }

  /// Wallets that used to be active on this device (private keys, hex).
  Future<List<String>> previousKeys() async {
    final old = await _store.read(key: _oldKey);
    return old == null ? const [] : List<String>.from(jsonDecode(old) as List);
  }

  static const _oldKey = 'potfolio_wallet_old_v1';

  /// Accepts a key as people actually paste it: with or without 0x, with spaces,
  /// quotes or line breaks, and the 66-character form (leading 00) that older
  /// Potfolio builds saved. Returns 0x + 64 hex characters.
  static String normalizeKey(String raw) {
    var h = raw.replaceAll(RegExp(r'''[\s"'`]'''), '');
    if (h.startsWith('0x') || h.startsWith('0X')) h = h.substring(2);
    if (h.length == 66 && h.startsWith('00')) h = h.substring(2);
    if (RegExp(r'^[0-9a-fA-F]{40}$').hasMatch(h)) {
      throw const FormatException('That’s a wallet address, not a private key. The private key is 64 characters long.');
    }
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(h)) {
      throw FormatException('That isn’t a valid private key. It should be 64 letters and numbers (0-9, a-f); you pasted ${h.length}.');
    }
    if (RegExp(r'^0+$').hasMatch(h)) throw const FormatException('That isn’t a valid private key.');
    return '0x${h.toLowerCase()}';
  }

  Future<void> forget() async {
    await _store.delete(key: _key);
    _cred = null;
  }

  Future<EthPrivateKey?> _load() async {
    if (_cred != null) return _cred;
    final hex = await _store.read(key: _key);
    if (hex == null || hex.isEmpty) return null;
    _cred = EthPrivateKey.fromHex(hex);
    return _cred;
  }

  /// USDC balance on Base via a plain JSON-RPC eth_call (balanceOf).
  Future<double?> usdcBalance(String address) async {
    final raw = await tokenBalance(AppConfig.usdc, address);
    return raw == null ? null : raw.toDouble() / 1e6;
  }

  /// Raw ERC-20 / B20 balance (no decimals applied).
  Future<BigInt?> tokenBalance(String token, String address) async {
    try {
      final data = '0x70a08231${_word(address)}';
      final res = await _rpc('eth_call', [
        {'to': token, 'data': data},
        'latest'
      ]) as String?;
      if (res == null || res == '0x') return BigInt.zero;
      return BigInt.parse(res.substring(2), radix: 16);
    } catch (_) {
      return null;
    }
  }

  /// ETH balance in wei.
  Future<BigInt> ethBalance(String address) async {
    final res = await _rpc('eth_getBalance', [address, 'latest']) as String;
    return BigInt.parse(res.substring(2), radix: 16);
  }

  /// Signs and sends a transaction from the device wallet. Returns the hash.
  Future<String> send({required String to, required String data, BigInt? value, int? gas}) async {
    final cred = await _load();
    if (cred == null) throw StateError('Create your wallet first.');
    Object? last;
    for (final url in AppConfig.rpcUrls) {
      final client = Web3Client(url, http.Client());
      try {
        return await client.sendTransaction(
          cred,
          Transaction(
            to: EthereumAddress.fromHex(to),
            data: hexToBytes(data),
            value: EtherAmount.inWei(value ?? BigInt.zero),
            maxGas: gas,
          ),
          chainId: AppConfig.chainId,
        );
      } catch (e) {
        last = e;
        // Only move on for rate limits / network trouble, never after a real rejection.
        final m = e.toString().toLowerCase();
        if (!(m.contains('429') || m.contains('too many') || m.contains('rate') || m.contains('timeout') || m.contains('failed host') || m.contains('xmlhttprequest') || m.contains('socket'))) rethrow;
      } finally {
        client.dispose();
      }
    }
    throw last ?? StateError('The network is busy. Try again in a moment.');
  }

  /// ERC-20 approve(spender, amount).
  Future<String> approve(String token, String spender, BigInt amount) =>
      send(to: token, data: '0x095ea7b3${_word(spender)}${amount.toRadixString(16).padLeft(64, '0')}', gas: 90000);

  /// ERC-20 transfer(to, amount).
  Future<String> transfer(String token, String to, BigInt amount) =>
      send(to: token, data: '0xa9059cbb${_word(to)}${amount.toRadixString(16).padLeft(64, '0')}', gas: 90000);

  /// Waits for a transaction to be mined. Returns true if it succeeded.
  Future<bool> waitFor(String hash, {Duration timeout = const Duration(seconds: 90)}) async {
    final end = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(end)) {
      final r = await _rpc('eth_getTransactionReceipt', [hash]);
      if (r is Map && r['status'] != null) return r['status'] == '0x1';
      await Future.delayed(const Duration(milliseconds: 1500));
    }
    throw TimeoutException('The network is slow. Check the transaction on Basescan.');
  }

  static String _word(String address) => address.toLowerCase().replaceFirst('0x', '').padLeft(64, '0');

  Future<dynamic> _rpc(String method, List<dynamic> params) async {
    Object? last;
    for (final url in AppConfig.rpcUrls) {
      try {
        final r = await http
            .post(Uri.parse(url),
                headers: {'content-type': 'application/json'}, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': method, 'params': params}))
            .timeout(const Duration(seconds: 15));
        if (r.statusCode == 429 || r.statusCode >= 500) {
          last = StateError('The network is busy. Try again in a moment.');
          continue;
        }
        final j = jsonDecode(r.body);
        if (j['error'] != null) throw StateError('${j['error']['message'] ?? 'RPC error'}');
        return j['result'];
      } on StateError {
        rethrow;
      } catch (e) {
        last = e; // timeout or network error: try the next RPC
      }
    }
    throw last ?? StateError('The network is busy. Try again in a moment.');
  }
}

/// AES-256-GCM for the account backup. The key comes from the Worker; the
/// private key is encrypted here so it never travels in the clear.
class WalletCrypto {
  static Map<String, String> encrypt(List<int> key, String privateKeyHex) {
    final iv = Uint8List.fromList(List<int>.generate(12, (_) => Random.secure().nextInt(256)));
    final ct = _gcm(true, key, iv, Uint8List.fromList(utf8.encode(privateKeyHex)));
    return {'iv': base64Encode(iv), 'ct': base64Encode(ct)};
  }

  static String decrypt(List<int> key, String iv, String ct) =>
      utf8.decode(_gcm(false, key, base64Decode(iv), base64Decode(ct)));

  static Uint8List _gcm(bool forEncryption, List<int> key, Uint8List iv, Uint8List data) {
    final c = GCMBlockCipher(AESEngine())..init(forEncryption, AEADParameters(KeyParameter(Uint8List.fromList(key)), 128, iv, Uint8List(0)));
    return c.process(data);
  }
}
