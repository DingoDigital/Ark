import 'dart:typed_data';

import 'package:ark/sound.dart';
import 'package:flutter_test/flutter_test.dart';

class _Ear extends Sound {
  int asked = 0;
  void Function(Duration)? at;
  @override
  Future<bool> allowed() async => true;
  @override
  Future<void> start(String path) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<double> level() async {
    asked++;
    return .5;
  }

  @override
  Future<void> play(Uint8List bytes, String type, {required void Function(Duration) at, required void Function(Duration) length, required void Function() done}) async => this.at = at;
}

void main() {
  testWidgets('a recording: nothing is done while it is paused, and little while nobody looks', (t) async {
    final ear = _Ear(), tape = Tape(ear, '/nowhere', (_, _, _) async {});
    var drawn = 0;
    tape.addListener(() => drawn++);
    await tape.start();
    await t.pump(const Duration(seconds: 6));
    expect(ear.asked, inInclusiveRange(40, 51));
    tape.unseen = true;
    ear.asked = drawn = 0;
    await t.pump(const Duration(seconds: 10));
    expect(ear.asked, lessThan(12));
    expect(drawn, 0);
    expect(tape.levels.length, greaterThan(100), reason: 'the line of it stays as long as it is');
    tape.unseen = false;
    await tape.hold();
    ear.asked = drawn = 0;
    await t.pump(const Duration(minutes: 1));
    expect((ear.asked, drawn), (0, 0));
    await tape.on();
    await t.pump(const Duration(seconds: 1));
    expect(ear.asked, greaterThan(5));
    tape.dispose();
  });

  test('how far it is concerns only what shows it', () async {
    final ear = _Ear(), p = Player(ear);
    var all = 0, what = 0;
    p
      ..addListener(() => all++)
      ..what.addListener(() => what++);
    await p.play('a', Uint8List(1), 'audio/mp4', const Duration(minutes: 1));
    for (var i = 0; i < 50; i++) {
      ear.at!(Duration(milliseconds: i * 200));
    }
    expect((all, what), (51, 1));
    await p.hold();
    expect(what, 2);
  });
}
