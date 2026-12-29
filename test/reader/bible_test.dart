import 'dart:io';

import 'package:ark/reader/bible.dart';
import 'package:ark/study.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reads a chapter page laid out like the real ones, with made-up words. The
/// whole download is tried with `ARK_BIBLE=1 flutter test test/reader`.
void main() {
  test('verses without numbers, footnote marks or the way around', () {
    const page = '<html><head><title>x</title></head><body class="x"><p class="w_navigation w_biblebookname"><a href="a">Made up</a></p>'
        '<header><h1><strong>MADE UP</strong></h1></header><p class="p1 sw">A song.</p><p id="p65" class="sb"><span id="chapter12"></span><span id="chapter12_verse1"></span><span class="w_ch"><strong>12</strong> </span>First &amp; words,<a epub:type="noteref" href="#f">*</a> then\n more. '
        '<span id="chapter12_verse2"></span><strong><sup>2</sup></strong> A line&#8217;s end</p><p class="sl">and the next.</p><div class="groupFootnote"><p>* Left out</p></div></body></html>';
    expect(Bible.read(page, 12), {0: 'A song.', 1: 'First & words, then more.', 2: 'A line’s end\nand the next.'});
  });

  test('the real download is whole', () async {
    await HttpOverrides.runZoned(() async {
      final d = Directory.systemTemp.createTempSync('bible');
      final b = await Bible.fetch(d.path, (_) {});
      var verses = 0;
      final odd = <String>[];
      for (final k in books) {
        for (var c = 1; c <= k.chapters; c++) {
          final x = b.chapter(k.number, c);
          verses += x.keys.where((v) => v > 0).length;
          for (final e in x.entries) {
            if (RegExp(r'[<>*\u0001]|&\w+;|^\d+ ?[A-Z“]').hasMatch(e.value)) odd.add('${k.short} $c:${e.key}');
            if (e.key == 0 && k.short != 'Ps' && k.short != 'La') odd.add('${k.short} $c has a line above');
          }
        }
      }
      // ignore: avoid_print
      print('$verses verses, ${File('${d.path}/bible-E.gz').lengthSync() ~/ 1024} KB; odd: ${odd.length} ${odd.take(8)}');
      expect(verses, 31078);
      expect(odd, isEmpty);
      d.deleteSync(recursive: true);
    });
  }, skip: Platform.environment['ARK_BIBLE'] == null ? 'needs ARK_BIBLE and the internet' : false);
}
