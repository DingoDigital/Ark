import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'keys.dart';
import 'sync.dart';

/// The mailbox on Dingo's Cloudflare (`relay/worker.js`).
class Relay implements Mailbox {
  Relay._(this._box, this._key);

  static const home = 'https://ark-relay.darkroomphotoapp.workers.dev';

  static Future<Relay> open(Secret secret, {String host = home}) async {
    Future<String> word(String use) async => base64Url.encode(await (await secret.key(use)).extractBytes()).replaceAll('=', '');
    return Relay._(Uri.parse('$host/v1/${await word('mailbox address')}'), await word('mailbox key'));
  }

  final Uri _box;
  final String _key;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  static const _patience = Duration(seconds: 60);

  Future<(HttpClientResponse, Uint8List)> _ask(String method, Uri to, [List<int>? body]) => Future(() async {
        final q = await _client.openUrl(method, to);
        q.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_key');
        if (body != null) {
          q.contentLength = body.length;
          q.add(body);
        }
        final a = await q.close();
        final all = await a.fold(BytesBuilder(copy: false), (b, part) => b..add(part));
        if (a.statusCode != 200 && a.statusCode != 204) throw HttpException('The mailbox answered ${a.statusCode}');
        return (a, all.takeBytes());
      }).timeout(_patience);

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
  Future<String> post(List<Uint8List> sealed) async {
    final all = BytesBuilder(copy: false);
    for (final l in sealed) {
      all
        ..add(Uint8List(4)..buffer.asByteData().setUint32(0, l.length))
        ..add(l);
    }
    final (a, _) = await _ask('POST', _box, all.takeBytes());
    return a.headers.value('x-epoch')!;
  }

  /// Speaks up whenever another device leaves something. Ends when the line
  /// drops; ask again later.
  Stream<void> news() async* {
    final line = await WebSocket.connect('${_box.replace(scheme: _box.scheme == 'https' ? 'wss' : 'ws')}', headers: {'authorization': 'Bearer $_key'}).timeout(_patience);
    line.pingInterval = const Duration(seconds: 50);
    try {
      yield* line;
    } finally {
      await line.close();
    }
  }

  void close() => _client.close(force: true);
}
