import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/ears.dart';
import 'package:ark/m4a.dart';
import 'package:ark/said.dart';
import 'package:ark/sound.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sound_code/sound_code.dart';

/// What only a real system can tell about recordings: its AAC, the library that
/// hears words, and the microphone. Run by hand (docs/PIPELINE.md), with
/// "sound" ticked; it fetches what hears words, a hundred megabytes.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const code = SoundCode(), rate = 44100;

  testWidgets('sound goes into a file and comes out the same', (t) async {
    // ignore: avoid_print
    void at(String s) => print('SOUND $s');
    at('at the start');
    // Asked for apart, so it's clear which of the two doesn't answer.
    final dir = await getTemporaryDirectory().timeout(const Duration(seconds: 30), onTimeout: () {
      at('the folder never came');
      return Directory.systemTemp;
    });
    at('folder ${dir.path}');
    final path = '${dir.path}/tone.aac', file = await code.begin(path, rate).timeout(const Duration(seconds: 60));
    at('begun');
    // Ten seconds: a tone, silent from the fourth second to the sixth.
    for (var s = 0; s < 80; s++) {
      await code.add(file, Uint8List.sublistView(Int16List.fromList([for (var i = 0; i < 5512; i++) s >= 32 && s < 48 ? 0 : (sin((s * 5512 + i) * 2 * pi * 440 / rate) * 12000).round()])));
    }
    at('added');
    // Before it's finished it can be read already: nothing is lost if Ark is closed then.
    expect(intoM4a(File(path).readAsBytesSync())?.length ?? Duration.zero, greaterThan(const Duration(seconds: 3)), reason: 'it was ${File(path).lengthSync()} bytes');
    await code.end(file);
    at('ended');
    final m = intoM4a(File(path).readAsBytesSync())!;
    expect(m.length.inMilliseconds, closeTo(10000, 250));
    // ignore: avoid_print
    print('SOUND file: ${m.bytes.length} bytes for ${m.length}');
    final f = await code.open(m.bytes);
    at('opened');
    expect(f.length.inMilliseconds, closeTo(10000, 250));
    double loud(Uint8List b) => loudest(Int16List.sublistView(b));
    Future<Uint8List> part(int a, int z) => code.read(f.id, Duration(milliseconds: a), Duration(milliseconds: z));
    final tone = await part(7000, 8000), none = await part(4600, 5500), again = await part(1000, 2000);
    expect(tone.length / 2, closeTo(f.rate, f.rate * .01));
    expect([loud(tone) > .8, loud(none) < .3, loud(again) > .8], everyElement(isTrue), reason: '${loud(tone)} ${loud(none)} ${loud(again)}');
    // And it is that tone: it goes through zero 880 times a second.
    final s = Int16List.sublistView(tone);
    var turns = 0;
    for (var i = 1; i < s.length; i++) {
      if (s[i] >= 0 != s[i - 1] >= 0) turns++;
    }
    expect(turns, closeTo(880, 10));
    expect(await code.read(f.id, const Duration(seconds: 30), const Duration(seconds: 31)), isEmpty);
    await code.close(f.id);
  });

  testWidgets('words are heard in speech', (t) async {
    await t.runAsync(() async {
      final dir = await getApplicationSupportDirectory(), ears = Ears('${dir.path}/ears');
      expect(await ears.fetch(), isTrue, reason: ears.wrong);
      final ask = await (await HttpClient().getUrl(Uri.parse('https://huggingface.co/csukuangfj/sherpa-onnx-streaming-zipformer-en-kroko-2025-08-06/resolve/572aaf4e2e0c603c3fc2a574d096e755a178faa1/test_wavs/0.wav'))).close();
      final wav = [for (final b in await ask.toList()) ...b];
      final w = Stopwatch()..start(), said = (await ears.read(Uint8List.fromList(wav)))!;
      // ignore: avoid_print
      print('SOUND heard in ${w.elapsedMilliseconds} ms: ${said.text(times: true)}');
      expect(said.turns, isNotEmpty);
      expect(said.turns.expand((t) => t.words).length, greaterThan(8));
    });
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('the microphone is recorded, paused and kept', (t) async {
    await t.runAsync(() async {
      final sound = Sound();
      var may = false;
      for (var i = 0; i < 20 && !may; i++) {
        may = await sound.mic.hasPermission(request: false);
        if (!may) await Future<void>.delayed(const Duration(seconds: 1));
      }
      // The build's Windows has no microphone.
      if (!may || (await sound.mic.listInputDevices()).isEmpty) {
        // ignore: avoid_print
        return print('SOUND no microphone here');
      }
      Taped? got;
      final dir = await getTemporaryDirectory(), tape = Tape(sound, dir.path, (t) async => got = t, newId: () => 'made-up');
      expect(await tape.start(), isNull);
      expect(tape.path, endsWith('.aac'), reason: 'the sound itself has to come');
      await Future<void>.delayed(const Duration(seconds: 3));
      await tape.hold();
      final held = tape.length;
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(tape.length.inMilliseconds, closeTo(held.inMilliseconds, 300));
      await tape.on();
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(await tape.stop(), isNull);
      // ignore: avoid_print
      print('SOUND recorded ${got!.length}, ${got!.bytes.length} bytes');
      expect(got!.length.inMilliseconds, inInclusiveRange(3500, 7000));
      expect(got!.said, isA<Said>());
    });
  }, timeout: const Timeout(Duration(minutes: 2)));
}
