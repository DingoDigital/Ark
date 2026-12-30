import 'package:ark/ark.dart';
import 'package:ark/beside.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/passages.dart';
import 'package:ark/under.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

void main() {
  Future<Ark> chapter(WidgetTester t, Size size) async {
    final ark = await open(t, size, samples: false, bible: true);
    await t.runAsync(() async {
      for (final (v, lines) in const [(1, 20), (2, 1), (5, 1)]) {
        await ark.saveNote('n$v', title: 'Note on $v', text: [for (var i = 0; i < lines; i++) 'Line $i of it'].join('\n'), put: Put(const Place.verse(5, 6), block: [2, v]));
      }
    });
    Go.of(t.element(find.byType(Scaffold).last)).verse(5, 6);
    await settle(t);
    return ark;
  }

  Finder verse(int v) => find.bySemanticsLabel('Verse $v, write a note');
  Finder words(String w) => find.textContaining(w, findRichText: true);
  Future<void> press(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await settle(t);
    await t.tap(f.hitTestable().first);
    await settle(t);
  }

  double top(WidgetTester t, Finder f) => t.getTopLeft(f).dy;

  testWidgets('notes beside the text never open a gap in it, nor lie on each other', (t) async {
    await chapter(t, const Size(1280, 800));
    final steps = [for (var v = 2; v <= 7; v++) top(t, verse(v)) - top(t, verse(v - 1))];
    expect(steps[0], steps[1], reason: 'no gap after a verse with a long note');
    expect(steps[4], steps[3]);
    final one = t.getRect(find.byType(Fold).at(0)), two = t.getRect(find.byType(Fold).at(1));
    expect(one.height, lessThan(230), reason: 'a long note is folded');
    expect(two.top, greaterThan(one.bottom));
    await press(t, find.bySemanticsLabel('Show the whole note'));
    await settle(t);
    expect(t.getRect(find.byType(Fold).at(0)).height, greaterThan(400));
    expect([for (var v = 2; v <= 7; v++) top(t, verse(v)) - top(t, verse(v - 1))], steps, reason: 'the text stays');
    await press(t, find.bySemanticsLabel('Show less of this note'));
    await settle(t);
    expect(t.getRect(find.byType(Fold).at(0)).height, one.height);
  });

  testWidgets('without the notes the text is in the middle, and one can still be written', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await press(t, find.byTooltip('Hide the notes'));
    await settle(t);
    expect((words('Note on 1').evaluate().length, ark.notesShown), (0, false));
    final page = t.getRect(find.byType(Passages)), line = t.getRect(find.bySemanticsLabel('Verse 1, write a note'));
    expect(line.left - page.left, greaterThan(100));
    await press(t, find.bySemanticsLabel('Verse 3, write a note'));
    await settle(t);
    expect(find.byType(NoteForm), findsOneWidget);
    expect(t.getRect(find.bySemanticsLabel('Verse 1, write a note')).left, line.left);
    await press(t, find.byTooltip('Done'));
    await settle(t);
    await press(t, find.byTooltip('Show the notes'));
    await settle(t);
    expect(words('Note on 1'), findsOneWidget);
  });

  for (final (name, size) in const [('a window', Size(1280, 800)), ('a phone on its side', Size(844, 390)), ('a phone', Size(390, 844))]) {
    testWidgets('a note goes on with the whole screen on $name, and comes back', (t) async {
      final ark = await chapter(t, size);
      await press(t, words('Note on 2'));
      await settle(t);
      var q = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
      q.replaceText(0, 0, 'More. ', const TextSelection.collapsed(offset: 6));
      await t.pump();
      await press(t, find.byTooltip('Write on the whole screen'));
      await settle(t);
      expect(find.byKey(const ValueKey('tab Bible')), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      q = t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control;
      expect((q.document.toPlainText(), q.selection.baseOffset), ('More. Line 0 of it\n', 6));
      expect(t.getSize(find.byType(SheetField).hitTestable()).width, greaterThan(size.width - 60));
      q.replaceText(6, 0, 'And more. ', const TextSelection.collapsed(offset: 16));
      await t.pump();
      await t.binding.handlePopRoute();
      await settle(t, until: () => ark.study.notes.any((n) => n.text.contains('And more')));
      expect(ark.study.notes.firstWhere((n) => n.id == 'n2').text, 'More. And more. Line 0 of it');
      expect(find.byType(size.width >= 720 ? InkWell : NavigationBar), findsWidgets);
      expect(find.byType(Passages), findsOneWidget);
    });
  }

  testWidgets('a new note takes its verse along to the whole screen', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await press(t, find.bySemanticsLabel('Verse 7, write a note'));
    await settle(t);
    await press(t, find.byTooltip('Write on the whole screen'));
    await settle(t);
    t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control.replaceText(0, 0, 'New', const TextSelection.collapsed(offset: 3));
    await t.pump();
    await press(t, find.text('Back to the text'));
    await settle(t, until: () => ark.study.notes.length == 4);
    final n = ark.study.notes.firstWhere((n) => n.text == 'New');
    expect((n.book, n.chapter, n.verse), (5, 6, 7));
  });

  testWidgets('a red line can be put right or learned, and a scripture opens from the words', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await t.runAsync(() async {
      while (!ark.words.ready) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await press(t, words('Note on 5'));
    await settle(t);
    final q = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
    q.replaceText(0, 0, 'recieve\nblorptin\nDeuteronomy 12:5\n', const TextSelection.collapsed(offset: 34));
    await settle(t);
    Future<void> tap(int line) async {
      final r = t.getRect(find.byType(Underlined));
      await t.tapAt(r.topLeft + Offset(40, r.height / 4 * (line + .5)));
      await t.pumpAndSettle();
    }

    await tap(0);
    await press(t, find.text('receive'));
    await settle(t);
    expect(q.document.toPlainText(), startsWith('receive\nblorptin'));
    await tap(1);
    await press(t, find.text('Add to dictionary'));
    await settle(t, until: () => ark.words.mine.isNotEmpty);
    expect(ark.words.mine, ['blorptin']);
    expect(ark.records['setting/word:blorptin']?['on'], true, reason: 'goes to every device');
    await tap(2);
    await press(t, find.text('Open Deuteronomy 12:5'));
    await settle(t);
    expect(find.textContaining('verse 5', findRichText: true), findsWidgets);
  });

  testWidgets('plain mistakes go right by themselves only when that is on', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await t.runAsync(() async {
      while (!ark.words.ready) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await ark.choose('fix spelling', true);
    });
    await press(t, words('Note on 5'));
    await settle(t);
    final q = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
    var at = 0;
    Future<void> type(String s) async {
      for (final c in s.split('')) {
        q.replaceText(at, 0, c, TextSelection.collapsed(offset: at + 1));
        at = q.selection.baseOffset;
        await t.pump();
      }
    }

    await type('teh colour ');
    expect(q.document.toPlainText(), startsWith('the colour '));
    q.undo();
    await t.pump();
    expect(q.selection.isValid, true);
    await settle(t);
  });
}
