import 'dart:typed_data';

import 'package:ark/near.dart';
import 'package:ark/rich.dart';
import 'package:ark/study.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/writing.dart' show PageEditor;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'inside_test.dart' show madeUpPicture;
import 'try_ark.dart';

/// Much of something, and only what's needed of it is done.
void main() {
  testWidgets('forty pictures in a study: a letter opens none of them, and only the near ones are opened at all', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      final all = [for (var i = 0; i < 40; i++) await ark.addPicture(madeUpPicture(300 + i, 240))];
      expect({for (final p in all) p.file}, hasLength(40));
      final r = Rich.ops([for (final p in all) ...[{'insert': 'Words\n'}, {'insert': p.op}, {'insert': '\n'}]]);
      await ark.savePage('s', title: 'Many', text: r.text, rich: r.kept, section: '');
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s'))));
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    final pictures = find.descendant(of: find.byType(QuillEditor), matching: find.byType(Image)), scroll = Scrollable.of(t.element(find.byType(QuillEditor))).position;
    // Every one that's on the screen is drawn there.
    bool there() {
      final on = [for (final e in find.byType(Near).evaluate()) if (t.getRect(find.byElementPredicate((x) => x == e)) case final r when r.bottom > 0 && r.top < phone.height) e];
      return on.isNotEmpty && on.every((e) => find.descendant(of: find.byElementPredicate((x) => x == e), matching: find.byWidgetPredicate((w) => w is RawImage && w.image != null)).evaluate().isNotEmpty);
    }

    scroll.jumpTo(0);
    await settle(t, until: there);
    expect(pictures.evaluate().length, inInclusiveRange(2, 14));
    final had = ark.pictures.opens;
    expect(had, inInclusiveRange(2, 20));

    final c = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    for (var i = 0; i < 5; i++) {
      c.replaceText(0, 0, 'a', TextSelection.collapsed(offset: i + 1));
      await t.pump();
    }
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.pictures.opens, had, reason: 'writing opens no picture anew');

    // The end is reached with its pictures there, and the first ones let go.
    scroll.jumpTo(scroll.maxScrollExtent);
    await settle(t);
    scroll.jumpTo(scroll.maxScrollExtent);
    await settle(t, until: there);
    expect(pictures.evaluate().length, inInclusiveRange(1, 14));
    expect(there(), isTrue);
    // All the way, and not one is missing where it's looked at.
    for (var y = 0.0; y < scroll.maxScrollExtent; y += 1200) {
      scroll.jumpTo(y);
      await settle(t, until: there);
      expect(there(), isTrue, reason: 'at $y');
    }
  });

  test('what was used last is held, as much as there is room for', () async {
    final held = Lately(room: 1000);
    Future<Uint8List> get(String id, [int size = 300]) => held.get(id, () async => Uint8List(size));
    for (final id in ['a', 'b', 'c', 'a', 'd', 'a', 'd']) {
      await get(id);
      await Future<void>.delayed(Duration.zero);
    }
    expect(held.opens, 4, reason: 'b was let go for d, a was not');
    await get('b');
    expect(held.opens, 5);
    await get('huge', 5000);
    await Future<void>.delayed(Duration.zero);
    await get('huge', 5000);
    expect((held.opens, held.size), (6, 5000), reason: 'one too large for the room is still held alone');
    await expectLater(held.get('x', () async => throw StateError('not here')), throwsStateError);
    expect(await held.get('x', () async => Uint8List(1)), hasLength(1), reason: 'asked again once it is here');
  });

  test('searching while writing: what was found stays, with what it says now', () async {
    final log = Records();
    var n = 0;
    void put(String id, Map<String, Object?> f) => log.add([Change(device: 'a', seq: ++n, at: 1000 + n, kind: 'note', id: id, fields: f)]);
    for (var i = 0; i < 400; i++) {
      put('n$i', {'title': i < 3 ? 'Lighthouse $i' : 'Other $i', 'text': 'Words', 'modified': '2027-01-01T10:00:00Z'});
    }
    final first = Study.from(log);
    await first.prepare();
    expect([for (final h in first.find('lighthouse')) (h.item as Note).id], unorderedEquals(['n0', 'n1', 'n2']));
    put('n1', {'text': 'Written on'});
    put('n2', {'gone': true});
    final next = Study.from(log);
    expect(next.searchable, isFalse);
    expect({for (final h in next.find('lighthouse')) (h.item as Note).id: (h.item as Note).text}, {'n0': 'Words', 'n1': 'Written on'});
    final last = Study.from(log);
    final made = next.prepare(), then = last.prepare();
    await Future.wait([made, then]);
    expect((next.searchable, last.searchable), (false, true), reason: 'only the last one is made ready');
  });
}
