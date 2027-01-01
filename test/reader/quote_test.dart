import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/library.dart' show ArticlePage;
import 'package:ark/reader/article.dart';
import 'package:ark/reader/jwpub.dart';
import 'package:ark/reader/quote.dart';
import 'package:ark/reader/shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../app_test.dart' show phone;
import '../made_up_pubs.dart';
import '../try_ark.dart';

String said(PubCite c) => [c.publication, c.name, c.page == null ? '' : 'p${c.page}', c.part == null ? '' : 'n${c.part}', c.from == null ? '' : '${c.from}-${c.to}'].join(' ').trim();

void main() {
  test('publications named in a text', () {
    List<String> all(String t) => pubsIn(t).map(said).toList();
    expect(all('(w18.06 7 ¶16; w06 12/1 11 ¶2)'), ['w|20180600 w18.06 7 ¶16 p7  16-16', 'w|20061201 w06 12/1 11 ¶2 p11  2-2']);
    expect(all('w25.01 28-29 ¶11-12'), ['w|20250100 w25.01 28-29 ¶11-12 p28  11-12']);
    expect(all('See w18 June p. 7, par. 3 and g99 8/22 pp. 12-14.'), ['w|20180600 w18 June p. 7, par. 3 p7  3-3', 'g|19990822 g99 8/22 pp. 12-14 p12']);
    expect(all('(th study\u00a011) (lmd lesson\u00a01 point\u00a03) lfb lessons 52-53, it-1 400 ¶2'), ['th|0 th study 11  n11', 'lmd|0 lmd lesson 1 point 3  n1 3-3', 'lfb|0 lfb lessons 52-53  n52', 'it-1|0 it-1 400 ¶2 p400  2-2']);
    expect(all('cl chap. 5 ¶3-4; cl 56 ¶3'), ['cl|0 cl chap. 5 ¶3-4  n5 3-4', 'cl|0 cl 56 ¶3 p56  3-3']);
    expect(all('Song 138 and Prayer. sjj song 30. SONG 5'), ['sjj|0 Song 138  n138', 'sjj|0 sjj song 30  n30', 'sjj|0 Song 5  n5']);
    expect(all('be p. 52; ws18.05 4; km 1/95 p. 3'), ['be|0 be p. 52 p52', 'ws|20180500 ws18.05 4 p4', 'km|19950100 km 1/95 p. 3 p3']);
    expect(all('My file 0123456789ab, part 3 ¶4-5').single, contains('own-0123456789ab|0'));
    // Words and scriptures that only look like it.
    expect(all('It will be 3 days. The 4 th 11 of them. Song 2:3. w18.13 7. World 18.06 7. The Song of Solomon 1'), isEmpty);
  });

  test('however a publication is written', () {
    String one(String t) => pubsIn(t).map((c) => '${c.publication} ${c.page ?? ''} ${c.part ?? ''} ${c.from ?? ''}-${c.to ?? ''}'.replaceAll(RegExp(' +'), ' ')).join('; ');
    for (final t in ['w26 12/1 page 3', 'w26.12 pp. 3', 'w26.12 pg 3', 'W26.12 p 3', 'w2026.12 page 3', 'w26 Dec. p. 3', 'w26 December page 3', 'w26-12 p. 3', 'w26 no. 12 p. 3', 'The Watchtower, December 2026, page 3', 'Watchtower 12/1/2026 pg 3', '(The Watchtower (December 2026), p. 3)']) {
      expect(one(t), 'w|20261200 3 -', reason: t);
    }
    for (final t in ['w91 12/15 8 ¶2', 'w91 12/15 page 8, paragraph 2', 'w91 12/15 p 8 par 2', 'w91 Dec. 15 pg. 8 para. 2', 'w 12/15/91 p. 8 par. 2', 'The Watchtower, December 15, 1991, page 8, paragraph 2', 'Watchtower 12/15/91 p. 8 par 2', 'The Watchtower of December 15, 1991, page 8, par. 2']) {
      expect(one(t), 'w|19911215 8 2-2', reason: t);
    }
    expect(one('Awake! April 8, 1995, p. 3'), 'g|19950408 3 -');
    expect(one('g 10/07 pp. 3-5'), 'g|20071000 3 -');
    expect(one('Awake! No. 3 2018 page 5'), 'g|20181100 5 -');
    expect(one('Insight, volume 2, page 300'), 'it-2|0 300 -');
    expect(one('it-1 p 300'), 'it-1|0 300 -');
    expect(one('lff lesson 12 point 3'), 'lff|0 12 3-3');
    expect(one('Enjoy Life Forever! lesson 12 point 3'), 'lff|0 12 3-3');
    expect(one('LV chapter 5 paragraphs 3, 4'), 'lv|0 5 3-4');
    expect(one('the book “Bearing Thorough Witness” chap. 5 par 3'), 'bt|0 5 3-3');
    expect(pubsIn('rs pp. 251-4').single.pageTo, 254);
    expect(pubsIn('rs pp. 141, 155').single.pageTo, isNull);
    expect(pubsIn('rs pp. 141, 142').single.pageTo, 142);
    expect(pubsIn('w26.12 p. 14 and 3 others').single.name, 'w26.12 p. 14');
    for (final t in ['See page 3 of the book', 'my page 3 and we page 4', 'it page 3 is page 5', 'The road W26 12/1 is closed', 'I have 3 pages, 5 parts', 'They met on December 15, 1991, page after page', 'The G20 2026 page 3', 'so p. 4', 'Re chap. 18', 'w55 3 friends', 'w91 174', 'The watch tower stands, page 3']) {
      expect(one(t), isEmpty, reason: t);
    }
  });

  test('a Watchtower whose pages were counted on through the year', () {
    String one(String t) => pubsIn(t).map((c) => '${c.publication} ${c.page}').join('; ');
    for (final t in ['w55 174', 'w55 p. 174', 'w55.03 p. 174', 'The Watchtower, 1955, page 174', '1955 Watchtower, page 174', 'Watchtower 1955 page 174']) {
      expect(one(t), 'w|19550315 174', reason: t);
    }
    // 1950 had thinner issues until August.
    expect(issueWith(1950, 240), 'w|19500801');
    expect(issueWith(1950, 241), 'w|19500815');
    expect(issueWith(1950, 528), 'w|19501215');
    expect(issueWith(1951, 768), 'w|19511215');
    expect(issueWith(1977, 769), isNull);
    expect(issueWith(1978, 30), isNull);
    // "Page 7" of an issue that starts with 545.
    expect(asPrinted(pubsIn('w77 9/15 p. 7').single).page, 551);
    expect(asPrinted(pubsIn('w77 9/15 p. 551').single).page, 551);
    expect(asPrinted(pubsIn('w77 1/1 p. 7').single).page, 7);
    expect(asPrinted(pubsIn('w78 9/15 p. 7').single).page, 7);
  });

  test('a link is put on the words without changing them', () {
    const b = Block(BlockKind.text, pid: 3, runs: [Run('See '), Run('th', italic: true), Run(' study 11, and '), Run('Ps. 1:1', link: 'citation1'), Run('.')]);
    final l = linked(b, [(start: 4, end: 15, link: 'ref-0'), (start: 21, end: 28, link: 'ref-1')]);
    expect(l.text, b.text);
    expect([for (final r in l.runs) if (r.link != null) '${r.link}:${r.text}'], ['ref-0:th', 'ref-0: study 11', 'citation1:Ps. 1:1']);
    expect(l.pid, 3);
  });

  test('a page and a paragraph lead to the words', () async {
    final dir = Directory.systemTemp.createTempSync('ark'), shelf = madeUpShelf(dir.path);
    addTearDown(() => dir.deleteSync(recursive: true));
    final q = await shelf.find(pubsIn('w26.01 2 ¶1').single);
    expect((q.document, q.paragraph, q.title), (101, 7, 'A Made-up Article'));
    expect(q.blocks.map((b) => b.text), ['SOME words* stand here. (Ps. 1:1) And more.', 'A point']);
    await expectLater(shelf.find(pubsIn('w26.01 30 ¶1').single), throwsA(isA<ShelfError>()));
  });

  test('more pages, small issue numbers and the Watchtower for everyone', () {
    final c = pubsIn('w11 4/15 pp. 20, 21').single;
    expect((c.publication, c.page, c.pageTo), ('w|20110415', 20, 21));
    expect(PubCite.fromJson(c.toJson()).pageTo, 21);
    expect([for (final t in ['wp16.3 p. 6', 'wp18.2 4', 'g17.4 p. 5', 'g18.1 3', 'w11 6/1 p. 5', 'w07 6/1 p. 5']) pubsIn(t).single.publication],
        ['wp|20160500', 'wp|20180500', 'g|20170800', 'g|20180300', 'wp|20110601', 'w|20070601']);
  });

  test('an issue without an EPUB is read from its PDF, once', () async {
    final dir = Directory.systemTemp.createTempSync('ark'), file = pdf(), asked = <String>[];
    addTearDown(() => dir.deleteSync(recursive: true));
    final shelf = Shelf('${dir.path}/publications', get: (u, {from, to}) async {
      asked.add(u.queryParameters['fileformat'] ?? 'file');
      if (u.host != 'b.jw-cdn.org') return file;
      if (u.queryParameters['fileformat'] != 'PDF' || u.queryParameters['issue'] != '20110415') throw const NotOffered();
      return utf8.encode(jsonEncode({'pubName': 'A made-up issue', 'files': {'E': {'PDF': [{'filesize': file.length, 'file': {'url': 'https://cfp2.jw-cdn.org/w.pdf'}}]}}}));
    });
    final q = await shelf.find(pubsIn('w11 4/15 p. 1').single);
    expect((q.loose, q.title), (true, 'page 1'));
    expect(q.blocks.map((b) => b.text), contains(startsWith('Some made-up words stand here')));
    // The page after it stands around it.
    expect(q.blocks.map((b) => b.text), isNot(contains('KEEP GOING')));
    expect(q.article.blocks.map((b) => b.text), contains('KEEP GOING'));
    expect((await shelf.find(pubsIn('w11 4/15 pp. 1, 2').single)).blocks.map((b) => b.text), contains('KEEP GOING'));
    expect(asked.where((a) => a == 'file').length, 1, reason: 'kept');
    await expectLater(shelf.find(pubsIn('w11 4/15 p. 30').single), throwsA(isA<ShelfError>()));
    await expectLater(shelf.find(pubsIn('w06 12/1 11').single), throwsA(isA<NotOffered>()));
  });

  test('an issue only offered as .jwpub: its words are fetched and kept, a picture when it is shown', () async {
    JwPub.mix = mix;
    final dir = Directory.systemTemp.createTempSync('ark'), file = await jwpub(quotes: false), asked = <String>[];
    addTearDown(() {
      JwPub.mix = '';
      dir.deleteSync(recursive: true);
    });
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
    // For a cover in the Library its words aren't fetched. That there's none
    // is remembered.
    await expectLater(shelf().front('w|19911215'), throwsA(isA<NotOffered>()));
    expect(asked, ['EPUB', 'JWPUB']);
    expect(File('${dir.path}/publications/w-19911215/pub.db').existsSync(), isFalse);
    await expectLater(shelf().front('w|19911215'), throwsA(isA<NotOffered>()));
    expect(asked.length, 2);
    final first = shelf(), q = await first.find(pubsIn('w91 12/15 p. 7 ¶1').single);
    expect((q.document, q.title, q.loose), (1011, 'Made-up Article', false));
    expect(q.blocks.first.text, startsWith('SOME words'));
    final v = await first.open('w|19911215');
    expect((v.own, v.contents.length), (false, 2));
    expect((await first.picture(v, 'a.png')).length, greaterThan(20));
    // From then on without a connection, also the picture and the cover.
    online = false;
    final later = shelf();
    expect((await later.find(pubsIn('w91 12/15 p. 7 ¶1').single)).document, 1011);
    expect((await later.picture(await later.open('w|19911215'), 'a.png')).length, greaterThan(20));
    // Tidied away while open, it's fetched again.
    online = true;
    later.room = 0;
    await later.tidy();
    later.forget('nothing');
    expect((await later.open('w|19911215')).place(1011).document, 1011);
    expect(File('${dir.path}/publications/w-19911215/pub.db').existsSync(), isTrue);
  });

  testWidgets('a reference in a note opens in the floating box, and from there the article', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() => ark.save([(kind: 'note', id: 'a', fields: {'title': 'Reading', 'text': 'Read w26.01 2 ¶1 again.'})]));
    await settle(t);
    await t.ensureVisible(find.text('Reading').first);
    await settle(t);
    await t.tap(find.text('Reading').hitTestable().first);
    await settle(t);
    await t.tap(find.widgetWithIcon(InkWell, Icons.auto_stories_rounded).hitTestable().first);
    await settle(t, until: () => find.textContaining('stand here', findRichText: true).evaluate().isNotEmpty);
    expect(find.textContaining('stand here', findRichText: true), findsWidgets);
    await t.tap(find.byTooltip('Open the article'));
    await settle(t);
    expect(find.byTooltip('Open the article'), findsNothing);
    expect(t.widget<ArticlePage>(find.byType(ArticlePage)).paragraph, 7);
    expect(t.takeException(), isNull);
  });
}
