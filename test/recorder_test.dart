import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:ark/ears.dart';
import 'package:ark/home.dart';
import 'package:ark/go.dart';
import 'package:ark/player.dart';
import 'package:ark/writing.dart';
import 'package:ark/recording.dart';
import 'package:ark/rich.dart';
import 'package:ark/said.dart';
import 'package:ark/sound.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:sound_code/sound_code.dart';

import 'm4a_test.dart' show adts;
import 'app_test.dart' show press, to;
import 'try_ark.dart';

/// Makes files of the right kind, with nothing in them that can be heard.
class FakeCode extends SoundCode {
  FakeCode();
  final paths = <int, String>{}, samples = <int, int>{};
  int asked = 0;
  @override
  Future<int> begin(String path, int rate, {int bits = 64000}) async {
    paths[++asked] = path;
    samples[asked] = 0;
    File(path).writeAsBytesSync(const []);
    return asked;
  }

  @override
  Future<void> add(int file, Uint8List pcm) async => samples[file] = samples[file]! + pcm.length ~/ 2;
  @override
  Future<void> end(int file) async => File(paths[file]!).writeAsBytesSync(adts(samples[file]! ~/ 1024));
  @override
  Future<({int id, int rate, Duration length})> open(Uint8List b) async => (id: 9, rate: 44100, length: const Duration(seconds: 10));
  @override
  Future<Uint8List> read(int id, Duration from, Duration to) async {
    const all = Duration(seconds: 10);
    final z = to < all ? to : all;
    return z <= from ? Uint8List(0) : Uint8List((z - from).inMilliseconds * 441 ~/ 10 * 2);
  }

  @override
  Future<void> close(int id) async {}
}

/// A microphone that gives the sound itself.
class Mic extends TestSound {
  final fake = FakeCode();
  StreamController<Uint8List>? all;
  bool paused = false;
  @override
  SoundCode? get code => fake;
  @override
  Future<Stream<Uint8List>> listen(int rate) async => (all = StreamController()).stream;
  bool _any = false;
  void hears(Duration d) => (this.._any = true).all!.add(Uint8List(d.inMilliseconds * 441 ~/ 10 * 2));

  /// An eighth of a second of something, louder and softer.
  void sings(int i) {
    final top = 300 + 14000 * (sin(i * .7) * sin(i * .23)).abs();
    all!.add(Uint8List.sublistView(Int16List.fromList([for (var k = 0; k < 5512; k++) (sin(k * .2) * top).round()])));
  }

  @override
  Future<void> pause() async => paused = true;
  @override
  Future<void> resume() async => paused = false;
  @override
  Future<void> stop() async {
    if (!_any) hears(const Duration(seconds: 1));
    unawaited(all?.close());
  }
}

class FakeEars extends Ears {
  FakeEars() : super('/nowhere');
  void Function(Heard)? on;
  Said whole = Said.empty;
  @override
  bool get can => true;
  @override
  bool get ready => true;
  @override
  Future<void> look() async {}
  @override
  Future<Ear?> listen(void Function(Heard) on) async {
    this.on = on;
    return null;
  }

  @override
  Future<Said?> read(Uint8List bytes, {void Function(double, Said)? far, bool Function()? stop, Future<void> Function()? wait}) async => whole;
}

final talk = Said.empty.and([
  const Turn(0, ['Good', 'morning,', 'everyone.'], [20, 70, 130]),
  const Turn(1, ['The', 'harvest', 'is', 'great.'], [300, 330, 380, 400]),
  const Turn(0, ['So', 'the', 'harvest', 'begins.'], [700, 730, 760, 820]),
]);

/// A made-up talk of a few paragraphs.
final madeUpTalk = () {
  var at = 30;
  Turn says(int who, String s) {
    at += 60;
    return Turn(who, s.split(' '), [for (final w in s.split(' ')) at += 12 + w.length * 4]);
  }

  return Said([
    says(0, 'Good morning, everyone. It\'s good to see so many of you here, in spite of the rain. Today we look at a harvest, and at somebody who came to it with nothing.'),
    says(1, 'May I ask something first? Was it usual for a stranger to walk behind the workers?'),
    says(0, 'It was. Whatever was left at the edges stayed there for them, so the harvest was for everybody. She asked kindly, and she worked from the morning until late.'),
    says(0, 'And look at what the owner does. He doesn\'t only let her stay: he tells his men to leave a little more than they had to.'),
  ], const {0: 'Speaker'});
}();

