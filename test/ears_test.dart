import 'dart:io';
import 'dart:typed_data';

import 'package:ark/ears.dart';
import 'package:ark/said.dart';
import 'package:ark/vault/change.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sound_code/sound_code.dart';

/// A .wav in place of what the device opens.
class WavCode extends SoundCode {
  WavCode();
  late Int16List pcm;
  int rate = 16000;
  @override
  Future<({int id, int rate, Duration length})> open(Uint8List b) async {
    rate = ByteData.sublistView(b).getUint32(24, Endian.little);
    pcm = Int16List.sublistView(Uint8List.fromList(b.sublist(44, b.length & ~1)));
    return (id: 1, rate: rate, length: Duration(milliseconds: pcm.length * 1000 ~/ rate));
  }

  @override
  Future<Uint8List> read(int id, Duration from, Duration to) async {
    int at(Duration d) => (d.inMilliseconds * rate ~/ 1000).clamp(0, pcm.length);
    return Uint8List.fromList(Uint8List.sublistView(pcm, at(from), at(to)));
  }

  @override
  Future<void> close(int id) async {}
}

void main() {
  // What listens is a hundred megabytes, so it isn't in the repo: where it lies
  // is said from outside, and without it this is left out.
  final dir = Platform.environment['EARS'], lib = Platform.environment['EARS_LIB'], wav = Platform.environment['EARS_WAV'];
  test('a real reading becomes words, with their times and voices', () async {
    final e = Ears(dir!, lib: lib, code: WavCode());
    await e.look();
    expect(e.ready, isTrue);
    final w = Stopwatch()..start();
    var far = 0.0;
    final said = (await e.read(File(wav!).readAsBytesSync(), far: (f, _) => far = f))!;
    // ignore: avoid_print
    print('${w.elapsedMilliseconds} ms, ${said.voices.length} voices, ${said.title}\n${said.text(times: true)}');
    expect(far, greaterThan(.8));
    expect(said.turns, isNotEmpty);
    for (final t in said.turns) {
      for (var i = 1; i < t.at.length; i++) {
        expect(t.at[i], greaterThanOrEqualTo(t.at[i - 1]));
      }
    }
    expect(e.code, isA<WavCode>());
  }, skip: dir == null ? 'needs the files that listen' : false, timeout: const Timeout(Duration(minutes: 2)));

  test('fetched once, going on where it broke off, and never kept when it is not whole', () async {
    final at = Directory.systemTemp.createTempSync('ears');
    addTearDown(() => at.deleteSync(recursive: true));
    final asked = <int>[];
    final e = Ears(at.path, ask: (u, from) async {
      asked.add(from);
      // Breaks off after three thousand bytes, each time; and is never what was promised.
      final n = Ears.parts.first.$3 - from;
      return (from, Stream.fromIterable([Uint8List(n > 3000 ? 3000 : n)]));
    });
    expect(await e.fetch(), isFalse);
    expect(asked, [0, 3000, 6000]);
    expect(e.wrong, contains('whole'));
    expect(at.listSync(), isEmpty);
    expect(e.coming, isNull);
  });

  test('what was said: found, changed, cut, and kept as it is', () {
    final s = Said.empty.and([
      const Turn(0, ['Good', 'morning,', 'Naomi.'], [10, 60, 120]),
      const Turn(0, ['How', 'are', 'you?'], [200, 230, 260]),
      const Turn(1, ['Very', 'well,', 'good', 'morning.'], [400, 450, 500, 560]),
    ]);
    expect(s.turns.length, 2);
    expect(s.at(const Duration(milliseconds: 4600)), (1, 1));
    expect(s.find('good morn'), [((0, 0), 2), ((1, 2), 2)]);
    final named = s.called(1, 'Ruth');
    expect(named.find('ruth'), [((1, 0), 0)]);
    expect(named.text(), 'Voice 1\nGood morning, Naomi. How are you?\n\nRuth\nVery well, good morning.');
    final w = named.write((0, 2), 1, 'my dear Naomi.');
    expect([w.turns[0].text, w.turns[0].at], ['Good morning, my dear Naomi. How are you?', [10, 60, 120, 146, 173, 200, 230, 260]]);
    // Only the paragraph that changed is written again, and it comes back the same.
    final first = named.since(), more = w.since(named);
    expect(more.keys, ['said a']);
    final r = Record('audio', 'x')..take(Change(device: 'one', seq: 1, at: 1, kind: 'audio', id: 'x', fields: first))..take(Change(device: 'one', seq: 2, at: 2, kind: 'audio', id: 'x', fields: more));
    final back = Said.of(r)!;
    expect([for (final t in back.turns) [t.who, t.text, t.at]], [for (final t in w.turns) [t.who, t.text, t.at]]);
    expect(back.names, {1: 'Ruth'});
    final c = named.cut([(const Duration(seconds: 2), const Duration(milliseconds: 2500)), (const Duration(seconds: 4), const Duration(seconds: 6))]);
    expect([for (final t in c.turns) [t.text, t.at]], [['How are', [0, 30]], ['Very well, good morning.', [50, 100, 150, 210]]]);
    expect(s.split((1, 2)).belongs(2, 0).turns.last.who, 0);
  });
}
