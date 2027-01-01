import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ark/cover.dart';
import 'package:ark/delve.dart';
import 'package:ark/reader/hands.dart';
import 'package:ark/reader/shelf.dart';
import 'package:ark/search.dart' show wordsIn;
import 'package:flutter_test/flutter_test.dart';

final said = () {
  final v = Random(7);
  return [for (var i = 0; i < 2500; i++) String.fromCharCodes([for (var n = 3 + v.nextInt(7); n > 0; n--) 97 + v.nextInt(26)])];
}();

/// A made-up issue as big as a real one: 18 articles of 30 paragraphs.
Uint8List issue(int seed) {
  final r = Random(seed), z = Archive();
  void add(String n, String s) => z.addFile(ArchiveFile.bytes(n, utf8.encode(s)));
  z.addFile(ArchiveFile.bytes('OEBPS/images/1_E_cvr.jpg', [for (var i = 0; i < 60000; i++) r.nextInt(256)]));
  add('OEBPS/toc.xhtml', '<body><nav><ol>${[for (var a = 0; a < 18; a++) '<li><a href="${100 + a}.xhtml">Article $a</a></li>'].join()}</ol></nav></body>');
  for (var a = 0; a < 18; a++) {
    add('OEBPS/${100 + a}.xhtml', '<html><body><div class="bodyTxt">${[for (var p = 1; p <= 30; p++) '<p data-pid="$p">${[for (var w = 0; w < 65; w++) said[(2500 * pow(r.nextDouble(), 4)).floor()]].join(' ')}</p>'].join()}</div></body></html>');
  }
  return ZipEncoder().encodeBytes(z);
}

/// jw.org as it would see Ark: what's asked, and how much at once.
class Seen {
  Seen(this.dir) {
    shelf = Shelf('$dir/publications', get: (u, {from, to}) async {
      asked++;
      most = max(most, ++now);
      try {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (down) throw const NoLine();
        if (u.host == 'b.jw-cdn.org') return utf8.encode(jsonEncode({'pubName': 'Made up', 'files': {'E': {'EPUB': [{'filesize': file.length, 'file': {'url': 'https://cfp2.jw-cdn.org/w.epub'}}]}}}));
        sent += to! - from! + 1;
        return Uint8List.sublistView(file, from, to + 1);
      } finally {
        now--;
      }
    });
  }
  final String dir;
  static final file = issue(1);
  late final Shelf shelf;
  int asked = 0, now = 0, most = 0, sent = 0;
  bool down = false;
}

/// Processor time of this whole program, all its threads, in ms.
int cpu() {
  final s = File('/proc/self/stat').readAsStringSync().split(') ').last.split(' ');
  return (int.parse(s[11]) + int.parse(s[12])) * 10;
}

