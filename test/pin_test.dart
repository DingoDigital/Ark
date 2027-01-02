import 'package:ark/reading.dart' show Bullet;
import 'package:ark/motion.dart' show Tick;
import 'package:ark/rich.dart';
import 'package:ark/slips.dart';
import 'package:ark/writing.dart' show PageEditor;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, QuillController, QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface, to;
import 'try_ark.dart';

void main() {
  QuillController writer(WidgetTester t) => t.widget<QuillEditor>(find.byType(QuillEditor).first).controller;

  test('a pin stands among the words and says nothing itself', () {
    final r = Rich.ops([{'insert': 'First '}, {'insert': const Pin('a').op}, {'insert': ' and on\n'}]);
    expect(r.text, 'First  and on');
    expect(r.lines.single.pieces.map((p) => p.part.runtimeType), [Null, Pin, Null]);
    expect(Rich.parse(r.kept)!.kept, r.kept);
    expect(Rich.on(r.text, r.kept).changed, isFalse);
  });

  for (final size in [phone, surface]) {
    final wide = size.width.toInt();
    testWidgets('sticky notes are pinned in a study, and a tap brings them up ($wide)', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() async {
        await ark.savePage('s', title: 'Order', text: 'One line\nAnother line', section: '');
        await ark.savePage('n', title: 'Remember this', text: 'x', sticky: true, colour: 3, section: '');
        await ark.choose('notes opened', false);
      });
      await to(t, 'Notes');
      await t.tap(find.text('Order').hitTestable().first);
      await settle(t);
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
      final c = writer(t);
      Future<void> pin(int at) async {
        c.updateSelection(TextSelection.collapsed(offset: at), ChangeSource.local);
        await t.pump();
        await t.tap(find.byTooltip('Put something in').hitTestable());
        await settle(t);
        await t.ensureVisible(find.text('Sticky note').last);
        await t.pumpAndSettle();
        await t.tap(find.text('Sticky note').hitTestable().last);
        await settle(t);
      }

      // One that's there already.
      await pin(8);
      expect(find.text('Order').hitTestable(), findsNothing); // only sticky notes
      await t.tap(find.text('Remember this').hitTestable().last);
      await settle(t);
      expect(find.byType(PinView), findsOneWidget);
      expect(c.document.toPlainText(), 'One line\uFFFC\nAnother line\n');

      // A new one is pinned once something is in it, even if it's closed at once.
      await pin(c.document.length - 1);
      await t.tap(find.text('A new sticky note').hitTestable());
      await settle(t);
      expect(find.byType(PinView), findsOneWidget);
      await t.enterText(find.byType(TextField).hitTestable().last, 'Quite new');
      await t.tap(find.byTooltip('Close').hitTestable());
      await settle(t);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(find.byType(PinView), findsNWidgets(2));
      final made = ark.study.pages.singleWhere((p) => p.title == 'Quite new');
      expect(made.sticky, isTrue);
      expect(ark.study.page('s')!.rich.lines.map((l) => [for (final p in l.pieces) if (p.part case Pin(:final id)) id]), [['n'], [made.id]]);

      // Nothing written: nothing pinned.
      await pin(c.document.length - 1);
      await t.tap(find.text('A new sticky note').hitTestable());
      await settle(t);
      await t.tap(find.byTooltip('Close').hitTestable());
      await settle(t);
      expect(find.byType(PinView), findsNWidgets(2));

      // Reading: a tap brings it up, and it knows where it's pinned.
      await t.tap(find.byTooltip('Read').hitTestable());
      await settle(t);
      await t.tap(find.byType(PinView).first);
      await settle(t);
      expect(find.byTooltip('Delete sticky note').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Pinned in this study').hitTestable(), findsOneWidget);
      await t.tap(find.byTooltip('Delete sticky note').hitTestable());
      await settle(t);
      // Its pin is gone while reading, faint while writing, and back with it.
      expect(find.widgetWithText(PinView, 'Remember this'), findsNothing);
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
      await t.tap(find.byType(PinView).first);
      await settle(t);
      expect(ark.study.page('n'), isNotNull);
      expect(find.widgetWithText(PinView, 'Remember this'), findsOneWidget);
      expect(find.byType(PageEditor), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('a sticky note has bullets, and its references open ($wide)', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() => ark.savePage('n', title: 'Remember', text: 'Read Romans 12:2 now', sticky: true, colour: 1, section: ''));
      await to(t, 'Notes');
      final said = find.textContaining('words stand here', findRichText: true);

      // In the list.
      final line = find.text('Read Romans 12:2 now', findRichText: true).hitTestable().first;
      await t.tapOnText(find.textRange.ofSubstring('Romans 12:2').first);
      await settle(t);
      expect(said, findsWidgets);
      await t.tap(find.byTooltip('Close').hitTestable());
      await settle(t);
      expect(said, findsNothing);

      // In the note itself: the box comes over it.
      await t.tapAt(t.getTopLeft(line) + const Offset(4, 8));
      await settle(t);
      // It's opened to read: a reference opens at once, a tick is a tick, and neither
      // starts the writing.
      expect(find.byType(QuillEditor), findsNothing);
      await t.tapOnText(find.textRange.ofSubstring('Romans 12:2').last);
      await settle(t);
      expect(said, findsWidgets);
      expect(find.byType(QuillEditor), findsNothing);
      await t.binding.handlePopRoute();
      await settle(t);
      // Anywhere else it does, until the note is closed.
      await t.tapAt(t.getCenter(find.descendant(of: find.byType(PageEditor), matching: find.text('Remember'))));
      await settle(t);
      final c = writer(t), box = t.getRect(find.byType(QuillEditor));
      await t.tapAt(box.topLeft + const Offset(130, 12));
      await settle(t);
      await t.tap(find.text('Open Romans 12:2').hitTestable());
      await settle(t);
      expect(said, findsWidgets);
      expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
      // Back closes the box, and then the note.
      await t.binding.handlePopRoute();
      await settle(t);
      expect(said, findsNothing);
      expect(find.byTooltip('Delete sticky note').hitTestable(), findsOneWidget);

      await t.tap(find.byTooltip('List').hitTestable());
      await settle(t);
      expect(Rich.ops(c.document.toDelta().toJson()).lines.first.block['list'], 'bullet');
      await t.tap(find.byTooltip('Close').hitTestable());
      await settle(t);
      await t.pump(const Duration(seconds: 1));
      await settle(t);
      expect(ark.study.page('n')!.rich.lines.first.block['list'], 'bullet');
      expect(find.byType(Bullet).hitTestable(), findsOneWidget);

      final two = Rich([RichLine([const Piece('Call them', {})], const {'list': 'unchecked'}), RichLine([const Piece('Read it', {})], const {'list': 'unchecked'})]);
      await t.runAsync(() => ark.savePage('n', text: two.text, rich: two.kept));
      await settle(t);
      await t.tap(find.text('Remember').hitTestable().first);
      await settle(t);
      await t.tap(find.descendant(of: find.byType(PageEditor), matching: find.byType(Tick)).last);
      await settle(t, until: () => ark.study.page('n')!.rich.lines.last.block['list'] == 'checked');
      expect(find.byType(QuillEditor), findsNothing);
      expect(ark.study.page('n')!.rich.lines.map((l) => l.block['list']), ['unchecked', 'checked']);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a tick is drawn the moment it is tapped, while it is read and while it is written', (t) async {
    final ark = await open(t, phone, samples: false);
    final two = Rich([RichLine([const Piece('Call them', {})], const {'list': 'unchecked'}), RichLine([const Piece('Read it', {})], const {'list': 'unchecked'})]);
    await t.runAsync(() => ark.savePage('n', title: 'Remember', text: two.text, rich: two.kept));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('n')))).ignore();
    await settle(t);
    final tick = find.descendant(of: find.byType(PageEditor), matching: find.byType(Tick)), drawn = find.descendant(of: tick, matching: find.byType(CustomPaint));
    for (final writing in [false, true]) {
      if (writing) {
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
      }
      expect((tick.evaluate().length, drawn.evaluate().length), (2, 0));
      await t.tap(tick.last);
      // A first tap may wait to see whether it's a double one; no longer than that.
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      expect(drawn, findsOneWidget, reason: 'being drawn, writing: $writing');
      await t.pump(Duration(milliseconds: writing ? 60 : 200));
      expect(drawn, findsOneWidget, reason: 'still being drawn, not begun anew or cut short');
      await settle(t);
      await t.pump(const Duration(milliseconds: 600));
      await settle(t);
      expect(drawn, findsNothing);
      expect(t.widget<Tick>(tick.last).on, !writing);
    }
    expect(t.takeException(), isNull);
  });

  for (final size in [phone, surface]) {
    testWidgets('a note stands in a study with all of it, or as a link (${size.width})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() async {
        final two = Rich([RichLine([const Piece('See Romans 12:2', {})], const {}), RichLine([const Piece('Call them', {})], const {'list': 'unchecked'})]);
        await ark.savePage('n', title: 'Remember this', text: two.text, rich: two.kept, sticky: true, colour: 3, section: '');
        await ark.savePage('s', title: 'Order', text: 'One line\nAnother line', section: '');
      });
      await to(t, 'Notes');
      await t.tap(find.text('Order').hitTestable().first);
      await settle(t);
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
      final c = writer(t);
      c.updateSelection(const TextSelection.collapsed(offset: 8), ChangeSource.local);
      await t.pump();
      await t.tap(find.byTooltip('Put something in').hitTestable());
      await settle(t);
      await t.ensureVisible(find.text('Sticky note').last);
      await t.pumpAndSettle();
      await t.tap(find.text('Sticky note').hitTestable().last);
      await settle(t);
      await t.tap(find.text('With what\'s in it'));
      await settle(t);
      await t.tap(find.text('Remember this').hitTestable().last);
      await settle(t);
      final card = find.byType(NoteCard);
      expect(find.descendant(of: card, matching: find.text('Call them', findRichText: true)), findsOneWidget);
      expect(c.document.toPlainText(), 'One line\n\uFFFC\nAnother line\n');
      // A point is ticked in it, and the note itself has that.
      await t.tap(find.descendant(of: card, matching: find.byType(Tick)));
      await settle(t, until: () => ark.study.page('n')!.rich.lines.last.block['list'] == 'checked');

      await t.tap(find.byTooltip('Show only a link').hitTestable());
      await settle(t);
      expect(card, findsNothing);
      expect(find.byType(PinView), findsOneWidget);
      await t.tap(find.byTooltip('Show what\'s in it').hitTestable());
      await settle(t);
      expect(card, findsOneWidget);
      expect(find.byType(PinView), findsNothing);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(ark.study.page('s')!.rich.parts.single, isA<NotePart>());

      // Read: a reference in it opens, and the rest of it brings the note up.
      await t.tap(find.byTooltip('Read').hitTestable());
      await settle(t);
      await t.tapOnText(find.textRange.ofSubstring('Romans 12:2').first);
      await settle(t);
      expect(find.textContaining('words stand here', findRichText: true), findsWidgets);
      await t.binding.handlePopRoute();
      await settle(t);
      await t.tap(find.descendant(of: card, matching: find.text('Remember this')));
      await settle(t);
      expect(find.byTooltip('Pinned in this study').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a pinned sticky note fits a narrow phone with large letters', (t) async {
    final ark = await open(t, const Size(320, 640), samples: false, bible: true);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.runAsync(() async {
      await ark.savePage('n', title: 'Remember this for later', text: 'Read Romans 12:2 now', sticky: true, colour: 1, section: '');
      await ark.savePage('s', title: 'A study with quite a long name', text: 'x', rich: Rich.ops([{'insert': 'Here'}, {'insert': const Pin('n').op}, {'insert': '\n'}]).kept, section: '');
    });
    await to(t, 'Notes');
    await t.tap(find.text('Remember this for later').hitTestable().first);
    await settle(t);
    expect(find.byTooltip('Close').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