void main() {
  Future<(Ark, Mic, FakeEars)> start(WidgetTester t, [Size size = const Size(400, 860)]) async {
    final mic = Mic(), ears = FakeEars(), ark = await open(t, size, samples: false, sound: mic);
    ark.ears = ears;
    return (ark, mic, ears);
  }

  testWidgets('recorded in a study: it stands there at once, goes on elsewhere, and is kept in it', (t) async {
    final (ark, mic, ears) = await start(t);
    await t.runAsync(() => ark.savePage('s', title: 'Ruth', text: 'Before', section: ''));
    final go = Go.maybeOf(t.element(find.byType(Dashboard)))!;
    go.page(ark.study.page('s'));
    await settle(t);
    t.widget<ReadOrWrite>(find.byType(ReadOrWrite)).onChanged(false);
    await settle(t);
    await press(t, find.byTooltip('Put something in').hitTestable());
    await press(t, find.text('Record'));
    await settle(t, until: () => ark.tape.going);
    final id = ark.tape.id;
    bool there() => ark.study.page('s')!.rich.lines.any((l) => switch (l.part) { final ClipPart c => c.id == id, _ => false });
    await settle(t, until: there);
    expect(there(), isTrue);
    mic.hears(const Duration(seconds: 3));
    ears.on!(Heard(talk.turns.take(1).toList(), 'and then'));
    await settle(t);
    expect(ark.tape.length, const Duration(seconds: 3));
    // Something else meanwhile: a small window shows how it is.
    expect(find.byType(TapeBox), findsOneWidget);
    final small = find.descendant(of: find.byType(TapeBox), matching: find.text('0:03')).hitTestable();
    expect(small, findsOneWidget);
    await t.drag(small, const Offset(-40, -200));
    await settle(t);
    await press(t, small);
    expect(find.byType(RecorderPage), findsOneWidget);
    expect(find.textContaining('everyone.', findRichText: true), findsOneWidget);
    expect(find.text('and then'), findsOneWidget);
    expect(small, findsNothing);
    await press(t, find.byTooltip('Pause').hitTestable());
    expect((mic.paused, ark.tape.now), (true, Taping.paused));
    await press(t, find.byTooltip('Go on').hitTestable());
    mic.hears(const Duration(seconds: 2));
    await press(t, find.text('Keep').hitTestable());
    await settle(t, until: () => ark.clips.isNotEmpty);
    await settle(t);
    final c = ark.clips.single;
    expect((c.id, c.title.startsWith('Ruth')), (id, true));
    expect(c.length.inMilliseconds, closeTo(5000, 60));
    expect(ark.saidIn(id)!.turns.single.text, 'Good morning, everyone.');
    expect(find.byType(RecorderPage), findsNothing);
    expect(find.byType(ClipCard), findsOneWidget);
    expect(find.byTooltip('Play ${c.title}').hitTestable(), findsOneWidget);
  });

  testWidgets('a recording Ark was closed in the middle of is saved the next time', (t) async {
    final (ark, mic, _) = await start(t);
    await t.runAsync(() async {
      await ark.tape.start();
      mic.hears(const Duration(seconds: 4));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final path = ark.tape.path.replaceFirst('recording-', 'recording-1'), id = ark.tape.id;
      // As the file stands then: up to where it was, with half a piece at the end.
      await ark.tape.drop();
      final b = adts(160);
      File(path).writeAsBytesSync(Uint8List.sublistView(b, 0, b.length - 9));
      await ark.rescue();
      expect(ark.clips.single.id, id);
      expect(ark.clips.single.length.inMilliseconds, 159 * 1024 * 1000 ~/ 44100);
      expect(File(path).existsSync(), isFalse);
    });
  });

  testWidgets('its words: written down, found, heard from, changed, named and cut', (t) async {
    final (ark, mic, ears) = await start(t);
    ears.whole = talk;
    await t.runAsync(() => ark.addAudio(Uint8List.fromList([1, 2, 3]), 'Practice', 'm4a', length: const Duration(seconds: 10), id: 'a'));
    await to(t, 'Audio');
    await press(t, find.text('Practice'));
    await press(t, find.text('Write down the words'));
    await settle(t, until: () => ark.saidIn('a') != null);
    await settle(t);
    expect(find.text('Voice 1'), findsNWidgets(2));
    final words = find.textContaining('The harvest is great.', findRichText: true);
    expect(words, findsOneWidget);
    await press(t, find.byTooltip('Find in this recording'));
    await t.enterText(find.byType(TextField).hitTestable(), 'harvest');
    await settle(t);
    expect(find.text('1/2'), findsOneWidget);
    await press(t, find.byTooltip('The next'));
    expect(find.text('2/2'), findsOneWidget);
    await press(t, find.byTooltip('Done'));
    // The first word of the second voice.
    await t.tapAt(t.getTopLeft(words) + const Offset(8, 12));
    await settle(t);
    expect(ark.player.id, 'a');
    expect((ark.player.sound as TestSound).did, contains('seek 2'));
    await press(t, find.text('Voice 2'));
    await press(t, find.text('Give this voice a name'));
    await t.enterText(find.byType(TextField).hitTestable(), 'Boaz');
    await settle(t);
    await press(t, find.text('Keep').hitTestable());
    await settle(t, until: () => ark.saidIn('a')!.names.isNotEmpty);
    await settle(t);
    expect(find.text('Boaz'), findsOneWidget);
    await t.longPressAt(t.getTopLeft(words) + const Offset(8, 12));
    await settle(t);
    await press(t, find.text('Change "The"'));
    await t.enterText(find.byType(TextField).hitTestable(), 'Our');
    await settle(t);
    await press(t, find.text('Change').hitTestable());
    await settle(t, until: () => ark.saidIn('a')!.turns[1].words.first == 'Our');
    expect(ark.saidIn('a')!.turns[1].text, 'Our harvest is great.');
    expect(ark.heardIn(ark.clips.single, 'harvest begins'), contains('So the harvest begins.'));
    await settle(t);
    String? id;
    ark.scribe.cut(ark.clips.single, [(const Duration(seconds: 3), const Duration(seconds: 6))], 'Cut').then((i) => id = i).ignore();
    await settle(t, until: () => id != null);
    final cut = ark.saidIn(id!)!;
    expect([cut.turns.single.text, cut.turns.single.at.first, [...cut.names.values]], ['Our harvest is great.', 0, ['Boaz']]);
    expect(ark.clips.firstWhere((c) => c.id == id).length.inMilliseconds, closeTo(3000, 40));
    expect(ark.clips.length, 2);
  });
}
