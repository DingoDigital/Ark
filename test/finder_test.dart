import 'package:ark/ark.dart';
import 'package:ark/bubble.dart' show BubbleView;
import 'package:ark/finder.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/loose.dart' show PieceBar;
import 'package:ark/notes.dart' show NotePage;
import 'package:ark/options.dart';
import 'package:ark/parts.dart' show Pill;
import 'package:ark/reader/seek.dart';
import 'package:ark/reading.dart' show RichView;
import 'package:ark/scripture.dart' show Cite;
import 'package:ark/reader/shelf.dart' show Telling;
import 'package:ark/rich.dart';
import 'package:ark/soft.dart';
import 'package:ark/verse_box.dart' show VerseBox;
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'made_up_pubs.dart' as pubs;
import 'try_ark.dart';

void main() {
  test('a place is understood however it is typed', () {
    (Set<String>, int?, int?, int?, int?, int?, String) read(String s) {
      final a = Asked.read(s);
      return (a.symbols, a.year, a.month, a.day, a.page, a.from, a.words);
    }

    final now = DateTime(2026, 12, 30);
    expect(read('watchtower 2017 page 14 paragraph 2').toString(), ({'w'}, 2017, null, null, 14, 2, '').toString());
    expect(read('w17.02 8 ¶2').toString(), ({'w'}, 2017, 2, null, 8, 2, '').toString());
    expect(read('awake april 8 1995 page 3').toString(), ({'g'}, 1995, 4, 8, 3, null, '').toString());
    expect(read('Insight Faith').toString(), ({'it'}, null, null, null, null, null, 'faith').toString());
    expect(read('rs 100').toString(), ({'rs'}, null, null, null, 100, null, '').toString());
    expect(Asked.read('w91 12/15').issues(now), ['w|19911215']);
    expect(Asked.read('watchtower 2017').issues(now).length, 12);
    expect(Asked.read('awake no 3 2018').issues(now), ['g|20180300']);
    expect(Asked.read('awake 2018 no 0').issues(now), hasLength(greaterThan(1))); // on the way to "no 01"
    expect(Asked.read('love').issues(now), isEmpty);
  });

  test('titles are found with half a word, or a letter wrong, the best first', () {
    final all = [Titled('w|19911215', 'What Does Subjection in Marriage Mean?', null), Titled('it|0', 'Marriage', 5), Titled('g|19950508', 'Coconut Crab', null)];
    expect(best(all, 'marriage').map((t) => t.title), ['Marriage', 'What Does Subjection in Marriage Mean?']);
    expect(best(all, 'subjecton marr').single.publication, 'w|19911215');
    expect(best(all, 'marriage crab'), isEmpty);
  });

  test('a list at the end of a year says which issue', () {
    String said(String s, int y, String line) => yearList(s, y, [line]).map((t) => '${t.publication} ${t.title}').join(', ');
    expect(said('g', 1995, 'Made-up Animals, 5/22'), 'g|19950522 Made-up Animals');
    expect(said('w', 2017, 'Do You Remember the Made-up One? Feb., June'), 'w|20170200 Do You Remember the Made-up One?, w|20170600 Do You Remember the Made-up One?');
    expect(said('w', 2010, 'Made-up Questions, 1/1'), 'wp|20100101 Made-up Questions');
    // A name that begins like a month, and an issue there never was.
    expect(said('w', 2010, 'Letters From San Marino'), isEmpty);
    expect(said('w', 1980, 'Made-up Report From Marseilles'), isEmpty);
  });

  Future<(Ark, Sheet)> note(WidgetTester t, Size size) async {
    final ark = await open(t, size, samples: false, bible: true);
    await t.runAsync(() => ark.savePage('s', title: 'S', text: 'Think of this'));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s')))).ignore();
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    final sheet = t.widget<SheetField>(find.byType(SheetField)).sheet;
    sheet.control.updateSelection(const TextSelection.collapsed(offset: 13), .local);
    await settle(t);
    return (ark, sheet);
  }

  Future<void> look(WidgetTester t, String words) async {
    await t.enterText(find.descendant(of: find.byType(LinkFinder), matching: find.byType(TextField)), words);
    await t.pump(const Duration(milliseconds: 200));
    await settle(t);
  }

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('a verse goes into a note, with its words or without (${size.width.toInt()})', (t) async {
      final (ark, sheet) = await note(t, size);
      Future<void> link() async {
        await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
        await settle(t);
      }

      await link();
      await look(t, 'gen 1:2');
      await t.tap(find.text('Genesis 1:2'));
      await settle(t);
      expect(find.text('Genesis 1:2'), findsOneWidget, reason: 'how it will be written');
      // One more verse is taken along.
      final next = find.textContaining('3  ', findRichText: true);
      await t.dragUntilVisible(next, find.descendant(of: find.byType(LinkFinder), matching: find.byType(CustomScrollView)), const Offset(0, -60));
      await settle(t);
      await t.tap(next.first);
      await settle(t);
      expect(find.text('Genesis 1:2, 3'), findsOneWidget);
      await t.tap(find.text('Insert'));
      await settle(t);
      final text = sheet.control.document.toPlainText().split('\n');
      expect(text.first, 'Think of this Genesis 1:2, 3');
      expect(text[1], startsWith('2 '));
      expect(ark.refs(text.first).single.to.toString(), isNotEmpty);
      // Then one without, straight from the list.
      await link();
      await look(t, 'gen 1:4');
      await t.tap(find.byType(Switch));
      await settle(t);
      await t.tap(find.byTooltip('Insert Genesis 1:4'));
      await settle(t);
      expect(sheet.control.document.toPlainText().trimRight().split('\n').last, 'Genesis 1:4');
      expect(find.byType(LinkFinder), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a paragraph of an article is found by its issue and linked', (t) async {
    final (ark, sheet) = await note(t, const Size(390, 844));
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    await look(t, 'watchtower february 2026');
    await t.tap(find.textContaining('See what').first);
    await settle(t, until: () => find.text('Choose an article').evaluate().isNotEmpty);
    await t.tap(find.text('A Made-up Article'));
    await settle(t, until: () => find.textContaining('SOME words').evaluate().isNotEmpty);
    await t.tap(find.textContaining('SOME words'));
    await settle(t);
    await t.tap(find.text('Insert'));
    // It looks up how the place is written first.
    await settle(t, until: () => sheet.control.document.toPlainText().trim() != 'Think of this');
    final text = sheet.control.document.toPlainText().split('\n');
    expect(ark.refs(text.first).length, 1, reason: text.first);
    expect(text[1], startsWith('SOME words'));
    expect(t.takeException(), isNull);
  });

  /// Where [word] stands in the line that has [line] in it.
  Offset word(WidgetTester t, String line, String word) {
    final p = t.renderObject<RenderParagraph>(find.descendant(of: find.byType(LinkFinder), matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(line))).first);
    final at = p.text.toPlainText().indexOf(word), b = p.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + word.length)).first;
    return p.localToGlobal(b.toRect().center);
  }

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('the quoted words are chosen one by one, and the reference stays at the paragraph (${size.width.toInt()})', (t) async {
      final (ark, sheet) = await note(t, size);
      await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
      await settle(t);
      await look(t, 'watchtower february 2026');
      await t.tap(find.textContaining('See what').first);
      await settle(t, until: () => find.text('Choose an article').evaluate().isNotEmpty);
      await t.tap(find.text('A Made-up Article'));
      await settle(t, until: () => find.textContaining('SOME words').evaluate().isNotEmpty);
      final line = t.renderObject<RenderParagraph>(find.descendant(of: find.textContaining('SOME words'), matching: find.byType(RichText)).first).text.toPlainText(), all = line.replaceFirst(RegExp(r'^\d+  '), '');
      final some = RegExp(r'\w+').allMatches(all).map((m) => m[0]!).toList();
      await t.tap(find.textContaining('SOME words'));
      await settle(t);
      String called() => t.widgetList<Text>(find.descendant(of: find.byType(LinkFinder), matching: find.byWidgetPredicate((w) => w is Text && w.maxLines == 2))).last.data!;
      await settle(t, until: () => called().isNotEmpty);
      final whole = called();
      // The second word, then the third: both, and the same reference.
      await t.tapAt(word(t, 'SOME words', some[1]));
      await settle(t);
      await t.tapAt(word(t, 'SOME words', some[2]));
      await settle(t);
      expect(find.text('All its words'), findsOneWidget);
      expect(called(), whole);
      await t.tap(find.text('Insert'));
      await settle(t, until: () => sheet.control.document.toPlainText().trim() != 'Think of this');
      final text = sheet.control.document.toPlainText().split('\n');
      expect(text.first, endsWith(whole));
      expect(ark.refs(whole), hasLength(1));
      expect(text[1], '${some[1]} ${some[2]}');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('words are drawn over, across verses, and all of them are one tap away', (t) async {
    final (ark, sheet) = await note(t, const Size(1280, 800));
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    await look(t, 'gen 1:2');
    await t.tap(find.text('Genesis 1:2'));
    await settle(t);
    final one = ark.bible!.chapter(1, 1)[2]!, two = ark.bible!.chapter(1, 1)[3]!, a = one.split(' ').last.replaceAll(RegExp(r'\W'), ''), b = two.split(' ').first;
    final g = await t.startGesture(word(t, 'for verse 2', a));
    await t.pump(const Duration(milliseconds: 700));
    await g.moveTo(word(t, 'for verse 3', b));
    await t.pump();
    await g.up();
    await settle(t);
    await t.tap(find.text('Insert'));
    await settle(t);
    final text = sheet.control.document.toPlainText().split('\n');
    // From the end of the one to the start of the other.
    expect(text.first, contains('Genesis 1:2b-3a'));
    expect(text[1], matches('^2 $a\\W* 3 $b\$'));
    expect(t.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('a note is moved onto words of an article, and back to its own (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() async {
        const at = Put(Place.verse(1, 1), block: [2, 2]);
        await ark.saveNote('n', title: 'Mine', text: 'Alpha', colour: 3, put: at.on(await ark.highlight(at, [[2, 2, 0, 2]], 3), 3));
      });
      t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => NotePage(ark: ark, id: 'n', note: ark.study.notes.single, quote: 'old words'))).ignore();
      await settle(t);
      Future<void> move() async {
        await t.tap(find.byTooltip('More to do').hitTestable().last);
        await t.pumpAndSettle();
        await t.tap(find.text('Move to another place'));
        await settle(t);
      }

      await move();
      expect(find.textContaining('Its highlight stays there.'), findsOneWidget);
      await look(t, 'watchtower february 2026');
      await t.tap(find.textContaining('See what').first);
      await settle(t, until: () => find.text('Choose an article').evaluate().isNotEmpty);
      await t.tap(find.text('A Made-up Article'));
      await settle(t, until: () => find.textContaining('SOME words').evaluate().isNotEmpty);
      await t.tap(find.textContaining('SOME words'));
      await settle(t);
      await t.tapAt(word(t, 'SOME words', 'words'));
      await settle(t);
      await t.tap(find.text('Put it here'));
      // First its highlight is stored; the note itself saves a moment after.
      await settle(t, until: () => ark.records.of('mark').length == 2);
      await t.pump(const Duration(seconds: 2));
      await settle(t, until: () => ark.study.notes.single.at?.document != null);
      final n = ark.study.notes.single, m = ark.records['mark/${n.mark}']!;
      expect((n.at!.symbol, n.paragraph != null, n.colour, n.text), ('w', true, 3, 'Alpha'));
      expect(((m['words']! as List).length, m['colour'], m['place']), (1, 3, n.at!.key));
      expect(ark.records.of('mark').where((m) => !m.gone), hasLength(2), reason: 'the old highlight stayed');
      expect(find.text('words', findRichText: true), findsWidgets);

      await move();
      await t.tap(find.text('On its own'));
      await settle(t);
      await t.pump(const Duration(seconds: 2));
      await settle(t, until: () => ark.study.notes.single.at == null);
      expect((ark.study.notes.single.at, ark.study.notes.single.mark, ark.study.notes.single.colour), (null, null, 3));
      expect(ark.records.of('mark').where((m) => !m.gone), hasLength(2));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the same window puts a bubble in, and turns a written reference into one', (t) async {
    final (ark, sheet) = await note(t, const Size(1280, 800));
    Future<void> open_() async {
      await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
      await settle(t);
    }

    String shown() => Rich.ops(sheet.control.document.toDelta().toJson()).lines.map((l) => [for (final p in l.pieces) p.part is Bubble ? '(${p.text})' : p.text].join()).join('|');
    await open_();
    await look(t, 'gen 1:2');
    await t.tap(find.text('As a bubble'));
    await settle(t);
    await t.tap(find.byTooltip('Insert Genesis 1:2'));
    await settle(t);
    expect(shown().split('|').first.trim(), startsWith('Think of this(Genesis 1:2)'));
    expect(sheet.control.document.toPlainText().split('\n').length, greaterThan(2), reason: 'its words are under it');
    // As words again, then the cursor on what was written makes a bubble of it.
    sheet.control.replaceText(0, sheet.control.document.length - 1, 'See Genesis 1:4 now', const TextSelection.collapsed(offset: 8));
    await settle(t);
    await open_();
    await settle(t);
    expect(find.text('Editing Genesis 1:4'), findsOneWidget);
    await t.tap(find.text('As a bubble'));
    await settle(t);
    await t.tap(find.text('Change it'));
    await settle(t);
    expect(shown().replaceAll('  ', ' '), 'See (Genesis 1:4) now');
    expect(ark.choice('link bubble', false), isTrue);
    expect(t.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('a reference is edited where it is: a verse, with the ways up (${size.width.toInt()})', (t) async {
      final (_, sheet) = await note(t, size);
      final c = sheet.control;
      Future<void> edit(String words, int at) async {
        c.replaceText(0, c.document.length - 1, words, TextSelection.collapsed(offset: at));
        await settle(t);
        await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
        await settle(t);
      }

      await edit('See Genesis 1:4 now', 8);
      // Right at it, and nothing would change yet.
      expect(find.text('Editing Genesis 1:4'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      // The words go under it, and the link stays as it's written.
      await t.tap(find.textContaining('its words', skipOffstage: false).last);
      await settle(t);
      await t.tap(find.text('Add the quote'));
      await settle(t);
      var text = c.document.toPlainText().split('\n');
      expect(text.first, 'See Genesis 1:4 now');
      expect(text[1], contains('for verse 4'));
      // Up to the book, another chapter, and it takes its place.
      await edit('See Genesis 1:4 now', 8);
      await t.tap(find.text('Genesis'));
      await settle(t);
      expect(find.text('Choose a chapter'), findsOneWidget);
      await t.tap(find.text('2'));
      await settle(t);
      await t.ensureVisible(find.descendant(of: find.byType(LinkFinder), matching: find.textContaining('for verse 3,', findRichText: true)).first);
      await settle(t);
      await t.tap(find.descendant(of: find.byType(LinkFinder), matching: find.textContaining('for verse 3,', findRichText: true)).first);
      await settle(t);
      expect(find.text('It was Genesis 1:4'), findsOneWidget);
      await t.tap(find.text('Change it'));
      await settle(t);
      expect(c.document.toPlainText().split('\n').first, 'See Genesis 2:3 now');
      // And all the way up, to another book.
      await edit('See Genesis 1:4 now', 8);
      await t.tap(find.descendant(of: find.byType(LinkFinder), matching: find.text('Bible')));
      await settle(t);
      expect(find.text('Exodus'), findsOneWidget);
      await t.tap(find.text('Back to it'));
      await settle(t);
      expect(find.text('Done'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a reference to an article gets its paragraph, or only the words (${size.width.toInt()})', (t) async {
      final (ark, sheet) = await note(t, size);
      final c = sheet.control, name = (await t.runAsync(() async {
        final v = await ark.shelf.full('w|20260200'), at = v.contents.firstWhere((e) => e.title.contains('A Made-up Article'));
        return Written.all('w|20260200', await ark.shelf.article(v, at.document), at.title, const []).first;
      }))!;
      expect(ark.refs(name), hasLength(1), reason: name);
      Future<void> edit() async {
        c.replaceText(0, c.document.length - 1, 'See $name now', const TextSelection.collapsed(offset: 6));
        await settle(t);
        await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
        await settle(t, until: () => find.textContaining('SOME words').evaluate().isNotEmpty);
      }

      await edit();
      expect(find.text('Editing $name'), findsOneWidget);
      await t.tap(find.textContaining('SOME words'));
      await settle(t, until: () => find.text('Change it').evaluate().isNotEmpty);
      await t.tap(find.text('Leave the link, only add the words'));
      await settle(t);
      var text = c.document.toPlainText().split('\n');
      expect(text.first, 'See $name now');
      expect(text[1], contains('SOME words'));
      await edit();
      await t.tap(find.textContaining('SOME words'));
      await settle(t, until: () => find.text('Change it').evaluate().isNotEmpty);
      await t.tap(find.text('Change it'));
      await settle(t);
      text = c.document.toPlainText().split('\n');
      expect(text.first, isNot('See $name now'));
      expect(ark.refs(text.first), hasLength(1));
      expect(text.first, endsWith(' now'));
      // Up: the issue, the year, the magazine.
      await edit();
      await t.tap(find.text('February'));
      await settle(t, until: () => find.text('Choose an article').evaluate().isNotEmpty);
      await t.tap(find.text('2026'));
      await settle(t);
      expect(find.textContaining('December 2026'), findsWidgets);
      await t.tap(find.text('The Watchtower').first);
      await settle(t);
      expect(find.text('2025'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('while reading, holding a reference or a bubble edits it, and the other one of that name stays', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, bible: true);
    await t.runAsync(() async {
      final r = Rich.ops([{'insert': 'Genesis 1:2 and Genesis 1:2 and '}, {'insert': const Bubble(Cite(1, 1, [(4, 4)], 0, 0)).op}, {'insert': ' or Genesis 1:6\n'}]);
      await ark.savePage('s', title: 'S', text: r.text, rich: r.kept);
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s')))).ignore();
    await settle(t);
    String now() => ark.study.page('s')!.text.split('\n').first;
    Future<void> verse(Offset at, String tap) async {
      final g = await t.startGesture(at);
      await t.pump(const Duration(milliseconds: 700));
      await g.up();
      await settle(t);
      await t.tap(find.text('Edit the reference'));
      await settle(t);
      final row = find.descendant(of: find.byType(LinkFinder), matching: find.textContaining('for verse $tap,', findRichText: true));
      await t.dragUntilVisible(row, find.descendant(of: find.byType(LinkFinder), matching: find.byType(CustomScrollView)), const Offset(0, -60));
      await t.ensureVisible(row);
      await settle(t);
      await t.tap(row);
      await settle(t);
      await t.tap(find.text('Change it'));
      await t.pump(const Duration(seconds: 3));
      await settle(t);
    }

    final p = t.renderObject<RenderParagraph>(find.descendant(of: find.byType(RichView), matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('Genesis 1:2 and'))).first);
    // The patch behind each is behind its own words, also after a bubble.
    final soft = t.renderObject<RenderSoft>(find.descendant(of: find.byType(RichView), matching: find.byType(Soft)).first), drawn = p.text.toPlainText();
    expect(soft.at.map((a) => drawn.substring(a.$1, a.$2)), ['Genesis 1:2', 'Genesis 1:2', 'Genesis 1:6']);
    await verse(p.localToGlobal(p.getBoxesForSelection(const TextSelection(baseOffset: 18, extentOffset: 22)).first.toRect().center), '3');
    expect(now(), startsWith('Genesis 1:2 and Genesis 1:2, 3 and'));
    await verse(t.getCenter(find.byType(BubbleView).first), '5');
    expect(now(), contains('Genesis 1:4, 5'));
    expect(t.takeException(), isNull);
  });

  testWidgets('before anything is typed: what was used lately, each publication once', (t) async {
    final (ark, _) = await note(t, const Size(390, 844));
    Place at(int document, [int issue = 20260200]) => Place(symbol: 'w', issue: issue, language: 0, document: document);
    Future<void> put(VoidCallback does) => t.runAsync(() async {
          does();
          await Future<void>.delayed(const Duration(milliseconds: 60));
        });
    await put(() => ark.reads(const Place.verse(19, 23), 'Psalms 23'));
    await put(() => ark.reads(at(201, 20250100), 'An Older One'));
    // Right after each other: none is forgotten, and the order stays.
    await put(() {
      for (final (d, name) in const [(101, 'First'), (102, 'Second'), (103, 'Third'), (104, 'Fourth')]) {
        ark.reads(at(d), name);
      }
    });
    await t.runAsync(() async {
      for (var i = 0; i < 200 && ark.reading.length < 6; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect([for (final r in ark.reading) r.title], ['Fourth', 'Third', 'Second', 'First', 'An Older One', 'Psalms 23']);
    // Just linked: that's what comes first then.
    await put(() => ark.links(at(201, 20250100), 'An Older One', 'w25.01 2'));
    await put(() => ark.links(const Place.verse(45, 12), 'Romans 12', 'Romans 12:2'));
    await t.runAsync(() async {
      for (var i = 0; i < 200 && ark.linked.length < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    final older = find.text('The Watchtower, January 2025'), newer = find.text('The Watchtower, February 2026');
    expect([older, newer].map((f) => f.evaluate().length), [1, 1]);
    expect(t.getTopLeft(older).dy, lessThan(t.getTopLeft(newer).dy));
    expect(find.text('An Older One'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Linked')), findsOneWidget);
    expect(find.text('First'), findsNothing); // the last three are enough
    expect(find.text('Romans 12:2'), findsOneWidget);
    expect(find.text('Psalms 23'), findsOneWidget);
    expect(find.text('You can type'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a sentence is found, and opens at the paragraph that says it', (t) async {
    final (ark, sheet) = await note(t, const Size(390, 844));
    await t.runAsync(() => ark.shelf.lookInto('w|20260200'));
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    await look(t, 'some words stand here and more');
    await settle(t, until: () => find.text('Where it says that').evaluate().isNotEmpty);
    await t.tap(find.textContaining('SOME words', findRichText: true).first);
    // That paragraph is taken already: nothing to look for again.
    await settle(t, until: () => find.textContaining('¶1').evaluate().isNotEmpty);
    await t.tap(find.text('Insert'));
    await settle(t, until: () => sheet.control.document.toPlainText().trim() != 'Think of this');
    expect(sheet.control.document.toPlainText(), contains('SOME words'));
    // And what else can be looked into.
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    await look(t, 'words that nobody ever wrote');
    final more = find.text('Look for this sentence in more');
    await t.ensureVisible(more);
    await t.tap(more);
    await settle(t, until: () => find.textContaining('to get, about').evaluate().isNotEmpty);
    expect(find.text('The Watchtower 2020s'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('one\'s own file is found by its name and by its words, and linked without its name', (t) async {
    final (ark, sheet) = await note(t, const Size(390, 844));
    final key = (await t.runAsync(() => ark.addOwn('A Made-up Booklet.pdf', pubs.pdf())))!;
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    await t.scrollUntilVisible(find.text('My files'), 80, scrollable: find.descendant(of: find.byType(LinkFinder), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)).last);
    await t.tap(find.text('My files'));
    await settle(t);
    expect(find.text('A Made-up Booklet'), findsOneWidget);
    await t.tap(find.byTooltip('Back to the results'));
    await settle(t);
    await look(t, 'booklet');
    await t.tap(find.text('As a bubble'));
    await settle(t);
    await t.tap(find.text('A Made-up Booklet').first);
    await settle(t, until: () => find.textContaining('Choose an article').evaluate().isNotEmpty || find.textContaining('Some made-up').evaluate().isNotEmpty);
    if (find.textContaining('Some made-up').evaluate().isEmpty) {
      await t.tap(find.textContaining('1').first);
      await settle(t, until: () => find.textContaining('Some made-up').evaluate().isNotEmpty);
    }
    await t.tap(find.textContaining('Some made-up').first);
    await settle(t);
    await t.tap(find.text('Insert'));
    await settle(t, until: () => sheet.control.document.toDelta().toJson().toString().contains('own-'));
    final kept = sheet.control.document.toDelta().toJson().toString();
    expect(kept, contains(key));
    expect(kept, isNot(contains('Booklet.pdf')));
    expect(kept, contains('From a file of mine'));
    // On this device it's called what it's called.
    expect(find.descendant(of: find.byType(BubbleView), matching: find.text('A Made-up Booklet')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('every year of a magazine can be chosen, and its issues', () {
    final now = DateTime(2026, 12, 30);
    expect(yearsOf('w', now).last, 1950);
    expect(yearsOf('g', now).last, 1970);
    expect(issuesIn('w', 1979, now), hasLength(24));
    expect(issuesIn('w', 1979, now), containsAll(['w|19790101', 'w|19791215']));
    expect([for (final t in ['lff 5', 'yearbook 1979', 'daily text 2024', 'km 1995']) Asked.read(t).symbols.single], ['lff', 'yb79', 'es24', 'km']);
    expect(Asked.read('lff 5').loose, isTrue);
  });

  for (final size in const [Size(390, 844), Size(820, 1180), Size(1180, 820)]) {
    testWidgets('the menu over chosen words links a scripture, clear of the buttons and the keyboard (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() => ark.savePage('p', title: 'Made up', text: 'Some made-up words\n', rich: null));
      t.view.viewPadding = t.view.padding = FakeViewPadding(top: 24 * t.view.devicePixelRatio, bottom: 48 * t.view.devicePixelRatio);
      t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('p')))).ignore();
      await settle(t);
      final e = find.byType(QuillEditor).hitTestable();
      if (e.evaluate().isEmpty) {
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
      }
      await t.longPressAt(t.getTopLeft(find.byType(QuillEditor)) + const Offset(20, 12));
      await settle(t);
      await t.ensureVisible(find.text('Link a reference'));
      await t.tap(find.text('Link a reference').hitTestable());
      await settle(t);
      final box = find.byType(LinkFinder);
      expect(box, findsOneWidget);
      double low() => t.getRect(box).bottom;
      expect(low(), lessThanOrEqualTo(size.height - 48));
      t.view.viewInsets = FakeViewPadding(bottom: 320 * t.view.devicePixelRatio);
      t.view.padding = FakeViewPadding(top: 24 * t.view.devicePixelRatio);
      await settle(t);
      expect(low(), lessThanOrEqualTo(size.height - 320));
      expect(t.getRect(box).top, greaterThanOrEqualTo(24));
    });
  }

  testWidgets('the right button on a reference gives one menu, with Open first; the left one only opens', (t) async {
    final was = deskMenus;
    deskMenus = true;
    addTearDown(() => deskMenus = was);
    final ark = await open(t, const Size(1280, 800), samples: false, bible: true);
    await t.runAsync(() async {
      final r = Rich.ops([{'insert': 'Some words and Genesis 1:2 and '}, {'insert': const Bubble(Cite(1, 1, [(4, 4)], 0, 0)).op}, {'insert': ' at the end\n'}]);
      await ark.savePage('s', title: 'S', text: r.text, rich: r.kept);
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s')))).ignore();
    await settle(t);
    List<String> menu() => [for (final o in t.widgetList<MenuCard>(find.byType(MenuCard)).expand((m) => m.all)) if (o is Opt) o.name];
    Future<void> click(Offset at, int button) async {
      final g = await t.startGesture(at, kind: PointerDeviceKind.mouse, buttons: button);
      await t.pump(const Duration(milliseconds: 40));
      await g.up();
      await settle(t);
      await t.pump(const Duration(milliseconds: 400));
      await settle(t);
    }

    Future<void> away() async {
      await click(const Offset(640, 700), kPrimaryButton);
      expect(find.byType(MenuCard), findsNothing);
      expect(find.byType(Pill).hitTestable().evaluate().where((e) => (e.widget as Pill).text.startsWith('Open ')), isEmpty);
    }

    // Read.
    final p = t.renderObject<RenderParagraph>(find.descendant(of: find.byType(RichView), matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('Genesis 1:2 and'))).first);
    await click(p.localToGlobal(p.getBoxesForSelection(const TextSelection(baseOffset: 17, extentOffset: 20)).first.toRect().center), kSecondaryButton);
    expect(find.byType(MenuCard), findsOneWidget);
    expect((menu().first, menu().contains('Edit the reference')), ('Open', true));
    await t.tap(find.text('Open').hitTestable());
    await settle(t);
    expect(find.byType(VerseBox), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(VerseBox), matching: find.byIcon(Icons.close_rounded)));
    await settle(t);

    // Written in, whatever is chosen elsewhere.
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    final sheet = t.widget<SheetField>(find.byType(SheetField)).sheet, e = sheet.editor.currentState!.renderEditor;
    Offset at(int n) => e.localToGlobal(e.getLocalRectForCaret(TextPosition(offset: n)).center) + const Offset(2, 0);
    for (final chosen in [const TextSelection.collapsed(offset: 2), const TextSelection(baseOffset: 0, extentOffset: 4)]) {
      sheet.control.updateSelection(chosen, ChangeSource.local);
      await settle(t);
      await click(at(19), kSecondaryButton);
      expect(find.byType(MenuCard), findsOneWidget);
      expect(find.byType(Pill).evaluate().where((e) => (e.widget as Pill).text.startsWith('Open ')), isEmpty, reason: 'one menu, not two');
      expect(menu().first, 'Open');
      expect(menu(), containsAll(['Paste', 'Select all', 'Edit the reference']));
      expect(menu(), isNot(contains('Link a reference')));
      await away();
    }
    await click(at(19), kSecondaryButton);
    await t.tap(find.text('Edit the reference').hitTestable());
    await settle(t);
    expect(find.text('Editing Genesis 1:2'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    await click(at(19), kSecondaryButton);
    await t.tap(find.text('Open').hitTestable());
    await settle(t);
    expect(find.byType(VerseBox), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(VerseBox), matching: find.byIcon(Icons.close_rounded)));
    await settle(t);

    // The left button only offers to open it.
    await click(at(19), kPrimaryButton);
    expect(find.byType(MenuCard), findsNothing);
    expect([for (final p in t.widgetList<Pill>(find.byType(Pill))) p.text], allOf(contains('Open Genesis 1:2'), isNot(contains('Edit'))));
    await away();

    // Away from a reference the menu is what it was.
    await click(at(7), kSecondaryButton);
    expect(menu(), isNot(anyOf(contains('Open'), contains('Edit the reference'))));
    await away();

    // A bubble: one menu too.
    await click(t.getCenter(find.descendant(of: find.byType(SheetField), matching: find.byType(BubbleView)).first), kSecondaryButton);
    expect((find.byType(MenuCard).evaluate().length, find.byType(PieceBar).evaluate().length), (1, 0));
    expect((menu().first, menu().contains('Edit the reference')), ('Open', true));
    await away();
    await click(t.getCenter(find.descendant(of: find.byType(SheetField), matching: find.byType(BubbleView)).first), kPrimaryButton);
    expect(find.descendant(of: find.byType(PieceBar), matching: find.text('Edit')), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('a tap beside the finder closes it at once, however deep; back goes up one step (${size.width.toInt()})', (t) async {
      await note(t, size);
      final box = find.byType(LinkFinder);
      Future<void> deep() async {
        await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
        await settle(t);
        await look(t, 'Genesis 1');
        await t.tap(find.descendant(of: box, matching: find.textContaining('Genesis 1', findRichText: true)).last);
        await settle(t);
        expect(find.descendant(of: box, matching: find.byIcon(Icons.arrow_back_rounded)), findsOneWidget);
      }

      await deep();
      await t.binding.handlePopRoute();
      await settle(t);
      expect(box, findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(box, findsNothing);
      await deep();
      await t.tapAt(const Offset(12, 40));
      await settle(t);
      expect(box, findsNothing);
      expect(find.byType(SheetField), findsOneWidget);
    });
  }

  testWidgets('Ctrl+K opens the finder, and Esc closes it', (t) async {
    final (_, _) = await note(t, const Size(1280, 800));
    t.widget<SheetField>(find.byType(SheetField)).sheet.focus.requestFocus();
    await settle(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(t);
    expect(find.byType(LinkFinder), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(find.byType(LinkFinder), findsNothing);
    expect(find.byType(SheetField), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('word by word, the cursor stops at the end of the text', (t) async {
    final (_, sheet) = await note(t, const Size(1280, 800));
    Future<void> right({bool shift = false}) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump();
    }

    // It only went to the top where there was more than one paragraph.
    sheet.focus.requestFocus();
    final c = sheet.control..replaceText(0, 13, 'One.\nThink of this', const TextSelection.collapsed(offset: 0));
    await t.pump();
    final at = <int>[];
    for (var i = 0; i < 7; i++) {
      await right();
      at.add(c.selection.extentOffset);
    }
    expect(at, [3, 4, 10, 13, 18, 18, 18]);
    c.updateSelection(const TextSelection.collapsed(offset: 14), .local);
    await right(shift: true);
    await right(shift: true);
    expect((c.selection.baseOffset, c.selection.extentOffset), (14, 18));
    // And taking away to the right at the end takes nothing.
    c.updateSelection(const TextSelection.collapsed(offset: 18), .local);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect((c.document.toPlainText(), c.selection.extentOffset), ('One.\nThink of this\n', 18));
  });
}
