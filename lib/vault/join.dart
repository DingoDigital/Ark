import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'keys.dart';
import 'relay.dart';

/// Where two devices leave each other a sealed note while one of them joins.
abstract class Rooms {
  /// False if something is there already.
  Future<bool> put(String room, String slot, Uint8List note);
  Future<Uint8List?> get(String room, String slot);
}

/// Those of the mailbox (`relay/worker.js`), which can read none of them.
class RelayRooms implements Rooms {
  RelayRooms({this.host = Relay.home});
  final String host;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  Future<(int, Uint8List)> _ask(String method, String room, String slot, [Uint8List? note]) => Future(() async {
        final q = await _client.openUrl(method, Uri.parse('$host/v1/room/$room/$slot'));
        if (note != null) {
          q.contentLength = note.length;
          q.add(note);
        }
        final a = await q.close();
        return (a.statusCode, (await a.fold(BytesBuilder(copy: false), (b, p) => b..add(p))).takeBytes());
      }).timeout(const Duration(seconds: 20));

  @override
  Future<bool> put(String room, String slot, Uint8List note) async => switch ((await _ask('PUT', room, slot, note)).$1) { 204 => true, 409 => false, final s => throw HttpException('$s') };
  @override
  Future<Uint8List?> get(String room, String slot) async => switch (await _ask('GET', room, slot)) { (200, final b) => b, (404, _) => null, (final s, _) => throw HttpException('$s') };
}

/// Why a device couldn't join, in words for the screen.
class JoinError implements Exception {
  const JoinError(this.message);
  final String message;
}

/// What's in the QR code: a chance word of 130 bits, good for one device and
/// ten minutes, and never the recovery key. [fresh]: whether the device that
/// shows it is the one that wants to join.
class JoinCode {
  const JoinCode(this.word, {required this.fresh});
  factory JoinCode.make({required bool fresh}) => JoinCode([for (final b in randomBytes(26)) Secret.letters[b & 31]].join(), fresh: fresh);
  static JoinCode? parse(String s) => switch (RegExp('^ARK1([NH])([${Secret.letters}]{26})\$').firstMatch(s.trim())) { null => null, final m => JoinCode(m[2]!, fresh: m[1] == 'N') };
  final String word;
  final bool fresh;
  String get text => 'ARK1${fresh ? 'N' : 'H'}$word';

  Future<SecretKey> _key(String use) => Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: SecretKey(utf8.encode(word)), info: utf8.encode('ark join 1 $use'));
}

/// One device joining another, over a room only the code leads to. The new one
/// leaves its name and a public key; the other asks its owner, and seals the
/// recovery key to that public key. So even who saw the code, and even the
/// server, can't read it.
class Joining {
  Joining(this.code, this.rooms, {this.every = const Duration(milliseconds: 1500)});
  final JoinCode code;
  final Rooms rooms;
  final Duration every;
  static final _x = X25519();
  bool _stopped = false;
  Timer? _rest;
  Completer<void>? _resting;
  void stop() {
    _stopped = true;
    _rest?.cancel();
    if (_resting case final r? when !r.isCompleted) r.complete();
  }

  Future<String> _room() async => base64Url.encode(await (await code._key('room')).extractBytes()).replaceAll('=', '');
  Future<bool> _put(String slot, Map<String, Object?> what) async => rooms.put(await _room(), slot, await seal(utf8.encode(jsonEncode(what)), await code._key('note'), utf8.encode(slot)));

  /// Waits for what the other one leaves. Null once it's stopped. A line that
  /// drops for a moment does no harm.
  Future<Map<String, Object?>?> _wait(String slot, Duration most) async {
    final end = DateTime.now().add(most), room = await _room(), key = await code._key('note');
    while (!_stopped) {
      if (DateTime.now().isAfter(end)) throw const JoinError('That took too long, so the code no longer works. Start again with a new one.');
      Uint8List? got;
      try {
        got = await rooms.get(room, slot);
      } on Exception {
        got = null;
      }
      if (got != null) {
        final clear = await unseal(got, key, utf8.encode(slot));
        if (clear == null) throw const JoinError('The other device\'s answer couldn\'t be read. Start again with a new code.');
        return jsonDecode(utf8.decode(clear)) as Map<String, Object?>;
      }
      if (_stopped) return null;
      final r = _resting = Completer<void>();
      _rest = Timer(every, r.complete);
      await r.future;
    }
    return null;
  }

