import 'package:ark/ark.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/mark_bar.dart';
import 'package:ark/options.dart';
import 'package:ark/parts.dart';
import 'package:ark/reading.dart';
import 'package:ark/writing.dart';
import 'package:ark/slips.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface, to;
import 'try_ark.dart';

/// What a right click or a held finger opens, and the small windows and
/// buttons a note is written with.
void main() {
  Future<Ark> notes(WidgetTester t, Size size, {bool bible = false}) async {
    final ark = await open(t, size, samples: false, bible: bible);
    await t.runAsync(() async {
      await ark.saveNote('b', title: 'Second note', text: 'Lamp', add: {'Hope', 'Faith'});
      await ark.savePage('s', title: 'My study', text: 'One\nTwo', section: '');
      await ark.savePage('p', title: 'Slip', text: 'x', sticky: true, colour: 2, section: '');
      await ark.savePage('q', title: 'Other', text: 'boat', sticky: true, section: '');
      // The newest by a full second, so it's near the top, on any screen.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await ark.saveNote('a', title: 'First note', text: 'See Romans 1:2', put: Put(Place.verse(45, 1), block: const [2, 1]));
    });
    return ark;
  }

  for (final size in [phone, surface]) {
    final wide = size == surface;
    testWidgets('a note in the list is renamed, coloured and deleted from its menu (${size.width.toInt()})', (t) async {
      final ark = await notes(t, size);
      await to(t, 'Notes');
    await settle(t, until: () => find.text('First note').hitTestable().evaluate().isNotEmpty);
      Future<void> menu(String name) async {
        await settle(t, until: () => find.text(name).evaluate().isNotEmpty);
        // Written at the same moment, either can be the last in the list.
        await t.ensureVisible(find.text(name).first);
        await settle(t);
        wide ? await t.tap(find.text(name).hitTestable().first, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse) : await t.longPress(find.text(name).hitTestable().first);
        await settle(t);
        expect(find.byType(MenuCard), findsOneWidget);
      }

      if (wide) {
        // Open beside the list, it follows what's done from the list.
        await t.tap(find.text('First note').hitTestable().first);
        await settle(t);
      }
      await menu('First note');
      await t.tap(find.text('Rename'));
      await settle(t);
      await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'Better name');
      await t.tap(find.text('Save'));
      await settle(t);
      expect(ark.study.notes.firstWhere((n) => n.id == 'a').title, 'Better name');
      expect(find.text('First note'), findsNothing);
      if (wide) expect(find.text('Better name'), findsNWidgets(2));

      await menu('Better name');
      await t.tap(find.descendant(of: find.byType(MenuCard), matching: find.bySemanticsLabel('Blue')));
      await settle(t);
      expect(ark.study.notes.firstWhere((n) => n.id == 'a').colour, 3);

      await menu('Slip');
      await t.tap(find.text('Delete'));
      await settle(t);
      expect(ark.study.page('p'), isNull);
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(ark.study.page('p')!.name, 'Slip');

      // Tapped beside, or gone back: nothing happens.
      await menu('My study');
      expect(find.text('Move to a folder'), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);
      expect((find.byType(MenuCard).evaluate().length, find.text('My study').hitTestable().evaluate().isEmpty), (0, false));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a tag is typed on its own line, and all of them are one tap away', (t) async {
    final ark = await notes(t, phone);
    await to(t, 'Notes');
    await settle(t, until: () => find.text('First note').hitTestable().evaluate().isNotEmpty);
    await t.tap(find.text('First note').hitTestable().first);
    await settle(t);
    final field = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Add a tag');
    await t.ensureVisible(field);
    await settle(t);
    await t.tap(field);
    await settle(t);
    // What's offered stands under it, "All tags" last.
    final at = t.getTopLeft(field);
    expect([for (final p in t.widgetList<Pill>(find.descendant(of: find.byType(TagLine), matching: find.byType(Pill)))) p.text], ['Faith', 'Hope', 'All tags']);
    for (final s in ['H', 'Hop', 'Hope for everyone who reads this very long tag']) {
      await t.enterText(field, s);
      await settle(t);
      expect(t.getTopLeft(field), at, reason: s);
    }
    await t.enterText(field, '');
    await settle(t);
    await t.tap(find.text('All tags'));
    await settle(t);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Faith')));
    await settle(t);
    await t.tap(find.text('Done'));
    await settle(t);
    expect(find.descendant(of: find.byType(TagLine), matching: find.widgetWithText(Tag, 'Faith')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await settle(t, until: () => ark.study.notes.firstWhere((n) => n.id == 'a').tags.isNotEmpty);
    expect(ark.study.notes.firstWhere((n) => n.id == 'a').tags, ['Faith']);
    // The colour is behind the palette, and nothing scrolls past the end.
    expect(find.byType(Dots), findsNothing);
    await t.tap(find.byTooltip('Colour of the note').hitTestable());
    await settle(t);
    await t.tap(find.bySemanticsLabel('Green'));
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.notes.firstWhere((n) => n.id == 'a').colour, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('a scripture is looked up in a box, and a note written there, over the one that is open', (t) async {
    final ark = await notes(t, surface, bible: true);
    await to(t, 'Notes');
    await settle(t, until: () => find.text('First note').hitTestable().evaluate().isNotEmpty);
    await t.tap(find.text('First note').hitTestable().first);
    await settle(t);
    final chip = find.widgetWithText(Pill, 'Romans 1:2').hitTestable();
    // Nothing on the scripture itself but opening it.
    expect(find.descendant(of: chip, matching: find.byIcon(Icons.edit_rounded)), findsNothing);
    await t.tap(chip.first);
    await settle(t, until: () => find.byTooltip('Write a note here').evaluate().isNotEmpty);
    await t.tap(find.byTooltip('Write a note here').hitTestable());
    await settle(t);
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Romans 1:2')), findsOneWidget);
    await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, 'Jotted');
    await t.tap(find.descendant(of: find.byType(Dialog), matching: find.byTooltip('Close')));
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    final n = ark.study.notes.firstWhere((n) => n.title == 'Jotted');
    expect((n.book, n.chapter, n.verse), (45, 1, 2));
    expect(find.byType(NoteForm), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sticky notes are looked for, and a plain note stands in a study', (t) async {
    final ark = await notes(t, surface);
    await to(t, 'Notes');
    await settle(t, until: () => find.text('First note').hitTestable().evaluate().isNotEmpty);
    await t.tap(find.text('My study').hitTestable().first);
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    Future<void> add(String what) async {
      await t.tap(find.byTooltip('Put something in').hitTestable());
      await settle(t);
      await t.ensureVisible(find.text(what).last);
      await settle(t);
      await t.tap(find.text(what).hitTestable().last);
      await settle(t);
    }

    final box = find.byType(AlertDialog);
    await add('Sticky note');
    await t.enterText(find.descendant(of: box, matching: find.byType(TextField)), 'boat');
    await settle(t);
    expect((find.descendant(of: box, matching: find.text('Other')).evaluate().length, find.descendant(of: box, matching: find.text('Slip')).evaluate().length), (1, 0));
    await t.tap(find.text('Cancel'));
    await settle(t);
    await add('Note');
    await t.tap(find.text('Only a link'));
    await settle(t);
    await t.tap(find.descendant(of: box, matching: find.text('Second note')));
    await settle(t);
    expect(find.descendant(of: find.byType(PinView), matching: find.text('Second note')), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.page('s')!.kept, contains('"pin":"b"'));
    // Tapped, it's there to change.
    await t.tap(find.descendant(of: find.byType(PinView), matching: find.text('Second note')));
    await settle(t);
    expect(find.descendant(of: find.byType(Dialog), matching: find.byType(NoteForm)), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a right click on the text of the Bible marks, notes and copies', (t) async {
    final ark = await notes(t, surface, bible: true);
    await to(t, 'Bible');
    final verse = find.byType(MarkedText).hitTestable();
    await settle(t, until: () => verse.evaluate().isNotEmpty);
    final had = ark.study.marks.length, at = t.getTopLeft(verse.first) + const Offset(40, 14);
    Future<void> menu() async {
      await t.tapAt(at, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
      await settle(t);
      expect(find.byType(MenuCard), findsOneWidget);
      expect(find.byType(MarkBar), findsNothing);
    }

    Finder one(String s) => find.descendant(of: find.byType(MenuCard), matching: find.text(s));
    await menu();
    expect(one('The whole verse'), findsOneWidget);
    expect(one('Take the highlight off'), findsNothing);
    await t.tap(find.descendant(of: find.byType(MenuCard), matching: find.bySemanticsLabel('Green')));
    await settle(t, until: () => ark.study.marks.length > had);
    expect(ark.study.marks.length, had + 1);
    await menu();
    expect(one('The highlight'), findsOneWidget);
    await t.tap(one('Take the highlight off'));
    await settle(t, until: () => ark.study.marks.length == had);
    expect(ark.study.marks.length, had);
    await menu();
    await t.tap(one('Write a note'));
    await settle(t);
    expect(find.byType(NoteForm), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('chosen words have the menu in the look of Ark', (t) async {
    await notes(t, phone);
    await to(t, 'Notes');
    await settle(t, until: () => find.text('First note').hitTestable().evaluate().isNotEmpty);
    await t.tap(find.text('First note').hitTestable().first);
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    // The same whether it was being written in already, or not yet.
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t);
    await t.longPressAt(t.getTopLeft(find.byType(QuillEditor)) + const Offset(20, 12));
    await settle(t);
    expect(find.descendant(of: find.byType(WordMenu), matching: find.text('Link a reference')), findsOneWidget);
    // A tap beside puts it away.
    await t.tapAt(const Offset(200, 600));
    await settle(t);
    expect(find.byType(WordMenu), findsNothing);
    await t.tap(find.widgetWithText(TextField, 'First note'));
    await settle(t);
    await t.longPress(find.widgetWithText(TextField, 'First note'));
    await settle(t);
    expect(find.descendant(of: find.byType(WordMenu), matching: find.text('Copy')), findsOneWidget);
  });

  testWidgets('a folder or colour that is the first thing changed is kept', (t) async {
    final ark = await notes(t, surface);
    await t.runAsync(() => ark.addFolder('Talks'));
    await to(t, 'Notes');
    await settle(t, until: () => find.text('First note').hitTestable().evaluate().isNotEmpty);
    await t.tap(find.text('My study').hitTestable().first);
    await settle(t);
    await t.tap(find.widgetWithText(Pill, 'Folder').hitTestable());
    await settle(t);
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Talks')));
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.page('s')!.section, 'Talks');
    await t.tap(find.text('Slip').hitTestable().first);
    await settle(t);
    await t.tap(find.byTooltip('Colour of the note').hitTestable());
    await settle(t);
    await t.tap(find.bySemanticsLabel('Pink'));
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.page('p')!.colour, 4);
  });

  testWidgets('the mark in the bottom bar is behind its icon, also under a clock', (t) async {
    t.view.viewPadding = const FakeViewPadding(top: 150, bottom: 72);
    t.view.padding = const FakeViewPadding(top: 150, bottom: 72);
    await notes(t, phone);
    final icon = t.getCenter(find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(Icons.home_rounded)));
    final mark = t.getCenter(find.descendant(of: find.ancestor(of: find.byType(NavigationBar), matching: find.byType(Stack)).first, matching: find.byType(FractionallySizedBox)).first);
    expect((icon - mark).distance, lessThan(3));
  });
}
