import 'dart:math';

/// What's particular about some letters of a paragraph: a footnote's star
/// isn't counted, and what's a link to a scripture is counted in its own way.
class Apart {
  const Apart(this._stars, [this._links = const []]);
  final List<(int, int)> _stars, _links;
  bool call(int i) => _stars.any((o) => i >= o.$1 && i < o.$2);
  bool linked(int i) => _links.any((o) => i >= o.$1 && i < o.$2);
}

/// How JW Library counts the words of a verse or paragraph. A highlight in a
/// backup is "words 3 to 9", and nothing says how they are counted, so Ark
/// tries each likely way on the highlights it holds and keeps the one that
/// fits (docs/READER.md).
class Count {
  const Count({this.apostrophe = true, this.hyphen = true, this.signs = true, this.number = false, this.verses = true, this.anywhere = false});

  /// Whether "don't" and "well-known" are one word, whether each comma and
  /// quote counts, and whether the verse or paragraph number does.
  final bool apostrophe, hyphen, signs, number;

  /// Whether "1:6" is one word. It is where it's a link to a scripture: a page
  /// with six highlights beside the same page in JW Library proves it, and also
  /// that "1:3, 4" is three. A time of day, "10:00", is three: thirteen
  /// highlights on programmes prove that. Ark counted all as three words before
  /// 0.14 ([old]), and then all as one until 0.15.5 ([joined]; recount.dart).
  final bool verses, anywhere;
  Count get old => Count(apostrophe: apostrophe, hyphen: hyphen, signs: signs, number: number, verses: false);
  Count get joined => Count(apostrophe: apostrophe, hyphen: hyphen, signs: signs, number: number, anywhere: true);

  static const usual = Count();
  static final all = [
    usual,
    for (final a in [true, false])
      for (final h in [true, false])
        for (final s in [true, false])
          for (final n in [false, true])
            if (!(a && h && s && !n)) Count(apostrophe: a, hyphen: h, signs: s, number: n),
  ];

  static final _letter = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);
  static final _digit = RegExp(r'\d');
  static final _space = RegExp(r'[\s\u200b\u200c\u200d\u2060\ufeff\u00ad]');

  /// Where each word starts and ends in [text]. [skip]: letters that are
  /// shown but aren't part of the text, such as a footnote's star.
  List<(int, int)> words(String text, {Apart? skip}) {
    final out = <(int, int)>[if (number) (0, 0)];
    bool letter(int i) => i < text.length && !(skip?.call(i) ?? false) && _letter.hasMatch(text[i]);
    for (var i = 0; i < text.length;) {
      if ((skip?.call(i) ?? false) || _space.hasMatch(text[i])) {
        i++;
      } else if (letter(i)) {
        final from = i++;
        while (letter(i) || (i < text.length && letter(i + 1) && (apostrophe && '\u2019\''.contains(text[i]) || hyphen && '-\u2011'.contains(text[i]) || verses && text[i] == ':' && (anywhere || (skip?.linked(i) ?? true)) && _digit.hasMatch(text[i - 1]) && _digit.hasMatch(text[i + 1])))) {
          i++;
        }
        out.add((from, i));
      } else {
        if (signs) out.add((i, i + 1));
        i++;
      }
    }
    return out;
  }

  /// The letters that words [start] to [end] cover, or null if there aren't
  /// that many: then Ark must not guess.
  (int, int)? span(String text, int start, int end, {Apart? skip}) {
    final w = words(text, skip: skip);
    if (end < 0) end = w.length - 1;
    if (start < 0 || end < start || end >= w.length) return null;
    final s = w[start], e = w[end];
    return s.$1 >= e.$2 ? null : (s.$1, e.$2);
  }

  /// The whole words that letters [from] to [to] touch, with the letters they
  /// cover, or null when it's only space.
  ({int first, int last, int from, int to})? touched(String text, int from, int to, {Apart? skip}) {
    final w = words(text, skip: skip);
    final first = w.indexWhere((x) => x.$2 > from && x.$1 < to), last = w.lastIndexWhere((x) => x.$2 > from && x.$1 < to);
    return first < 0 ? null : (first: first, last: last, from: w[first].$1, to: w[last].$2);
  }

  /// For each word, whether it has letters and isn't just a comma.
  List<bool> solid(String text, {Apart? skip}) => [for (final (a, b) in words(text, skip: skip)) a < b && _letter.hasMatch(text.substring(a, b))];

  static const _closing = '.,;:!?)]\u201d\u2019', _opening = '([\u201c\u2018';

  /// How natural this highlight looks under this way of counting. People mark
  /// whole phrases: from the start, or after a pause, to a pause or the end.
  double fit(String text, int start, int end) {
    final w = words(text);
    if (end < 0) return 0; // to the end says nothing
    if (start < 0 || end < start || end >= w.length) return -6;
    if (w[start].$1 >= w[end].$2) return -1;
    var p = 0.0;
    final first = text[w[start].$1], last = text[w[end].$2 - 1];
    if (_closing.contains(first)) p -= 2;
    if (_opening.contains(last)) p -= 2;
    final before = text.substring(0, w[start].$1).trimRight(), after = text.substring(w[end].$2).trimLeft();
    if (before.isEmpty || _closing.contains(before[before.length - 1]) || _opening.contains(first)) p += 1;
    if (after.isEmpty) {
      p += 2;
    } else if (_closing.contains(last) || _closing.contains(after[0])) {
      p += 1;
    }
    return p;
  }

  /// The way of counting that fits [marks] best, and how many of them it can
  /// place. Stays with the usual one unless another is clearly better.
  static ({Count count, int placed, int of}) best(List<({String text, int start, int end})> marks) {
    final step = max(1, marks.length ~/ 600), some = [for (var i = 0; i < marks.length; i += step) marks[i]];
    double score(Count c) => some.fold(0, (n, m) => n + c.fit(m.text, m.start, m.end));
    var chosen = usual;
    if (some.length >= 12) {
      var top = score(usual) + some.length * .12;
      for (final c in all.skip(1)) {
        final s = score(c);
        if (s > top) (chosen, top) = (c, s);
      }
    }
    return (count: chosen, placed: marks.where((m) => chosen.span(m.text, m.start, m.end) != null).length, of: marks.length);
  }

  @override
  bool operator ==(Object other) => other is Count && other.apostrophe == apostrophe && other.hyphen == hyphen && other.signs == signs && other.number == number && other.verses == verses && other.anywhere == anywhere;
  @override
  int get hashCode => Object.hash(apostrophe, hyphen, signs, number, verses);
  @override
  String toString() => 'Count(apostrophe: $apostrophe, hyphen: $hyphen, signs: $signs, number: $number)';
}
