import 'dart:typed_data';

import 'package:ark/browse.dart';
import 'package:ark/ark.dart';
import 'package:ark/evening.dart';
import 'package:ark/find_setting.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/notes.dart';
import 'package:ark/playlist.dart';
import 'package:ark/writing.dart';
import 'package:ark/zones.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

class _Native extends TestNative {
  final awakes = <bool>[], sites = <Uri>[];
  @override
  Future<void> awake(bool on) async => awakes.add(on);
  @override
  Future<String?> zone() async => 'Europe/Rome';
  @override
  Future<bool> site(Uri page) async => (sites..add(page)).isNotEmpty;
}

void main() {
  final search = find.widgetWithText(TextField, 'Search settings');
  Future<void> settingsTab(WidgetTester t) async {
    if (find.byKey(const ValueKey('tab Settings')).evaluate().isNotEmpty) {
      await t.tap(find.byKey(const ValueKey('tab Settings')));
    } else {
      await t.tap(find.text('More').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Settings').hitTestable().last);
    }
    await settle(t);
  }

  testWidgets('every setting that can be found is really there, and lights up', (t) async {
    await open(t, surface);
    await settingsTab(t);
    for (final s in settings) {
      await t.enterText(search, s.title);
      await settle(t);
      await t.tap(find.descendant(of: find.byType(FoundSettings), matching: find.text(s.title)).first);
      await settle(t);
      final there = find.descendant(of: find.byType(Spot), matching: find.text(s.title)).hitTestable();
      expect(there, findsWidgets, reason: '${s.room.title}: ${s.title}');
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('a slider that comes in above another keeps its own value', (t) async {
    final ark = await open(t, const Size(800, 2400), samples: false);
    await settingsTab(t);
    await t.tap(find.text('Appearance').hitTestable().last);
    await settle(t);
    String at(String title) => t.widget<Slider>(find.descendant(of: find.ancestor(of: find.text(title), matching: find.byType(Column)).first, matching: find.byType(Slider))).value.toStringAsFixed(2);
    final size = at('Size of the app');
    await t.tap(find.text('Evening light').hitTestable().last);
    await settle(t);
    expect((at('How warm'), at('Size of the app')), (ark.evening.strength.toStringAsFixed(2), size));
    await t.tap(find.text('Evening light').hitTestable().last);
    await settle(t);
    expect(at('Size of the app'), size);
  });

  test('settings are found by other words too, the closest name first', () {
    String first(String t) => findSettings(t).first.title;
    expect(first('blue li'), 'Evening light');
    expect(first('fingerprint'), 'Lock Ark');
    expect(first('sync'), 'Keep them in step');
    expect(first('update'), 'Newer versions');
    expect(first('size'), 'Size of the app');
    expect([...findSettings('xyzzy'), ...findSettings(' ')], isEmpty);
  });

  testWidgets('Settings opens on its own first page, never where it was left', (t) async {
    for (final size in [phone, surface]) {
      await open(t, size, samples: false);
      await settingsTab(t);
      await t.ensureVisible(find.text('About'));
      await settle(t);
      await t.tap(find.text('About').hitTestable().first);
      await settle(t);
      expect(find.text('Licences').hitTestable(), findsOneWidget);
      await t.tap(size == phone ? find.byType(NavigationDestination).first : find.byKey(const ValueKey('tab Home')));
      await settle(t);
      await settingsTab(t);
      expect(find.text('Licences').hitTestable(), findsNothing);
      expect(search.hitTestable(), findsOneWidget);
      // Back ends a search before it leaves.
      await t.enterText(search, 'dark');
      await settle(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect((find.byType(FoundSettings).evaluate().length, search.hitTestable().evaluate().length), (0, 1));
    }
  });

  test('the sun: known days, both hemispheres, and where it never sets', () {
    // Within a few minutes of what the almanac says.
    void near(DateTime at, DateTime want) => expect(at.toUtc().difference(want).inMinutes.abs(), lessThan(5), reason: '$at, not $want');
    (double, double) place(String c) => zones[c]!;
    final london = place('Europe/London'), sydney = place('Australia/Sydney');
    final a = sunOn(DateTime(2026, 6, 21), london.$1, london.$2)!;
    near(a.rise, DateTime.utc(2026, 6, 21, 3, 43));
    near(a.set, DateTime.utc(2026, 6, 21, 20, 22));
    final b = sunOn(DateTime(2026, 12, 21), sydney.$1, sydney.$2)!;
    near(b.set, DateTime.utc(2026, 12, 21, 9, 5));
    expect(sunOn(DateTime(2026, 6, 21), 78.2, 15.6), isNull);
    // The names some systems still use.
    expect(zones['Asia/Calcutta'], zones['Asia/Kolkata']);
    expect(zones['America/Buenos_Aires'], isNotNull);
  });

  testWidgets('the evening comes slowly: warmer toward sunset, dark after it', (t) async {
    final ark = await open(t, phone, samples: false, native: _Native());
    var now = DateTime(2026, 9, 10, 12);
    final e = Evening(ark, clock: () => now);
    await t.runAsync(e.begin);
    expect(e.city, 'Europe/Rome');
    // By this clock, wherever the test runs.
    final sun = e.today!;
    void at(DateTime d) => now = d;
    at(sun.set.subtract(const Duration(hours: 3)));
    expect((e.dusk, e.dark, e.warm), (0, false, 0));
    at(sun.set.subtract(const Duration(minutes: 45)));
    expect(e.dusk, closeTo(.5, .02));
    expect(e.warm, 0); // not chosen
    await t.runAsync(() => ark.choose('warm', true));
    expect(e.warm, closeTo(.2, .02));
    // No leap anywhere on the way.
    var was = 0.0;
    for (var m = 95; m >= -5; m--) {
      at(sun.set.subtract(Duration(minutes: m)));
      expect(e.warm - was, inInclusiveRange(0, .02));
      was = e.warm;
    }
    expect(was, closeTo(.4, .001));
    expect(e.dark, isTrue);
    at(sun.rise.add(const Duration(hours: 1)));
    expect((e.warm, e.dark), (0, false));
    ark.evening.trying = null;
    // Dark at sunset, as one of the choices, kept on this device.
    await t.runAsync(ark.followSun);
    expect((ark.sunset, ark.theme), (true, ark.evening.dark ? ThemeMode.dark : ThemeMode.light));
    await t.runAsync(() => ark.setTheme(ThemeMode.light));
    expect((ark.sunset, ark.theme), (false, ThemeMode.light));
    // Laid over a light Ark only.
    ark.evening.trying = 1;
    await settle(t);
    final tint = find.descendant(of: find.byType(Warm), matching: find.byType(CustomPaint));
    expect(tint, findsOneWidget);
    await t.runAsync(() => ark.setTheme(ThemeMode.dark));
    await settle(t);
    expect(tint, findsNothing);
  });

  testWidgets('a new note and a sticky note start in the colour that was chosen', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() => ark.choose('note colour', 3));
    await t.runAsync(() => ark.choose('sticky colour', 5));
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    nav.push(MaterialPageRoute<void>(builder: (_) => NotePage(ark: ark, id: 'n'))).ignore();
    await settle(t);
    // Opened and left: nothing's kept.
    expect(ark.study.notes, isEmpty);
    await t.enterText(find.byType(TextField).hitTestable().first, 'Blue');
    await t.binding.handlePopRoute();
    await settle(t, until: () => ark.study.notes.isNotEmpty);
    expect(ark.study.notes.single.colour, 3);
    openSticky(nav.context, ark, id: 's').ignore();
    await settle(t);
    await t.enterText(find.byType(TextField).hitTestable().first, 'Orange');
    await t.binding.handlePopRoute();
    await settle(t, until: () => ark.study.pages.isNotEmpty);
    expect(ark.study.pages.single.colour, 5);
    // On words with a highlight it has that one's.
    expect(firstColour(ark, const Put(Place.verse(45, 12), mark: 'm', colour: 2)), 2);
    expect(firstColour(ark, const Put(Place.verse(45, 12))), 3);
  });

  testWidgets('the buttons come in the order that was chosen', (t) async {
    final ark = await open(t, phone, samples: false);
    expect(toolOrder(ark).first, 'big');
    await t.runAsync(() => ark.choose('tools order', 'todo,list,nonsense'));
    expect(toolOrder(ark).take(3), ['todo', 'list', 'big']);
    expect(toolOrder(ark).toSet(), hasLength(toolOrder(null).length));
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    nav.push(MaterialPageRoute<void>(builder: (_) => NotePage(ark: ark, id: 'n'))).ignore();
    await settle(t);
    double x(String tip) => t.getTopLeft(find.byTooltip(tip)).dx;
    expect([x('To do') < x('List'), x('List') < x('Bold')], [true, true]);
    nav.push(MaterialPageRoute<void>(builder: (_) => ToolOrder(ark: ark))).ignore();
    await settle(t);
    await t.timedDrag(find.byIcon(Icons.drag_handle_rounded).hitTestable().at(1), const Offset(0, -90), const Duration(milliseconds: 400));
    await settle(t, until: () => ark.choice('tools order', '').startsWith('list'));
    expect(toolOrder(ark).take(2), ['list', 'todo']);
    expect(t.takeException(), isNull);
  });

  testWidgets('the screen stays on while a page to read or write is open', (t) async {
    final native = _Native(), ark = await open(t, phone, samples: false, native: native, bible: true);
    expect(native.awakes, isEmpty);
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    nav.push(MaterialPageRoute<void>(builder: (_) => NotePage(ark: ark, id: 'n'))).ignore();
    await settle(t);
    expect(native.awakes, [true]);
    // Another tab over it, and back.
    await t.runAsync(() => ark.choose('awake', 0));
    ark.awake.look();
    expect(native.awakes, [true, false]);
    await t.runAsync(() => ark.choose('awake', 30));
    ark.awake.look();
    nav.pop();
    await settle(t);
    expect(native.awakes, [true, false, true, false]);
  });

  test('where jw.org plays an item', () {
    String? link(Place p, {String type = '', String? file}) => PlaylistItem('x', null, p, type, null, file: file).link?.queryParameters['lank'];
    expect(link(const Place(symbol: 'jwbvod25', track: 13, type: 3)), 'pub-jwbvod25_13_VIDEO');
    expect(link(const Place(symbol: 'mwbv', issue: 20240100, track: 1, type: 3)), 'pub-mwbv_202401_1_VIDEO');
    expect(link(const Place(document: 502013189, track: 1, type: 3)), 'docid-502013189_1_VIDEO');
    expect(link(const Place(symbol: 'sjjm', track: 1, type: 2)), 'pub-sjjm_1_AUDIO');
    expect(link(const Place(symbol: 'jwbvod25', track: 13, type: 3), type: 'video/mp4', file: 'h'), isNull);
    expect(link(const Place(symbol: 'w', issue: 20260100, document: 1)), isNull);
  });

  testWidgets('playlists: pictures open large and turn, a video goes to jw.org', (t) async {
    final native = _Native(), ark = await open(t, phone, samples: false, native: native);
    Uint8List picture(int r) => img.encodePng(img.fill(img.Image(width: 60, height: 40), color: img.ColorRgb8(r, 90, 160)));
    await t.runAsync(() async {
      for (final (id, r) in const [('one', 200), ('two', 40)]) {
        final part = await ark.vault.keepFile(picture(r));
        await ark.save([(kind: 'media', id: id, fields: {'name': '$id.png', 'path': '$id.png', 'type': 'image/png', 'parts': [part]})]);
      }
      final song = const Place(symbol: 'jwbvod25', track: 13, type: 3, language: 0).key;
      await ark.save([
        (kind: 'list', id: 'Mine', fields: {'on': true, 'order': ['a', 'v', 'b']}),
        for (final (id, label, file) in const [('a', 'A map', 'one'), ('b', 'A chart', 'two')])
          (kind: 'listed', id: 'Mine|$id', fields: {'item': {'Label': label}, 'picture': file, 'files': [{'hash': file}], 'at': const <Object>[], 'marks': const <Object>[]}),
        (kind: 'listed', id: 'Mine|v', fields: {'item': {'Label': 'A talk'}, 'files': const <Object>[], 'at': [{'place': song, 'BaseDurationTicks': 1800000000}], 'marks': const <Object>[]}),
      ]);
    });
    await t.tap(find.text('More').hitTestable().last);
    await settle(t);
    await t.tap(find.text('Browse').hitTestable().last);
    await settle(t, until: () => find.text('A map').evaluate().isNotEmpty);
    await t.scrollUntilVisible(find.text('A chart'), 120, scrollable: find.descendant(of: find.byType(BrowsePage), matching: find.byType(Scrollable)).first);
    await settle(t);
    expect(find.text('Video, 3:00'), findsOneWidget);
    await t.tap(find.text('A map'));
    await settle(t, until: () => find.byType(Pictures).evaluate().isNotEmpty && find.byType(CircularProgressIndicator).evaluate().isEmpty);
    expect(find.text('A map  1 of 2'), findsOneWidget);
    // Past the video, to the next picture.
    await t.fling(find.byType(PageView), const Offset(-300, 0), 900);
    await settle(t, until: () => find.text('A chart  2 of 2').evaluate().isNotEmpty);
    await t.tap(find.byTooltip('Save this picture'));
    await settle(t, until: () => native.saved != null);
    expect(native.saved, picture(40));
    await t.tap(find.byTooltip('Close'));
    await settle(t);
    expect(find.byType(Pictures), findsNothing);
    await t.tap(find.text('A talk'));
    await settle(t);
    await t.tap(find.text('Watch on jw.org'));
    await settle(t);
    expect(native.sites.single.toString(), 'https://www.jw.org/finder?srcid=share&wtlocale=E&lank=pub-jwbvod25_13_VIDEO');
    expect(t.takeException(), isNull);
  });
}
