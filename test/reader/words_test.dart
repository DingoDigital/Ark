import 'dart:math';

import 'package:ark/reader/words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('words and signs, one by one', () {
    const t = '“Don’t be anxious,” he said\u200b—well-known.';
    String cut(Count c) => c.words(t).map((w) => t.substring(w.$1, w.$2)).join('|');
    expect(cut(Count.usual), '“|Don’t|be|anxious|,|”|he|said|—|well-known|.');
    expect(cut(const Count(signs: false)), 'Don’t|be|anxious|he|said|well-known');
    expect(cut(const Count(apostrophe: false, hyphen: false)), '“|Don|’|t|be|anxious|,|”|he|said|—|well|-|known|.');
    expect(Count.usual.span(t, 1, 3), (1, 17));
    expect(Count.usual.span(t, 1, 30), isNull, reason: 'never a guess');
  });

  // Made-up verses, highlighted the way people do, counted each way in turn.
  test('Ark works out how a backup counts its words', () {
    final r = Random(3);
    const words = ['love', 'don’t', 'the', 'long-suffering', 'faith', 'and', 'God’s', 'peace', 'of', 'mind', 'whole-souled', 'joy'];
    String verse() => [
          for (var p = 2 + r.nextInt(3); p > 0; p--) [for (var w = 3 + r.nextInt(5); w > 0; w--) words[r.nextInt(words.length)]].join(' '),
        ].join(', ').replaceFirst(' ', ' “').replaceFirst(',', ',”').replaceFirst(RegExp(r'$'), '.');
    for (final real in Count.all) {
      final marks = <({String text, int start, int end})>[];
      while (marks.length < 80) {
        final t = verse(), w = real.words(t), shift = real.number ? 1 : 0;
        // From the start of a phrase to its end; now and then only some words.
        final starts = [0, for (var i = 1; i < t.length; i++) if (t[i - 1] == ' ' && ',”'.contains(t[i - 2])) i], from = starts[r.nextInt(starts.length)];
        var to = t.indexOf(',', from);
        if (to < 0 || r.nextInt(3) == 0) to = t.length;
        var s = w.indexWhere((x) => x.$1 >= from && x.$2 > x.$1, shift), e = w.lastIndexWhere((x) => x.$2 <= to);
        if (r.nextInt(4) == 0) (s, e) = (min(s + 1, e), max(s + 1, e - 1));
        if (s >= 0 && e < w.length && s <= e) marks.add((text: t, start: s, end: e));
      }
      final got = Count.best(marks);
      expect(got.count, real);
      expect(got.placed, got.of);
    }
  });

  test('a handful of highlights is too few to doubt the usual way', () {
    expect(Count.best([(text: 'one two', start: 0, end: 9)]).count, Count.usual);
  });
}
