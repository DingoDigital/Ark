import 'package:ark/bubble.dart';
import 'package:ark/chapter.dart';
import 'package:ark/home.dart' show BibleTab;
import 'package:ark/library.dart';
import 'package:ark/mark_bar.dart';
import 'package:ark/notes.dart';
import 'package:ark/rich.dart';
import 'package:ark/twin.dart';
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

/// Reading on the left, writing on the right.
void main() {
  testWidgets('a study is written beside what is read, and each keeps its place', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() => ark.savePage('s', title: 'A study', text: 'First words'));
    await t.pump();
    final go = ark.study.page('s')!;
    await t.tap(find.text('Notes').first);
    await settle(t);
    await t.tap(find.text(go.name).last);
    await settle(t);
    final editor = find.byType(PageEditor);
    expect(editor, findsOneWidget);
    await t.tap(find.byTooltip('Read beside it').hitTestable());
    await settle(t);
    // Reading stands on the left, and has pages of its own.
    expect(t.getRect(find.byType(SecondHalf)).right, lessThan(t.getRect(editor).left + 1));
    expect(find.byTooltip('Read beside it').hitTestable(), findsNothing);
    final half = find.byType(SecondHalf);
    await t.tap(find.descendant(of: half, matching: find.text('Ge')).first);
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(ChapterPage)), findsOneWidget);
    expect(editor, findsOneWidget);

    // Written in the one, chosen in the other: it lands where the cursor is, and nothing is asked.
    await t.tap(find.descendant(of: editor, matching: find.byTooltip('Write')).hitTestable());
    await settle(t);
    final verse = find.descendant(of: half, matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('verse 2')));
    final box = t.getRect(verse.first), g = await t.startGesture(box.topLeft + const Offset(40, 14), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 20));
    await g.moveTo(box.topLeft + const Offset(160, 14));
    await t.pump();
    await g.up();
    await settle(t);
    final bubble = find.descendant(of: find.byType(MarkBar), matching: find.byTooltip('Put it in a study as a bubble'));
    await t.tap(bubble);
    await settle(t, until: () => ark.study.page('s')!.rich.parts.whereType<Bubble>().isNotEmpty);
    expect(ark.study.page('s')!.rich.parts.whereType<Bubble>(), hasLength(1));
    expect(find.byType(MarkBar), findsNothing);

    // The same, dragged to its place.
    await t.tapAt(box.topLeft + const Offset(70, 14));
    await settle(t);
    if (bubble.evaluate().isEmpty) {
      final g = await t.startGesture(box.topLeft + const Offset(40, 14), kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 20));
      await g.moveTo(box.topLeft + const Offset(160, 14));
      await t.pump();
      await g.up();
      await settle(t);
    }
    final d = await t.startGesture(t.getCenter(bubble), kind: PointerDeviceKind.mouse), to = t.getRect(find.byType(SheetField));
    for (var i = 1; i <= 8; i++) {
      await d.moveTo(Offset.lerp(t.getCenter(find.byType(SecondHalf)), to.topLeft + const Offset(30, 14), i / 8)!);
      await t.pump(const Duration(milliseconds: 16));
    }
    await d.up();
    await settle(t, until: () => ark.study.page('s')!.rich.parts.whereType<Bubble>().length == 2);
    expect(ark.study.page('s')!.rich.parts.whereType<Bubble>(), hasLength(2));

    // A reference in the study opens on the reading side.
    await t.tap(find.descendant(of: editor, matching: find.byType(BubbleView)).first);
    await settle(t);
    await t.tap(find.byTooltip('Open in the Bible').hitTestable());
    await settle(t);
    expect(editor, findsOneWidget);

    // Narrow, it waits; wide again, it's all there.
    t.view.physicalSize = const Size(600, 800);
    await settle(t);
    expect(half.hitTestable(), findsNothing);
    t.view.physicalSize = surface;
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(ChapterPage)), findsWidgets);

    // Ark's own bar leads the reading half; the study stays.
    await t.tap(find.byKey(const ValueKey('tab Library')));
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(LibraryPage)), findsOneWidget);
    expect(find.byKey(const ValueKey('second pill')), findsOneWidget);
    expect(editor.hitTestable(), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tab Bible')));
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(BibleTab)), findsOneWidget);
    expect(editor.hitTestable(), findsOneWidget);

    // The line between them is dragged, and remembered.
    final was = t.getRect(half).width;
    await t.timedDragFrom(Offset(t.getRect(half).right + 7, 400), const Offset(-80, 0), const Duration(milliseconds: 200), pointer: 9);
    await settle(t);
    expect(t.getRect(half).width, lessThan(was - 50));
    expect(ark.choice<num>('halves', .5), lessThan(.5));

    // Escape leaves the field, then goes back in the half that was touched last, and away.
    await t.tap(find.byTooltip('Close this half'));
    await settle(t);
    expect(half, findsNothing);
    expect(editor, findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(t.takeException(), isNull);
  });

  testWidgets('a chapter stays while a study is opened beside it; a phone has no halves', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.tap(find.text('Bible').hitTestable().last);
    await settle(t);
    await t.tap(find.byTooltip('Write beside it').hitTestable());
    await settle(t);
    final half = find.byType(SecondHalf);
    expect(t.getRect(half).left, greaterThan(t.getRect(find.byType(ChapterPage)).left));
    await t.tap(find.text('New study').hitTestable().first);
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(PageEditor)), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Beside it');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t, until: () => ark.study.pages.isNotEmpty);
    expect(ark.study.pages.single.title, 'Beside it');
    await t.tap(find.byKey(const ValueKey('tab Notes')));
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(NotesPage)), findsOneWidget);
    expect(find.byType(ChapterPage).hitTestable(), findsOneWidget);
    await t.tap(find.descendant(of: half, matching: find.text('Beside it')));
    await settle(t);
    // Back: the study first, then its half, then the page itself.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.descendant(of: half, matching: find.byType(PageEditor)), findsNothing);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(half, findsNothing);
    expect(find.byType(ChapterPage), findsOneWidget);

    t.view.physicalSize = phone;
    await settle(t);
    expect(find.byTooltip('Write beside it'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
