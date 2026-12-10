import 'dart:math';
import 'dart:typed_data';

import 'package:ed25519_edwards/ed25519_edwards.dart' as ed;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config.dart';
import 'api.dart';

const _alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

/// Base58 (Bitcoin alphabet), as used for Solana addresses and exported keys.
String base58Encode(List<int> bytes) {
  var zeros = 0;
  while (zeros < bytes.length && bytes[zeros] == 0) {
    zeros++;
  }
  final digits = <int>[]; // little endian base-58 digits
  for (final b in bytes.skip(zeros)) {
    var carry = b;
    for (var i = 0; i < digits.length; i++) {
      carry += digits[i] << 8;
      digits[i] = carry % 58;
      carry ~/= 58;
    }
    while (carry > 0) {
      digits.add(carry % 58);
      carry ~/= 58;
    }
  }
  final out = StringBuffer('1' * zeros);
  for (var i = digits.length - 1; i >= 0; i--) {
    out.write(_alphabet[digits[i]]);
  }
  return out.toString();
}

class SolBalances {
  final double sol, usdc;
  const SolBalances(this.sol, this.usdc);
}

/// A self-custody Solana wallet: a separate ed25519 key made on this device and kept in secure storage.
/// It is not derived from the Base wallet. The private key never leaves the device. Exporting it
/// gives the standard 64-byte keypair in base58 that Phantom and Solflare can import.
/// Sending and swapping on Solana are not built yet: this wallet receives and shows balances.
class SolanaWallet {
  static const _key = 'potfolio_sol_seed_v1';
  static const usdcMint = 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v';
  final FlutterSecureStorage _store = const FlutterSecureStorage();

  Future<String?> address() async {
    final seed = await _seed();
    return seed == null ? null : base58Encode(ed.public(ed.newKeyFromSeed(seed)).bytes);
  }

  Future<String> create() async {
    final existing = await address();
    if (existing != null) return existing;
    final r = Random.secure();
    final seed = Uint8List.fromList(List<int>.generate(32, (_) => r.nextInt(256)));
    await _store.write(key: _key, value: seed.map((b) => b.toRadixString(16).padLeft(2, '0')).join());
    return base58Encode(ed.public(ed.newKeyFromSeed(seed)).bytes);
  }

  /// Shown only after an explicit warning, for backup.
  Future<String?> exportKey() async {
    final seed = await _seed();
    if (seed == null) return null;
    final priv = ed.newKeyFromSeed(seed);
    return base58Encode(priv.bytes); // seed + public key, 64 bytes
  }

  Future<Uint8List?> _seed() async {
    final h = await _store.read(key: _key);
    if (h == null || h.length != 64) return null;
    return Uint8List.fromList([for (var i = 0; i < 64; i += 2) int.parse(h.substring(i, i + 2), radix: 16)]);
  }

  /// SOL and USDC balances, through the Worker.
  Future<SolBalances?> balances(String address) async {
    if (!AppConfig.hasWorker) return null;
    try {
      final j = await WorkerApi().get('/sol/balances', query: {'address': address});
      return SolBalances((j['sol'] as num).toDouble(), (j['usdc'] as num).toDouble());
    } catch (_) {
      return null;
    }
  }
}
