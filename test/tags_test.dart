import 'package:ark/ark.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/parts.dart' show Line;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, press, to;
import 'jw/made_up.dart';
import 'try_ark.dart';

const _first = 'nwtsty|0|0|||||1 0', _second = 'nwtsty|0|0|||||1 1';

void main() {
  testWidgets('a bookmark is made, moved, renamed and deleted, and the file for JW Library has it', (t) async {
    final ark = await open(t, phone, samples: false);
    // The bookmarks are another device's to decide, unless Luca does it himself.
    await t.runAsync(() async => ark.take(await Ark.look(madeUp()), ours: false));
    await settle(t);
    Future<Map<String, Object?>?> file(String id) async => (await t.runAsync(() async => Backup.open(madeUp()).merged(ark.records, DateTime.now())))!.$2['bookmark/$id'];

    await t.runAsync(() => ark.setBookmark(_second, ark.bookmarkAt(const Put(Place.verse(40, 5), block: [2, 3]))));
    var made = (await file(_second))!;
    expect((made['place'], made['title'], made['block'].toString()), (const Place.verse(40, 5).key, 'Matthew 5:3', '[2, 3]'));

    await t.runAsync(() => ark.setBookmark(_first, {...ark.bookmarkAt(const Put(Place.verse(43, 3), block: [2, 16])), 'title': 'My own name'}));
    made = (await file(_first))!;
    expect((made['place'], made['title']), (const Place.verse(43, 3).key, 'My own name'));

    await t.runAsync(() => ark.dropBookmark(_first));
    expect(ark.study.bookmarks.map((b) => b.id), [_second]);
    expect(await file(_first), isNull);
    await t.runAsync(() => ark.setBookmark(_first, const {}));
    expect((await file(_first))!['title'], 'My own name');
  });

  testWidgets('the bookmark button over a chapter: put one, delete it, undo', (t) async {
    final ark = await open(t, phone);
    await to(t, 'Bible');
    await press(t, find.text('Ro'));
    await t.tap(find.byTooltip('Bookmarks').hitTestable());
    await settle(t);
    await t.tap(find.text('Bookmark Romans 12'));
    await settle(t);
    expect(ark.study.bookmarks.single.title, 'Romans 12');
    await t.tap(find.byTooltip('Change Romans 12'));
    await settle(t);
    await t.tap(find.text('Rename'));
    await settle(t);
    await t.enterText(find.byType(TextField).hitTestable().last, 'Transformed');
    await t.tap(find.text('Save'));
    await settle(t);
    expect(ark.study.bookmarks.single.title, 'Transformed');
    await t.tap(find.byTooltip('Change Transformed'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(ark.study.bookmarks, isEmpty);
    // The message stands over the page, not behind the sheet.
    await t.tapAt(const Offset(20, 60));
    await settle(t);
    await t.tap(find.text('Undo').hitTestable());
    await settle(t);
    expect(ark.study.bookmarks.single.title, 'Transformed');
    expect(t.takeException(), isNull);
  });

  testWidgets('tags are renamed, put together and deleted, and undo brings back just what was', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      await ark.save([
        for (final (id, tags) in [('a', ['Hope', 'Talks']), ('b', ['Hope']), ('c', ['Talks'])]) ...[
          (kind: 'note', id: id, fields: {'title': id, 'text': 'Words of $id'}),
          for (final x in tags) (kind: 'tagged', id: '$id|$x', fields: const {'on': true}),
        ],
        (kind: 'tag', id: 'Empty', fields: const {'on': true}),
      ]);
    });
    Map<String, Set<String>> on() => {for (final n in ark.study.notes) n.id: n.tags.toSet()};
    final was = on();
    expect(ark.tagUse, {'Empty': 0, 'Hope': 2, 'Talks': 2});
    late Future<void> Function() undo;

    await t.runAsync(() async => undo = await ark.renameTag('Hope', 'Good hope'));
    expect(on(), {'a': {'Good hope', 'Talks'}, 'b': {'Good hope'}, 'c': {'Talks'}});
    await t.runAsync(() => undo());
    expect(on(), was);

    await t.runAsync(() async => undo = await ark.renameTag('Hope', 'Talks'));
    expect(on(), {'a': {'Talks'}, 'b': {'Talks'}, 'c': {'Talks'}});
    expect(ark.tagUse, {'Empty': 0, 'Talks': 3});
    await t.runAsync(() => undo());
    expect(on(), was);

    await t.runAsync(() async => undo = await ark.dropTag('Hope'));
    expect(on(), {'a': {'Talks'}, 'b': <String>{}, 'c': {'Talks'}});
    expect(ark.study.notes.length, 3);
    // And into a file for JW Library, where it passes the check.
    await t.runAsync(() async => Backup.open(madeUp()).merged(ark.records, DateTime.now()));
    await t.runAsync(() => undo());
    expect(on(), was);
    expect(ark.tagUse, {'Empty': 0, 'Hope': 2, 'Talks': 2});
  });

  testWidgets('the tags page is reached from the notes', (t) async {
    final ark = await open(t, phone);
    await to(t, 'Notes');
    await press(t, find.text('Change tags'));
    final lines = find.byType(Line).hitTestable();
    expect(lines, findsWidgets);
    await t.tap(find.text('New tag'));
    await settle(t);
    await t.enterText(find.byType(TextField).hitTestable().last, 'Hospitality');
    await t.tap(find.text('Make it'));
    await settle(t);
    expect(ark.tagUse['Hospitality'], 0);
    expect(find.text('Hospitality'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
