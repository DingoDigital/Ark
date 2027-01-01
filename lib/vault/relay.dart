import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'keys.dart';
import 'sync.dart';

/// It was reached, but it said no.
class Refused extends HttpException {
  const Refused(this.status) : super('The mailbox answered $status');
  final int status;

  /// There's no room for more.
  bool get full => status == 507;
}

/// The mailbox on Dingo's Cloudflare (`relay/worker.js`).
class Relay implements Store {
  Relay._(this._box, this._key);

  static const home = 'https://ark-relay.darkroomphotoapp.workers.dev';

  static Future<Relay> open(Secret secret, {String host = home, String box = 'mailbox'}) async {
    Future<String> word(String use) async => base64Url.encode(await (await secret.key(use)).extractBytes()).replaceAll('=', '');
    return Relay._(Uri.parse('$host/v1/${await word('$box address')}'), await word('$box key'));
  }

  final Uri _box;
  final String _key;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  static const _patience = Duration(seconds: 30);

  /// Gives up when nothing moves any more, not when it takes long: a poor line
  /// gets there too.
  Future<(HttpClientResponse, Uint8List)> _ask(String method, Uri to, [List<int>? body]) async {
    final q = await _client.openUrl(method, to).timeout(_patience);
    try {
      q.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_key');
      if (body != null) {
        q.contentLength = body.length;
        q.add(body);
      }
      final a = await q.close().timeout(_patience + Duration(seconds: (body?.length ?? 0) ~/ 4000));
      final all = await a.timeout(_patience).fold(BytesBuilder(copy: false), (b, part) => b..add(part));
      if (a.statusCode != 200 && a.statusCode != 204) throw Refused(a.statusCode);
      return (a, all.takeBytes());
    } on TimeoutException {
      q.abort();
      rethrow;
    }
  }

  @override
  Future<Letters> after(int number) async {
    final (a, all) = await _ask('GET', _box.replace(queryParameters: {'after': '$number'}));
    final view = ByteData.sublistView(all), letters = <({int number, Uint8List sealed})>[];
    for (var at = 0; at < all.length;) {
      final size = view.getUint32(at + 4);
      letters.add((number: view.getUint32(at), sealed: Uint8List.sublistView(all, at + 8, at + 8 + size)));
      at += 8 + size;
    }
    return (epoch: a.headers.value('x-epoch')!, newest: int.parse(a.headers.value('x-newest')!), letters: letters);
  }

  @override
  Future<({String epoch, int newest})> post(List<Uint8List> sealed) async {
    final all = BytesBuilder(copy: false);
    for (final l in sealed) {
      all
        ..add(Uint8List(4)..buffer.asByteData().setUint32(0, l.length))
        ..add(l);
    }
    final (a, _) = await _ask('POST', _box, all.takeBytes());
    return (epoch: a.headers.value('x-epoch')!, newest: int.parse(a.headers.value('x-newest')!));
  }

  @override
  Future<bool> clear(List<int> numbers) async {
    try {
      await _ask('DELETE', _box.replace(queryParameters: {'n': numbers.join(',')}));
      return true;
    } on Refused catch (e) {
      if (e.status == 405) return false;
      rethrow;
    }
  }

  /// Speaks up whenever something is left, with its number. Ends when the
  /// line drops; ask again later.
  Stream<int> news() async* {
    final line = await WebSocket.connect('${_box.replace(scheme: _box.scheme == 'https' ? 'wss' : 'ws')}', headers: {'authorization': 'Bearer $_key'}).timeout(_patience);
    line.pingInterval = const Duration(seconds: 50);
    try {
      yield* line.map((m) => int.tryParse('$m') ?? 0);
    } finally {
      await line.close();
    }
  }

  void close() => _client.close(force: true);
}
