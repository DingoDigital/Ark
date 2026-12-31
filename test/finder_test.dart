import 'package:ark/ark.dart';
import 'package:ark/finder.dart';
import 'package:ark/reader/seek.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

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
      final next = find.textContaining('3  ', findRichText: true).first;
      await t.ensureVisible(next);
      await settle(t);
      await t.tap(next);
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
    await t.tap(find.byType(Switch));
    await settle(t);
    await t.tap(find.byTooltip('Insert Genesis 1:4'));
    await settle(t);
    expect(shown().replaceAll('  ', ' '), 'See (Genesis 1:4) now');
    expect(ark.choice('link bubble', false), isTrue);
    expect(t.takeException(), isNull);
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
      await t.ensureVisible(find.text('Link a scripture'));
      await t.tap(find.text('Link a scripture').hitTestable());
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
