import 'package:ark/ark.dart';
import 'package:ark/beside.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/notes.dart';
import 'package:ark/options.dart' show WordMenu;
import 'package:ark/passages.dart';
import 'package:ark/under.dart';
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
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

  testWidgets('read, it is one field, and the text waits at its end; written in, each side scrolls by itself', (t) async {
    final ark = await open(t, const Size(1280, 800), samples: false, bible: true);
    await t.runAsync(() async {
      for (var v = 1; v <= 25; v++) {
        await ark.saveNote('n$v', title: 'Note on $v', text: [for (var i = 0; i < 5; i++) 'Line $i of $v'].join('\n'), put: Put(const Place.verse(5, 6), block: [2, v]));
      }
    });
    Go.of(t.element(find.byType(Scaffold).last)).verse(5, 6);
    await settle(t);
    final page = t.getRect(find.byType(Passages)), left = page.topLeft + const Offset(200, 300), right = page.topRight + const Offset(-200, 300);
    final f = t.renderObject<RenderBeside>(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Field'));
    double text() => top(t, verse(1));
    double notes() => top(t, words('Note on 1').first);
    Future<void> wheel(Offset at, double by) async {
      final m = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
      await t.sendEventToBinding(m.scroll(Offset(0, by)));
      await t.pumpAndSettle();
    }

    expect(f.most, greaterThan(f.textMost + 500), reason: 'the notes are longer');
    final (t0, n0) = (text(), notes());
    // Together, whichever side the pointer is on.
    await wheel(right, 60);
    expect((text() - t0, notes() - n0), (-60, -60));
    await wheel(left, 60);
    expect((text() - t0, notes() - n0), (-120, -120));
    // The text stops at its end; the notes go on to theirs.
    await wheel(left, 20000);
    expect(text() - t0, closeTo(-f.textMost, .01));
    expect(notes() - n0, closeTo(-f.most, .01));
    final last = t.getRect(find.byType(Fold).last);
    expect(page.bottom - last.bottom, inInclusiveRange(20, 60), reason: 'nothing empty after the last one');
    // Opening one moves neither side.
    final (t1, l1) = (text(), top(t, words('Note on 25').first));
    await press(t, words('Note on 25'));
    expect(text(), closeTo(t1, 1));
    expect(top(t, find.byType(NoteForm)), closeTo(l1, 30));
    // Apart: each by itself, and the wheel never goes over to the other.
    final form = top(t, find.byType(NoteForm));
    await wheel(left, -200);
    expect(text() - t1, closeTo(200, 1));
    expect(top(t, find.byType(NoteForm)), form);
    await wheel(right, -150);
    expect(text() - t1, closeTo(200, 1));
    expect(top(t, find.byType(NoteForm)) - form, closeTo(150, 1));
    await wheel(right, 9000);
    await wheel(right, 9000);
    expect(text() - t1, closeTo(200, 1));
    // The cursor at the end is kept on the screen, and the text stays.
    t.widget<SheetField>(find.byType(SheetField)).sheet.focus.requestFocus();
    await t.pumpAndSettle();
    final q = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
    q.replaceText(q.document.length - 1, 0, '\nmore' * 40, TextSelection.collapsed(offset: q.document.length - 1 + 200));
    await t.pumpAndSettle();
    expect(text() - t1, closeTo(200, 1));
    expect(t.getRect(find.byType(SheetField)).bottom, lessThan(page.bottom + 5));
    // Done: one field again.
    await wheel(right, 500);
    await t.tap(find.byTooltip('Close').hitTestable().first);
    await settle(t);
    await t.pumpAndSettle();
    expect(find.byType(NoteForm), findsNothing);
    expect(words('Note on 25').hitTestable(), findsWidgets, reason: 'what was written is still there');
    final (t2, n2) = (text(), notes());
    await wheel(left, -5000);
    expect(notes() - n2, greaterThan(text() - t2 - .01));
    expect(text(), closeTo(t0, .01));
    expect(notes(), closeTo(n0, .01));
    expect(t.takeException(), isNull);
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
    await press(t, find.byTooltip('Close'));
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
      // Ark's own bar stays where it is, under the page: nothing behind it moves.
      expect(find.byKey(const ValueKey('tab Bible')).hitTestable(), findsNothing);
      expect(find.byType(NavigationBar).hitTestable(), findsNothing);
      expect(find.bySemanticsLabel('Library'), findsNothing);
      q = t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control;
      expect((q.document.toPlainText(), q.selection.baseOffset), ('More. Line 0 of it\n', 6));
      expect(t.getSize(find.byType(SheetField).hitTestable()).width, greaterThan(size.width - 60));
      q.replaceText(6, 0, 'And more. ', const TextSelection.collapsed(offset: 16));
      await t.pump();
      // Back: the same note is still being written between the verses.
      size.height < 480 || size.width > 700 ? await press(t, find.byType(BackButton)) : await t.binding.handlePopRoute();
      await settle(t, until: () => ark.study.notes.any((n) => n.text.contains('And more')));
      expect(ark.study.notes.firstWhere((n) => n.id == 'n2').text, 'More. And more. Line 0 of it');
      expect(find.textContaining('another device'), findsNothing);
      expect(find.byType(NotePage), findsNothing);
      final here = t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet;
      expect((here.control.document.toPlainText(), here.control.selection.baseOffset, here.focus.hasFocus), ('More. And more. Line 0 of it\n', 16, true));
      here.control.replaceText(16, 0, 'Still. ', const TextSelection.collapsed(offset: 23));
      await settle(t, until: () => ark.study.notes.any((n) => n.text.contains('Still')));
      // The cross closes it altogether, and nothing is lost.
      await press(t, find.byTooltip('Write on the whole screen'));
      await settle(t);
      t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control.replaceText(0, 0, 'Top. ', const TextSelection.collapsed(offset: 5));
      await press(t, find.byTooltip('Close'));
      await settle(t, until: () => ark.study.notes.any((n) => n.text.contains('Top')));
      expect(ark.study.notes.firstWhere((n) => n.id == 'n2').text, 'Top. More. And more. Still. Line 0 of it');
      expect((find.byType(NoteForm).evaluate().length, find.byType(NotePage).evaluate().length), (0, 0));
      expect(find.byType(size.width >= 720 ? InkWell : NavigationBar), findsWidgets);
      expect(find.byType(Passages), findsOneWidget);
    });

    testWidgets('and nothing behind it is laid out again on $name', (t) async {
      final ark = await chapter(t, size);
      await press(t, words('Note on 2'));
      await settle(t);
      final page = t.renderObject<RenderBox>(find.byType(Passages)), was = t.getRect(find.byType(Passages));
      // Every frame of the way: the same size, the same place.
      Future<void> goes() async {
        for (var i = 0; i < 40; i++) {
          await t.pump(const Duration(milliseconds: 16));
          expect((page.size, page.localToGlobal(Offset.zero)), (was.size, was.topLeft), reason: 'frame $i');
        }
      }

      t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.open_in_full_rounded).hitTestable().first).onPressed!();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await goes();
      expect(find.byType(NotePage), findsOneWidget);
      await t.binding.handlePopRoute();
      await goes();
      await settle(t);
      // Turned while it's open: the page behind it has the new room when it's back.
      await press(t, find.byTooltip('Write on the whole screen'));
      await settle(t);
      t.view.physicalSize = Size(size.height, size.width) * t.view.devicePixelRatio;
      await settle(t);
      await t.binding.handlePopRoute();
      await settle(t);
      final now = t.getRect(find.byType(Passages));
      expect(now.right, lessThanOrEqualTo(size.height + .1));
      expect(now.width, greaterThan(size.height * .4));
      expect(find.byType(NotePage), findsNothing);
      expect(t.takeException(), isNull);
      expect(ark.study.notes, hasLength(3));
    });
  }

  testWidgets('a new note comes back from the whole screen and goes on', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await press(t, find.bySemanticsLabel('Verse 7, write a note'));
    await settle(t);
    await press(t, find.byTooltip('Write on the whole screen'));
    await settle(t);
    t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control.replaceText(0, 0, 'New', const TextSelection.collapsed(offset: 3));
    await press(t, find.byType(BackButton));
    await settle(t, until: () => ark.study.notes.length == 4);
    final c = t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control;
    expect((c.document.toPlainText(), c.selection.baseOffset), ('New\n', 3));
    c.replaceText(3, 0, 'er', const TextSelection.collapsed(offset: 5));
    await settle(t, until: () => ark.study.notes.any((n) => n.text == 'Newer'));
    final all = ark.study.notes.where((n) => n.text.startsWith('New'));
    expect([for (final n in all) (n.text, n.verse)], [('Newer', 7)]);
  });

  testWidgets('hiding the notes closes and saves the one that is open', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await press(t, words('Note on 2'));
    await settle(t);
    final c = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
    c.replaceText(0, 0, 'Kept. ', const TextSelection.collapsed(offset: 6));
    await t.pump();
    await press(t, find.byTooltip('Hide the notes'));
    await settle(t, until: () => ark.study.notes.any((n) => n.text.startsWith('Kept')));
    expect((find.byType(NoteForm).evaluate().length, find.byType(Tools).evaluate().length), (0, 0));
    await press(t, find.byTooltip('Show the notes'));
    await settle(t);
    expect(words('Kept. Line 0 of it'), findsOneWidget);
    expect(find.byType(NoteForm), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('in a note far longer than the text, the cursor goes where the mouse was', (t) async {
    final ark = await open(t, const Size(1280, 800), samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('long', title: 'Long', text: [for (var i = 0; i < 150; i++) 'Line number $i here'].join('\n'), put: Put(const Place.verse(5, 6), block: const [2, 3])));
    Go.of(t.element(find.byType(Scaffold).last)).verse(5, 6);
    await settle(t);
    await press(t, find.bySemanticsLabel('Show the whole note'));
    await settle(t);
    final page = t.getRect(find.byType(Passages)), right = page.topRight + const Offset(-200, 300);
    Future<void> wheel(double by) async {
      await t.sendEventToBinding((TestPointer(1, PointerDeviceKind.mouse)..hover(right)).scroll(Offset(0, by)));
      await t.pumpAndSettle();
    }

    final f = t.renderObject<RenderBeside>(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Field'));
    await wheel(f.textMost + 900);
    expect(f.held, greaterThan(600));
    Future<void> tapOn(int n) async {
      final line = words('Line number $n here'), g = await t.startGesture(t.getCenter(line), kind: PointerDeviceKind.mouse);
      // A tall note gives way by a few points, no more.
      await t.pump(const Duration(milliseconds: 120));
      await t.pump(const Duration(milliseconds: 120));
      expect(t.getRect(find.ancestor(of: line, matching: find.byType(Material)).first).height, greaterThan(t.getSize(find.ancestor(of: line, matching: find.byType(Material)).first).height - 11));
      await g.up();
      await settle(t);
    }

    String at() {
      final c = t.widget<SheetField>(find.byType(SheetField)).sheet.control, text = c.document.toPlainText(), i = c.selection.baseOffset;
      return text.substring(text.lastIndexOf('\n', i - 1) + 1, text.indexOf('\n', i));
    }

    final shown = [for (var i = 0; i < 150; i++) if (words('Line number $i here').hitTestable().evaluate().isNotEmpty) i], first = shown[shown.length ~/ 2];
    final was = top(t, words('Line number $first here'));
    await tapOn(first);
    expect(at(), 'Line number $first here');
    final e = t.widget<SheetField>(find.byType(SheetField)).sheet;
    double line(int n) => e.editor.currentState!.renderEditor.localToGlobal(e.editor.currentState!.renderEditor.getLocalRectForCaret(TextPosition(offset: e.control.document.toPlainText().indexOf('Line number $n here') + 3)).center).dy;
    expect(line(first), closeTo(was + 10, 12), reason: 'and it stays under the mouse');
    // Already being written, further down still.
    await wheel(1500);
    for (final y in [200.0, 420.0, 600.0]) {
      final n = [for (var i = 0; i < 150; i++) i].reduce((a, b) => (line(a) - y).abs() < (line(b) - y).abs() ? a : b);
      await t.tapAt(Offset(right.dx - 100, line(n)), kind: PointerDeviceKind.mouse);
      await settle(t);
      expect(at(), 'Line number $n here');
    }
    // At its end the note ends near the bottom.
    await wheel(90000);
    expect(page.bottom - t.getRect(find.byType(NoteForm)).bottom, inInclusiveRange(20, 60));
    expect(t.takeException(), isNull);
  });

  testWidgets('a new note takes its verse along to the whole screen', (t) async {
    final ark = await chapter(t, const Size(1280, 800));
    await press(t, find.bySemanticsLabel('Verse 7, write a note'));
    await settle(t);
    await press(t, find.byTooltip('Write on the whole screen'));
    await settle(t);
    t.widget<SheetField>(find.byType(SheetField).hitTestable()).sheet.control.replaceText(0, 0, 'New', const TextSelection.collapsed(offset: 3));
    await t.pump();
    await press(t, find.byTooltip('Close'));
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
    // A right click on a marked word: only what's said about the word.
    q.replaceText(0, 0, 'zorptle\n', const TextSelection.collapsed(offset: 8));
    await settle(t);
    final r = t.getRect(find.byType(Underlined));
    await t.tapAt(r.topLeft + Offset(40, r.height / 5 * .5), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(find.byType(WordMenu), findsNothing);
    await press(t, find.text('Ignore'));
    await settle(t, until: () => ark.words.ignored.isNotEmpty);
    expect(ark.words.ignored, ['zorptle']);
    expect(ark.words.line('zorptle'), isEmpty);
    expect(ark.records['setting/word:zorptle'], isNull);
    // Anywhere else it's the usual menu.
    await t.tapAt(r.topLeft + Offset(40, r.height / 5 * 2.5), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(find.byType(WordMenu), findsOneWidget);
    await t.tapAt(r.topLeft + Offset(r.width - 8, r.height / 5 * 4.5), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    q.replaceText(0, 8, '', const TextSelection.collapsed(offset: 0));
    await settle(t);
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
