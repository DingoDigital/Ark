import 'package:ark/main.dart';
import 'package:ark/note_search.dart';
import 'package:ark/study.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> open(WidgetTester t, Size size, {double text = 1, Brightness mode = Brightness.light}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  t.platformDispatcher.platformBrightnessTestValue = mode;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(const App());
  await t.pumpAndSettle();
}

const phone = Size(390, 844), surface = Size(1280, 800);

void main() {
  for (final size in const [Size(320, 568), phone, Size(844, 390), surface]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('map, chapter and search fit ${size.width.toInt()} × ${size.height.toInt()}, text × $text', (t) async {
        await open(t, size, text: text, mode: text == 2 ? Brightness.dark : Brightness.light);
        expect(find.text('Ark'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Search notes'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Back to the books'));
        await t.pumpAndSettle();
        await t.tap(find.text('Ge'));
        await t.pumpAndSettle();
        expect(find.textContaining('Genesis '), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('phone: a book opens at its newest note, and back returns to the map', (t) async {
    await open(t, phone);
    await t.tap(find.text('Ro'));
    await t.pumpAndSettle();
    expect(find.text('Romans 12'), findsOneWidget);
    expect(find.text('What shapes my thinking'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
  });

  testWidgets('search narrows, and a note opens its chapter', (t) async {
    await open(t, phone);
    await t.tap(find.byTooltip('Search notes'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'lamp psalms');
    await t.pumpAndSettle();
    expect(find.text('Three parts'), findsNothing);
    await t.tap(find.text('A lamp, then a light'));
    await t.pumpAndSettle();
    expect(find.text('Psalms 119'), findsOneWidget);
    // Opened scrolled to the verse and its chapter number, both in sight.
    expect(find.text('A lamp, then a light').hitTestable(), findsOneWidget);
    expect(find.text('119').hitTestable(), findsOneWidget);
  });

  testWidgets('phone: the system back closes search instead of the app', (t) async {
    await open(t, phone);
    await t.tap(find.byTooltip('Search notes'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
  });

  testWidgets('Surface: map and chapter side by side, and resizing keeps a search', (t) async {
    await open(t, surface);
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
    expect(find.text('Romans 12'), findsOneWidget);
    await t.tap(find.text('Pr'));
    await t.pumpAndSettle();
    expect(find.text('Proverbs 3'), findsOneWidget);
    await t.tap(find.byTooltip('Search notes'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'lamp');
    t.view.physicalSize = const Size(700, 800);
    await t.pumpAndSettle();
    expect(find.text('lamp'), findsOneWidget);
    expect(find.text('A lamp, then a light'), findsOneWidget);
  });

  test('66 books, 1,189 chapters', () {
    expect(books.length, 66);
    expect(books.fold(0, (n, b) => n + b.chapters), 1189);
    expect(books[hebrewBooks].name, 'Matthew');
  });

  test('a chapter keeps every note and highlight, whole-chapter notes first', () {
    final when = DateTime(2026);
    final s = Study(marks: const [Mark(1, 45, 12, 9, 4, 8), Mark(2, 45, 12, 9, 0, 3), Mark(3, 45, 11, 1, 0, 1)], notes: [
      Note(title: 'whole', text: '', changed: when, device: 'x', book: 45, chapter: 12),
      Note(title: 'one', text: '', changed: when, device: 'x', book: 45, chapter: 12, verse: 9),
      Note(title: 'two', text: '', changed: when, device: 'x', book: 45, chapter: 12, verse: 9),
    ]);
    final c = s.chapter(45, 12);
    expect(c.map((v) => v.verse), [0, 9]);
    expect(c[1].marks.map((m) => m.colour), [2, 1]);
    expect(c[1].notes.length, 2);
  });

  test('days are named by the calendar, not by 24 hours', () {
    final now = DateTime(2026, 1, 1, 0, 5);
    expect(dayName(DateTime(2026, 1, 1, 0, 1), now), 'Today');
    expect(dayName(DateTime(2025, 12, 31, 23, 59), now), 'Yesterday');
    expect(dayName(DateTime(2025, 12, 12), now), '12 December 2025');
  });
}
