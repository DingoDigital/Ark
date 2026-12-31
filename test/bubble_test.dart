import 'dart:typed_data';

import 'package:ark/bubble.dart';
import 'package:ark/player.dart';
import 'package:ark/reader/quote.dart';
import 'package:ark/rich.dart';
import 'package:ark/scripture.dart';
import 'package:ark/sound.dart';
import 'package:ark/writing.dart' show PageEditor;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, Document, QuillController, QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface, to;
import 'try_ark.dart';

Bubble verse(String t) => Bubble(citesIn(t).single);
Rich of(QuillController c) => Rich.ops(c.document.toDelta().toJson());

void main() {
  test('a bubble stands among the words, and only its place is kept', () {
    final r = Rich.ops([
      {'insert': 'First '}, {'insert': verse('Rom 12:2-4').op}, {'insert': ' leads to '}, {'insert': const Bubble(PubCite('w|20180600', 'w18.06 7 ¶16', page: 7, from: 16, to: 16)).op}, {'insert': '\nThen more\n'}, {'insert': const ClipPart('a1').op}, {'insert': '\n'}, //
    ]);
    expect(r.lines.length, 3);
    expect(r.lines[0].pieces.map((p) => p.part?.words ?? p.text), ['First ', 'Romans 12:2-4', ' leads to ', 'w18.06 7 ¶16']);
    expect(r.text, 'First Romans 12:2-4 leads to w18.06 7 ¶16\nThen more');
    expect(r.written, isNot(contains('Romans')));
    final again = Rich.parse(r.kept)!;
    expect(again.kept, r.kept);
    expect(Rich.on(r.text, r.kept).changed, isFalse);
    expect(((again.lines[0].pieces[1].part! as Bubble).to as Cite).verses, [(2, 4)]);
    expect((again.lines[0].pieces[3].part! as Bubble).to, const PubCite('w|20180600', 'w18.06 7 ¶16', page: 7, from: 16, to: 16));
    // What a file brought along isn't written down anywhere.
    expect(jsonOf(Bubble(plain(const PubCite('w|20180600', 'a', document: 1, words: 'Copied words')))), isNot(contains('Copied')));
  });

  test('bubbles and other parts are moved, one line or one place at a time', () {
    QuillController make() => QuillController(document: Document.fromJson([{'insert': 'One '}, {'insert': verse('Ps 1:1').op}, {'insert': ' two\nthree\n'}, {'insert': const ClipPart('a').op}, {'insert': '\nfour\n'}]), selection: const TextSelection.collapsed(offset: 0));
    var c = make();
    movePart(c, 4, 10); // to the start of the next line
    expect(of(c).lines.map((l) => l.words), ['One  two', 'Psalms 1:1three', '', 'four']);
    c.undo();
    expect(of(c).kept, of(make()).kept);
    c = make();
    movePart(c, 4, 0);
    expect(of(c).lines.first.words, 'Psalms 1:1One  two');
    c = make();
    movePart(c, 16, 1); // the recording, to the very top
    expect(of(c).lines.map((l) => l.part == null ? l.words : 'clip'), ['clip', 'One Psalms 1:1 two', 'three', 'four']);
    c = make();
    movePart(c, 16, 22); // and to the end of the last line
    expect(of(c).lines.map((l) => l.part == null ? l.words : 'clip').where((w) => w.isNotEmpty), ['One Psalms 1:1 two', 'three', 'four', 'clip']);
    c = make();
    movePart(c, 4, 16); // onto the recording: a line of its own above it
    expect(of(c).lines.map((l) => l.part == null ? l.words : 'clip'), ['One  two', 'three', 'Psalms 1:1', 'clip', 'four']);
    for (var from = 0; from < 23; from++) {
      for (var to = 0; to < 23; to++) {
        final c = make(), had = of(c).lines.expand((l) => [l.part, ...l.pieces.map((p) => p.part)]).nonNulls.length;
        movePart(c, from, to);
        final now = of(c);
        expect(now.lines.expand((l) => [l.part, ...l.pieces.map((p) => p.part)]).nonNulls.length, had, reason: '$from to $to');
        for (final l in c.document.toPlainText().split('\n')) {
          expect(l.length == 1 || !l.contains('\uFFFC') || !RegExp('^\uFFFC\uFFFC').hasMatch(l), isTrue, reason: '$from to $to');
        }
        expect(now.written.replaceAll(RegExp(r'\s+'), ''), 'Onetwothreefour', reason: '$from to $to');
      }
    }
  });

  test('how loud it was, in digits', () {
    expect(Tape.waveOf([0, 1], 4), '');
    expect(Tape.waveOf([0, 0, .5, .5, 1, 1, .1, 0], 4), '0591');
  });

  for (final size in [phone, surface]) {
    testWidgets('a scripture is turned into a bubble, dragged, tapped, and it is all kept (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() => ark.savePage('s', title: 'Order', text: 'Start at Romans 12:2 and go on\nSecond line', section: ''));
      t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s'))));
      await settle(t);
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
      final c = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
      c.updateSelection(const TextSelection.collapsed(offset: 12), ChangeSource.local);
      await t.pump();
      await t.tap(find.byTooltip('Put something in').hitTestable());
      await settle(t);
      final item = find.text('Scripture').last;
      await t.ensureVisible(item);
      await settle(t);
      await t.tap(item);
      await settle(t);
      await t.tap(find.text('As a bubble').hitTestable());
      await settle(t);
      await t.tap(find.byTooltip('Insert Romans 12:2'));
      await settle(t);
      expect(find.byType(BubbleView), findsOneWidget);
      expect(of(c).lines.first.pieces[1].part?.words, 'Romans 12:2');

      // Held and dragged to the right of where it stood: there it lies free.
      final from = t.getCenter(find.byType(BubbleView)), g = await t.startGesture(from);
      await t.pump(const Duration(milliseconds: 400));
      await g.moveBy(const Offset(4, 10));
      await t.pump();
      await g.moveBy(const Offset(60, 30));
      await t.pump(const Duration(milliseconds: 50));
      expect((t.getCenter(find.byType(BubbleView).last) - from - const Offset(64, 40)).distance, lessThan(1));
      await g.up();
      await settle(t);
      expect((t.getCenter(find.byType(BubbleView)) - from - const Offset(64, 40)).distance, lessThan(1));
      expect(of(c).lines.expand((l) => l.pieces).map((p) => p.part).nonNulls.single, isA<Placed>());

      await t.tap(find.byType(BubbleView));
      await settle(t);
      expect(find.textContaining('words stand here', findRichText: true), findsWidgets);
      await t.tap(find.byTooltip('Close').hitTestable());
      await settle(t);
      await t.tap(find.byTooltip('Read').hitTestable());
      await settle(t);
      expect(find.byType(BubbleView), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(ark.study.page('s')!.rich.laid.contains('Romans 12:2'), isTrue);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a recording goes from the Audio tab into a study, and its line is dragged', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      await ark.savePage('s', title: 'Talk', text: 'Listen:', section: '');
      await ark.addAudio(Uint8List.fromList([1, 2, 3]), 'Practice', 'm4a', length: const Duration(seconds: 90), wave: '0123456789' * 9);
    });
    await to(t, 'Audio');
    await t.tap(find.byTooltip('More for Practice'));
    await settle(t);
    await t.tap(find.text('Put it in a study'));
    await settle(t);
    await t.tap(find.text('Talk').hitTestable().last);
    await settle(t);
    expect(ark.study.page('s')!.rich.lines.map((l) => l.part.runtimeType), [Null, ClipPart]);
    await t.tap(find.text('Open').hitTestable());
    await settle(t);
    final heard = (ark.player.sound as TestSound).did, line = find.descendant(of: find.byType(ClipCard), matching: find.byType(SeekWave)).hitTestable();
    await t.tap(find.byTooltip('Play Practice').hitTestable());
    await settle(t);
    expect(ark.player.playing, isTrue);
    final r = t.getRect(line), g = await t.startGesture(r.centerLeft + const Offset(2, 0));
    await g.moveBy(const Offset(30, 0));
    await g.moveTo(r.center);
    await t.pump();
    expect(heard.where((d) => d.startsWith('seek')), isEmpty); // not until it's let go
    await g.up();
    await settle(t);
    expect(heard.last, 'seek 45');
    expect(ark.player.at.inSeconds, 45);
    expect(t.takeException(), isNull);
  });

  testWidgets('a verse goes into a new study as a bubble', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    late BuildContext here;
    await to(t, 'Bible');
    await t.tap(find.text('Ro').hitTestable().first);
    await settle(t);
    here = t.element(find.text('Romans 1').hitTestable().first);
    final f = putInScroll(here, ark, verse('Romans 1:16'));
    await settle(t);
    await t.tap(find.text('A new study'));
    await settle(t);
    await t.runAsync(() => f.timeout(const Duration(seconds: 2)));
    expect(ark.study.pages.single.rich.lines.single.pieces.first.part?.words, 'Romans 1:16');
    expect(ark.study.pages.single.name, 'Romans 1:16');
  });
}

String jsonOf(Bubble b) => '${b.op}';
