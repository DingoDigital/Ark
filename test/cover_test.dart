import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/cover.dart';
import 'package:ark/reader/shelf.dart';
import 'package:flutter_test/flutter_test.dart';

import 'made_up_pubs.dart';

class _Slow extends Shelf {
  _Slow() : super('nowhere');
  final asked = <String>[], going = <String, Completer<Uint8List>>{};
  int most = 0;
  @override
  Future<Uint8List> front(String publication) {
    asked.add(publication);
    most = max(most, going.values.where((c) => !c.isCompleted).length + 1);
    return (going[publication] = Completer()).future;
  }
}

void main() {
  test('a publication that is only offered as JW Library\'s own file still shows its cover, without its words', () async {
    final dir = Directory.systemTemp.createTempSync('ark'), asked = <String>[];
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = await jwpub(manifest: jsonEncode({'publication': {'images': [{'fileName': 'a.png', 'type': 't', 'width': 600}, {'fileName': 'front.png', 'type': 'c', 'width': 300}]}}));
    var online = true;
    Shelf shelf() => Shelf('${dir.path}/publications', get: (u, {from, to}) async {
          if (!online) throw const ShelfError('No connection');
          if (u.host == 'b.jw-cdn.org') {
            final form = u.queryParameters['fileformat']!;
            asked.add(form);
            return utf8.encode(jsonEncode({'pubName': 'x', 'files': {'E': {if (form == 'JWPUB') 'JWPUB': [{'filesize': file.length, 'file': {'url': 'https://cfp2.jw-cdn.org/w.jwpub'}}]}}}));
          }
          return Uint8List.sublistView(file, from!, min(to! + 1, file.length));
        });
    expect(await shelf().front('xy|0'), base64Decode(cover));
    expect(File('${dir.path}/publications/xy-0/pub.db').existsSync(), isFalse);
    // Kept: there without a connection, and never tidied away.
    online = false;
    final again = shelf()..room = 0;
    await again.tidy();
    expect(await again.front('xy|0'), base64Decode(cover));
    // Without a connection it isn't taken for one that has none.
    await expectLater(again.front('xz|0'), throwsA(isNot(isA<NotOffered>())));
  });

  test('covers come two at a time, what is on the screen first', () async {
    final s = _Slow(), c = Covers.on(s), here = Object();
    c.ahead(['a', 'b', 'c', 'd']);
    expect(s.asked, ['a', 'b']);
    unawaited(c.want('x', here));
    unawaited(c.want('y', here));
    unawaited(c.want('a', here)); // on its way already
    c.leave('x', here); // scrolled past
    Future<void> come(String p, [Object? wrong]) async {
      wrong == null ? s.going[p]!.complete(Uint8List(1)) : s.going[p]!.completeError(wrong);
      await Future<void>.delayed(Duration.zero);
    }

    await come('a');
    expect(s.asked.last, 'y');
    await come('b');
    expect(s.asked.last, 'c');
    await come('y', const NotOffered());
    expect((c.bare('y'), c.of('a')?.length), (true, 1));
    for (final p in ['c', 'd']) {
      await come(p);
    }
    expect(s.asked, ['a', 'b', 'y', 'c', 'd'], reason: 'x was scrolled past, and nobody waits for it');
    expect(s.most, 2);
    // Asked for again after it went wrong.
    final w = c.want('z', here);
    await come('z', const ShelfError('No connection'));
    await w;
    expect((c.of('z'), c.bare('z')), (null, false));
    unawaited(c.want('z', here));
    expect(s.asked.where((a) => a == 'z').length, 2);
  });
}
