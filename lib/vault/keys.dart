import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// The one secret behind everything: 160 random bits, shared by Luca's
/// devices and nobody else. Its written form is the recovery key.
class Secret {
  Secret(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (bytes.length != 20) throw ArgumentError('A secret is 20 bytes');
  }
  factory Secret.fresh() => Secret(randomBytes(20));

  final Uint8List bytes;

  static const letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'; // no I, L, O, U

  static String _write(List<int> bits20) {
    var n = BigInt.zero;
    for (final b in bits20) {
      n = (n << 8) | BigInt.from(b);
    }
    return [for (var i = 31; i >= 0; i--) letters[((n >> (5 * i)) & BigInt.from(31)).toInt()]].join();
  }

  static String _check(List<int> bytes) {
    final h = const DartSha256().hashSync([...utf8.encode('ark recovery key'), ...bytes]).bytes;
    final n = h[0] << 12 | h[1] << 4 | h[2] >> 4;
    return [for (var i = 3; i >= 0; i--) letters[(n >> (5 * i)) & 31]].join();
  }

  /// Nine groups of four; the last one catches typing mistakes.
  String get recoveryKey {
    final all = _write(bytes) + _check(bytes);
    return [for (var i = 0; i < 36; i += 4) all.substring(i, i + 4)].join('-');
  }

  /// Null if it isn't a recovery key, mistyped ones included.
  static Secret? parse(String typed) {
    final t = typed.toUpperCase().replaceAll(RegExp(r'[\s-]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
    if (t.length != 36 || t.split('').any((c) => !letters.contains(c))) return null;
    var n = BigInt.zero;
    for (final c in t.substring(0, 32).split('')) {
      n = (n << 5) | BigInt.from(letters.indexOf(c));
    }
    final bytes = [for (var i = 19; i >= 0; i--) ((n >> (8 * i)) & BigInt.from(255)).toInt()];
    return _check(bytes) == t.substring(32) ? Secret(bytes) : null;
  }

  /// A separate key for each use, so none gives away another.
  Future<SecretKey> key(String use, [List<int> salt = const []]) =>
      Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: SecretKey(bytes), nonce: salt, info: utf8.encode('ark 1 $use'));
}

final _random = Random.secure();
Uint8List randomBytes(int n) => Uint8List.fromList([for (var i = 0; i < n; i++) _random.nextInt(256)]);

final _cipher = Xchacha20.poly1305Aead();

/// Room the nonce and the seal take.
const sealRoom = 24 + 16;

/// Locks [clear] with [key], tied to [about]: it only opens as the same thing
/// in the same place.
Future<Uint8List> seal(List<int> clear, SecretKey key, List<int> about) async =>
    (await _cipher.encrypt(clear, secretKey: key, nonce: randomBytes(24), aad: about)).concatenation();

/// Null if it was changed, cut short, or locked with another key.
Future<Uint8List?> unseal(List<int> sealed, SecretKey key, List<int> about) async {
  if (sealed.length < sealRoom) return null;
  try {
    final box = SecretBox.fromConcatenation(sealed, nonceLength: 24, macLength: 16);
    return Uint8List.fromList(await _cipher.decrypt(box, secretKey: key, aad: about));
  } on SecretBoxAuthenticationError {
    return null;
  }
}

/// Work with a key on something of [size] bytes: beside the screen when it's
/// large, such as a photo or a recording. [work] may hold nothing but what
/// can be sent there.
Future<T> beside<T>(int size, SecretKey key, Future<T> Function(SecretKey key) work) async {
  if (size < 100000) return work(key);
  final bytes = await key.extractBytes();
  return Isolate.run(() => work(SecretKey(bytes)));
}
