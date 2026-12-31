import 'package:ark/marking.dart';
import 'package:ark/reader/words.dart';
import 'package:ark/recount.dart';
import 'package:ark/vault/change.dart';
import 'package:flutter_test/flutter_test.dart';

/// Made up, but with references where the page in his screenshot has them.
const text = 'We all “go through various things,” so we sometimes need a friend. (1 Pet. 1:6) Just as we like it, we should be quick to give it. (Matt. 7:12) So do that. (2 Cor. 1:3, 4; 1 Thess. 4:18) We do so, not because we must, but because we want to.';

void main() {
  const now = Count.usual;
  final old = now.old;
  (int, int) at(Count c, String s) {
    final from = text.indexOf(s), t = c.touched(text, from, from + s.length)!;
    return (t.first, t.last);
  }

  test('a reference is one word, as JW Library counts it', () {
    String cut(Count c, String t) => c.words(t).map((w) => t.substring(w.$1, w.$2)).join('|');
    expect(cut(now, '(2 Cor. 1:3, 4; 1 Thess. 4:18) So: yes.'), '(|2|Cor|.|1:3|,|4|;|1|Thess|.|4:18|)|So|:|yes|.');
    expect(cut(old, 'Matt. 7:12'), 'Matt|.|7|:|12');
    // How far off it was: two words for each reference before it.
    expect((at(old, 'quick to give').$1 - at(now, 'quick to give').$1, at(old, 'not because').$1 - at(now, 'not because').$1), (2, 8));
    final (a, b) = at(now, 'not because we must');
    expect(text.substring(now.span(text, a, b)!.$1, now.span(text, a, b)!.$2), 'not because we must');
  });

  test('what Ark marked before stays on its words, and what JW Library numbered stays as it is', () {
    const place = 'w26|202604|0|||101||0';
    final all = Records();
    var seq = {'ark': 0, 'ark.jw': 0};
    void put(String who, String id, Map<String, Object?> f) => all.add([Change(device: who, seq: seq[who] = seq[who]! + 1, at: 1000 + seq['ark']! + seq['ark.jw']!, kind: 'mark', id: id, fields: f, seen: {for (final o in seq.keys) if (o != who && seq[o]! > 0) o: seq[o]!})]);
    List<Object?> words(Count c, String s) => [1, 7, at(c, s).$1, at(c, s).$2];
    Map<String, Object?> mark(Count c, String s) => {'colour': 1, 'place': place, 'words': [words(c, s)]};

    put('ark.jw', 'theirs', mark(now, 'not because we must, but because we want to'));
    put('ark', 'mine', mark(old, 'quick to give it'));
    put('ark', 'before', mark(old, 'sometimes need'));
    // Restored in JW Library, and come back from it: still the old numbers.
    put('ark', 'back', mark(old, 'So do that'));
    put('ark.jw', 'back', mark(old, 'So do that'));
    // Theirs, cut short by one of Ark's: it still begins where it did.
    put('ark.jw', 'cut', mark(now, 'We do so, not because'));
    put('ark', 'cut', {'words': [[1, 7, at(now, 'We do so').$1, at(old, 'so, not').$1]], 'resized': true});
    put('ark', 'new', {...mark(now, 'like it'), 'count': OldWords.newCount});

    String shown(String id) {
      final [_, _, int a, int b] = (all['mark/$id']!['words']! as List).single as List;
      final s = now.span(text, a, b)!;
      return text.substring(s.$1, s.$2);
    }

    final o = OldWords(all);
    expect(o.places[place]!.map((r) => r.id).toSet(), {'mine', 'before', 'back', 'cut'});
    for (final e in o.edits(place, {7: (text: text, skip: null)}, now)) {
      put('ark', e.id, e.fields);
    }
    expect({for (final id in ['theirs', 'mine', 'before', 'back', 'cut', 'new']) id: shown(id)}, {
      'theirs': 'not because we must, but because we want to', 'mine': 'quick to give it', 'before': 'sometimes need', 'back': 'So do that', 'cut': 'We do so', 'new': 'like it', //
    });
    expect(OldWords(all).places, isEmpty, reason: 'once is enough');
    // Without the text nothing is guessed.
    put('ark', 'later', mark(old, 'quick to give it'));
    expect(OldWords(all).edits(place, const {}, now), isEmpty);
  });

  test('a new highlight says how it was counted', () {
    final made = marking(marks: const [], place: 'p', words: const [[1, 7, 2, 3]], colour: 1);
    expect(made.edits.single.fields['count'], OldWords.newCount);
  });
}