  /// Four digits both screens show, made from the new device's key: whoever
  /// slipped in between with another key would show others.
  static Future<String> _number(List<int> pub, String word) async {
    final h = (await Sha256().hash([...utf8.encode('ark number $word'), ...pub])).bytes;
    return '${((h[0] << 24 | h[1] << 16 | h[2] << 8 | h[3]) % 10000)}'.padLeft(4, '0');
  }

  Future<SecretKey> _shared(SimpleKeyPair mine, List<int> theirs, List<int> fresh, List<int> had) async =>
      Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: await _x.sharedSecretKey(keyPair: mine, remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519)), nonce: utf8.encode(code.word), info: [...utf8.encode('ark join 1 secret'), ...fresh, ...had]);

  /// On the new device: gives the recovery key it was let in with, or null if
  /// it was stopped. [number] is told what to show meanwhile.
  Future<String?> enter(String name, void Function(String) number) async {
    final mine = await _x.newKeyPair(), pub = (await mine.extractPublicKey()).bytes;
    bool first;
    try {
      first = await _put('a', {'name': name, 'key': base64Encode(pub)});
    } on Exception {
      throw const JoinError('No connection. Joining needs the internet on both devices.');
    }
    if (!first) throw const JoinError('This code was used already. Make a new one on the device that shows it.');
    number(await _number(pub, code.word));
    final b = await _wait('b', const Duration(minutes: 9));
    if (b == null) return null;
    if (b['no'] == true) throw const JoinError('The other device said no.');
    final theirs = base64Decode(b['key']! as String), clear = await unseal(base64Decode(b['secret']! as String), await _shared(mine, theirs, pub, theirs), utf8.encode('secret'));
    if (clear == null) throw const JoinError('The other device\'s answer couldn\'t be read. Start again with a new code.');
    return utf8.decode(clear);
  }

  /// The new one has opened its Ark: the other may say so.
  Future<void> entered() async => _put('c', {'in': true}).then((_) {}, onError: (_) {});

  List<int>? _pub;

  /// On the device that has the notes: who wants in, and the number it shows.
  Future<({String name, String number})?> knock() async {
    final a = await _wait('a', const Duration(minutes: 9));
    if (a == null) return null;
    final pub = base64Decode(a['key']! as String);
    if (pub.length != 32) throw const JoinError('The other device\'s answer couldn\'t be read. Start again with a new code.');
    _pub = pub;
    final name = '${a['name']}'.replaceAll(RegExp(r'[\x00-\x1f]'), ' ').trim();
    return (name: name.isEmpty ? 'A device' : name.length > 40 ? name.substring(0, 40) : name, number: await _number(pub, code.word));
  }

  /// Lets it in, and waits a while until it says it's there. False if it didn't.
  Future<bool> admit(String recoveryKey) async {
    final mine = await _x.newKeyPair(), my = (await mine.extractPublicKey()).bytes, pub = _pub!;
    final sealed = await seal(utf8.encode(recoveryKey), await _shared(mine, pub, pub, my), utf8.encode('secret'));
    bool first;
    try {
      first = await _put('b', {'key': base64Encode(my), 'secret': base64Encode(sealed)});
    } on Exception {
      throw const JoinError('No connection. Nothing was sent.');
    }
    if (!first) throw const JoinError('Something else answered this code first. Close Ark on the new device without using it, and start again with a new code.');
    try {
      return await _wait('c', const Duration(seconds: 45)) != null;
    } on JoinError {
      return false;
    }
  }

  Future<void> refuse() async => _put('b', {'no': true}).then((_) {}, onError: (_) {});
}