Future<void> until(bool Function() f) async {
  for (var i = 0; i < 3000 && !f(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

List<String> issues(int n) => [for (var i = 0; i < n; i++) 'w|${(1990 + i ~/ 12) * 10000 + (i % 12 + 1) * 100}'];

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('modest'));
  tearDown(() => dir.deleteSync(recursive: true));
  final measure = Platform.environment['MEASURE'] != null;

  test('measure', skip: !measure, () async {
    void say(String s) => stdout.writeln('## $s');
    final s = Seen(dir.path), d = Delve(s.shelf);
    var c = cpu();
    final w = Stopwatch()..start();
    await d.start((name: 'x', all: issues(40)));
    await until(() => !d.busy);
    say('40 issues: ${s.asked} requests, ${s.most} at once, ${s.sent ~/ 1000} KB, cpu ${cpu() - c} ms, ${w.elapsedMilliseconds} ms');

    final all = Seen('${dir.path}/b'), e = Delve(all.shelf);
    e.start((name: 'x', all: issues(30))).ignore();
    Covers.on(all.shelf).ahead(issues(80).skip(40));
    for (final k in issues(30).reversed.take(20)) {
      all.shelf.open(k).then((v) => all.shelf.article(v, 100)).ignore();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await until(() => !e.busy && all.now == 0);
    say('everything at once: ${all.most} requests at once');

    final one = File('${dir.path}/publications/words').parent, words = Directory('${one.path}/words');
    // Two hundred that differ, as an older Ark kept them.
    String para = '';
    for (var i = 0; i < 200; i++) {
      final r = Random(100 + i), all = [for (var a = 0; a < 18; a++) [a, 'x', [for (var p = 1; p <= 30; p++) [p, [for (var w = 0; w < 65; w++) said[(2500 * pow(r.nextDouble(), 4)).floor()]].join(' ')]]]];
      File('${words.path}/g-${19000000 + i}.gz').writeAsBytesSync(gzip.encode(utf8.encode(jsonEncode(all))));
      if (i == 50) para = (((all[3][2] as List)[5]) as List)[1] as String;
    }
    final mixed = para.split(' ').take(8).toList();
    say('beside ${await words.list().where((f) => f.path.endsWith('.pairs')).first.then((f) => f.statSync().size)} bytes each');
    c = cpu();
    await s.shelf.told(para.split(' ').take(7).join(' ')).drain<void>();
    say('a sentence the old way in 240: cpu ${cpu() - c} ms');
    c = cpu();
    await s.shelf.catchUp();
    say('getting 200 ready once: cpu ${cpu() - c} ms');
    for (final q in [para.split(' ').take(7).join(' '), ([...mixed]..shuffle(Random(1))).join(' '), 'the quick brown fox']) {
      c = cpu();
      w.reset();
      await s.shelf.told(q).drain<void>();
      say('a sentence in 240 publications: cpu ${cpu() - c} ms, ${w.elapsedMilliseconds} ms');
    }
    for (var i = 0; i < 300; i++) {
      final at = Directory('${one.path}/g-${19000000 + i}')..createSync();
      for (var n = 0; n < 12; n++) {
        File('${at.path}/$n.xhtml').writeAsStringSync('<p data-pid="1">some made up words stand here in it</p>');
      }
      File('${at.path}/index.json').writeAsStringSync(File('${one.path}/w-19900100/index.json').readAsStringSync());
    }
    for (final (name, f) in [('tidy after each page', s.shelf.tidy), ('titles', s.shelf.titles), ('passages', s.shelf.passages), ('passages again', s.shelf.passages)]) {
      c = cpu();
      w.reset();
      await f();
      say('$name, 300 publications: cpu ${cpu() - c} ms, ${w.elapsedMilliseconds} ms');
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  Delve delve(Seen s, [void Function(List<String>)? keep]) => Delve(s.shelf, keep: keep, waits: const Duration(milliseconds: 30));

  test('however much is asked for, little happens at once', () async {
    final s = Seen(dir.path), d = delve(s);
    for (final (i, k) in issues(40).indexed) {
      d.start((name: '$i', all: [k])).ignore();
    }
    Covers.on(s.shelf).ahead(issues(60).skip(40));
    final read = [for (final k in issues(20)) s.shelf.open(k).then((v) => s.shelf.article(v, 100))];
    await Future.wait(read);
    await until(() => d.all == 40 && !d.busy && s.now == 0);
    expect(d.done, 40);
    expect(s.most, lessThanOrEqualTo(4));
    // The list, the contents and all pages: not each page by itself.
    expect(s.asked, lessThan(40 * 7 + 20 * 4));
    expect(await s.shelf.lookedIntoAll(), hasLength(40));
  });

  test('a lost connection only makes it wait, and it goes on by itself', () async {
    final s = Seen(dir.path), names = <List<String>>[], d = delve(s, names.add);
    s.down = true;
    await d.start((name: 'some', all: issues(6)));
    await until(() => d.wrong.isNotEmpty);
    expect(d.busy, isTrue);
    expect(d.wrong, contains('by itself'));
    expect(names.last, ['some']);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(s.asked, lessThan(12), reason: 'asked less and less');
    s.down = false;
    await until(() => !d.busy);
    expect((d.done, d.wrong), (6, ''));
    expect(names.last, isEmpty);
  });

  test('what was asked for is remembered till it is here', () async {
    final s = Seen(dir.path), names = <List<String>>[], d = delve(s, names.add), seam = Delve.seams(DateTime(2026)).firstWhere((x) => x.name == 'Meeting Workbook');
    await d.resume([seam.name], now: DateTime(2016, 4));
    expect(names.last, ['Meeting Workbook']);
    await until(() => !d.busy);
    expect(names.last, isEmpty);
    expect(d.done, greaterThan(0));
  });

  test('a phone in a pocket begins nothing new', () async {
    final s = Seen(dir.path), d = delve(s);
    s.shelf.hands.resting = true;
    await d.start((name: 'some', all: issues(3)));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(s.asked, 0);
    s.shelf.hands.resting = false;
    await until(() => !d.busy);
    expect(d.done, 3);
  });

  test('a full device: nothing is fetched for nothing, and it goes on once there is room', () async {
    final s = Seen(dir.path), d = delve(s);
    final inTheWay = File('${dir.path}/publications')..writeAsStringSync('');
    await d.start((name: 'some', all: issues(30)));
    await until(() => d.wrong.isNotEmpty);
    expect(d.wrong, contains('no room'));
    expect((d.busy, d.done), (true, 0));
    expect(s.asked, lessThan(20));
    inTheWay.deleteSync();
    await until(() => !d.busy);
    expect(d.done, 30);
  });

  test('hundreds opened: only the last few stay in memory, and one that is looked for now does not wait', () async {
    final s = Seen(dir.path);
    for (final k in issues(80)) {
      await s.shelf.open(k);
    }
    expect(s.shelf.inMemory, lessThanOrEqualTo(30));
    final h = Hands(), going = [for (var i = 0; i < 2; i++) Completer<void>()], did = <String>[];
    for (final g in going) {
      h.take(() => g.future).ignore();
    }
    h.take(() async => did.add('later')).ignore();
    await h.take(() async => did.add('now'), first: true);
    expect(did, ['now']);
    for (final g in going) {
      g.complete();
    }
  });

  test('sparing the battery: one at a time', () async {
    final h = Hands()..saves = () async => true;
    var now = 0, most = 0;
    await h.take(() async {});
    await Future.wait([for (var i = 0; i < 12; i++) h.take(() async {
      most = max(most, ++now);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      now--;
    })]);
    expect(most, 1);
  });

  test('a sentence is found just as before, without reading what cannot have it', () {
    final r = Random(5), few = ['love', 'faith', 'the', 'of', 'and', 'was', 'kingdom', 'hope', 'in', 'to', 'he', 'Jehovah’s', 'anxious', 'peace', 'not', 'be', 'Midʹi·an’s', 'Élan', 'don’t', 'self-control', '(1)', '“So', 'É', 'λόγος', 'Café.’', "Paul's", 'of—the'];
    String some(int n) => [for (var i = 0; i < n; i++) few[r.nextInt(few.length)]].join(' ');
    var left = 0;
    for (var i = 0; i < 4000; i++) {
      final texts = [for (var n = 0; n < 4; n++) some(14)], from = texts[0].split(' ').skip(r.nextInt(5)).take(3 + r.nextInt(6)).toList();
      if (r.nextBool()) from[r.nextInt(from.length)] = few[r.nextInt(few.length)];
      var typed = from.join(' ');
      if (r.nextBool()) typed = typed.substring(0, max(5, typed.length - r.nextInt(3)));
      final asked = [for (final w in wordsIn(typed)) w.word], may = Pairs.most(Pairs.of(texts), asked), has = texts.map((t) => tells(asked, t).score).reduce(max);
      expect(may, greaterThanOrEqualTo(has), reason: '$asked in $texts');
      if (may == 0) left++;
      final quick = Quick(asked);
      for (final t in texts) {
        expect(quick.tells(t), tells(asked, t).score > 0, reason: '$asked in $t');
      }
    }
    expect(left, greaterThan(200));
  });
}
