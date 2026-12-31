import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ark/reader/article.dart';
import 'package:ark/reader/shelf.dart';
import 'package:flutter_test/flutter_test.dart';

import '../made_up_pubs.dart';

void main() {
  test('an article: paragraphs, numbers, scriptures and what is not a word', () {
    final a = Article.read(101, page);
    expect(a.title, 'A Made-up Article');
    expect(a.blocks.map((b) => (b.kind, b.pid)), [
      (BlockKind.small, 1), (BlockKind.heading, 2), (BlockKind.question, null), (BlockKind.answer, null), (BlockKind.text, 7), (BlockKind.item, 8), (BlockKind.text, 9), (BlockKind.picture, null), (BlockKind.caption, 10), //
    ]);
    expect(a.blocks[3].box, 'tt40');
    final p = a.blocks[4];
    expect((p.text, p.number), ('SOME words* stand here. (Ps. 1:1) And more.', '1'));
    expect([for (var i = 0; i < p.text.length; i++) if (p.skip(i)) p.text[i]], ['*']);
    expect(a.asides, {'footnote1': 'A footnote.', 'citation1': '(Ps. 1:1) Made-up verse.'});
    expect(a.blocks[6].boxed, isTrue);
  });

  group('from afar', () {
    late Directory dir;
    late Uint8List file;
    var online = true, bytes = 0, at = 'w';
    Shelf shelf() => Shelf('${dir.path}/pubs', get: (u, {from, to}) async {

          if (!online) throw const ShelfError('No connection');
          if (u.host == 'b.jw-cdn.org') {
            return utf8.encode(jsonEncode(u.queryParameters['pub'] == 'w' && u.queryParameters['issue'] == '202512'
                ? {'pubName': 'The Watchtower', 'files': {'E': {'EPUB': [{'filesize': file.length, 'file': {'url': 'https://cfp2.jw-cdn.org/$at.epub'}}]}}}
                : [{'status': 404}]));
          }
          if (u.path != '/$at.epub') throw const NotOffered();
          bytes += to! - from! + 1;
          return Uint8List.sublistView(file, from, to + 1);
        });
    setUp(() {
      dir = Directory.systemTemp.createTempSync('shelf');
      file = epub();
      bytes = 0;
      online = true;
      at = 'w';
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('a file that jw.org put elsewhere is found again, and kept if it isn\'t', () async {
      final s = shelf(), v = await s.open('w|20251200');
      at = 'w_02';
      online = false;
      await expectLater(s.article(v, 101), throwsA(isA<ShelfError>()));
      expect((await shelf().open('w|20251200')).contents, hasLength(2));
      online = true;
      expect((await s.article(v, 101)).title, 'A Made-up Article');
      // And from then on at once.
      final w = await shelf().open('w|20251200');
      at = 'gone';
      online = false;
      expect((await shelf().article(w, 101)).title, 'A Made-up Article');
      await expectLater(shelf().article(w, 100), throwsA(isA<ShelfError>()));
      expect((await shelf().open('w|20251200')).contents, hasLength(2));
    });

    test('only what is read is fetched, and it opens again without a connection', () async {
      final s = shelf(), v = await s.open('w|20251200');
      expect(v.contents.map((c) => c.title), ['Table of Contents', 'A Made-up Article']);
      expect((await s.article(v, 101)).title, 'A Made-up Article');
      expect(bytes, lessThan(file.length));
      expect(await s.cover(v), base64Decode(cover));
      expect(v.place(101).key, 'w|20251200|0|||101||0');
      online = false;
      final again = shelf(), w = await again.open('w|20251200');
      expect((await again.article(w, 101)).blocks.length, 9);
      expect(again.has(w, 101), isTrue);
      expect(again.has(w, 100), isFalse);
      await again.clear();
      expect(await again.kept(), 0);
      await expectLater(again.open('w|20251200'), throwsA(isA<ShelfError>()));
      online = true;
      expect((await again.open('w|20251200')).name, 'The Watchtower');
    });

    test('this week\'s article is found by its date; what is missing is left out', () async {
      final w = await shelf().week(DateTime(2026, 2, 5));
      expect(w.map((x) => (x.name, x.publication, x.document)), [('Watchtower study', 'w|20251200', 101)]);
    });

    test('not offered, and never a strange path', () async {
      await expectLater(shelf().open('zz|0'), throwsA(isA<NotOffered>()));
      await expectLater(shelf().open('../x|0'), throwsA(isA<NotOffered>()));
    });

    test('the oldest goes when there is no more room', () async {
      final s = shelf()..room = 0, v = await s.open('w|20251200');
      await s.article(v, 101);
      await s.tidy();
      expect(s.has(v, 101), isFalse);
      expect((await shelf().open('w|20251200')).contents, isNotEmpty);
    });
  });

  test('the real thing: this week, a big book and a workbook', () async {
    final dir = Directory.systemTemp.createTempSync('shelf'), s = Shelf(dir.path);
    addTearDown(() => dir.deleteSync(recursive: true));
    final week = await s.week(DateTime(2026, 12, 29));
    expect(week.map((w) => w.name), ['Meeting workbook', 'Watchtower study']);
    for (final w in week) {
      final a = await s.article(await s.open(w.publication), w.document);
      // ignore: avoid_print
      print('${w.publication} ${a.id} ${a.title}: ${a.blocks.length} blocks, ${a.asides.length} asides');
      expect(a.blocks.where((b) => b.pid != null).length, greaterThan(10));
    }
    final read = await s.readings(DateTime(2025, 12, 29));
    expect(read.length, 9);
    expect(read[DateTime(2025, 12, 29)], 'ISAIAH 14-16');
    final book = await s.open('lff|0');
    expect(book.contents.length, greaterThan(60));
    expect((await s.cover(book)).length, greaterThan(10000));
    // ignore: avoid_print
    print('kept ${(await s.kept()) ~/ 1000} KB');
  }, skip: Platform.environment['ARK_BIBLE'] == null ? 'needs the internet: ARK_BIBLE=1' : false);
}
