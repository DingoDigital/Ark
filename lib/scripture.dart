import 'dart:math';

import 'study.dart' show books;

/// One citation in a text: "Gen 1:1-5", or the "2:4" of "Ge 1:1; 2:4".
class Cite {
  const Cite(this.book, this.chapter, this.verses, this.start, this.end, [this.letters = const []]);
  final int book, chapter;

  /// From and to, both included, in the order written.
  final List<(int, int)> verses;

  /// The a, b or c behind the first and the last of each, '' where there's
  /// none; empty if there are none at all. "16ab" has both at the first.
  final List<(String, String)> letters;

  /// Where it stands in the text.
  final int start, end;

  int get first => verses.first.$1;
  bool has(int verse) => verses.any((v) => verse >= v.$1 && verse <= v.$2);

  /// "Genesis 1:1, 3-5".
  String get name => named(books[book - 1].name);

  /// The same with the book's name in another language.
  String named(String book) => '$book $chapter:${[
        for (final (i, v) in verses.indexed)
          switch (letters.elementAtOrNull(i) ?? ('', '')) {
            (final a, _) when v.$1 == v.$2 => '${v.$1}$a',
            (final a, _) when v.$2 >= 999 => '${v.$1}$a on',
            (final a, final b) => '${v.$1}$a${v.$2 == v.$1 + 1 && a.isEmpty && b.isEmpty ? ', ' : '-'}${v.$2}$b',
          },
      ].join(', ')}';

  /// The letters of [text], the words of [verse], that are meant. Null where
  /// that's all of them, or where it can't be said for sure ([verseParts]).
  (int, int)? part(int verse, String text) {
    for (final (i, v) in verses.indexed) {
      final (a, b) = letters.elementAtOrNull(i) ?? ('', '');
      if (verse < v.$1 || verse > v.$2) continue;
      final from = verse == v.$1 && a.isNotEmpty ? a.codeUnitAt(0) - 97 : 0;
      final to = v.$1 == v.$2 ? (a.isEmpty ? null : a.codeUnitAt(a.length - 1) - 97) : verse == v.$2 && b.isNotEmpty ? b.codeUnitAt(0) - 97 : null;
      if (from == 0 && to == null) return null;
      final at = verseParts(text, max(from, to ?? 0) > 1 ? 3 : 2);
      if (at == null) return null;
      var end = to == null || to + 1 >= at.length ? text.length : at[to + 1];
      while (end > at[from] && text[end - 1].trim().isEmpty) {
        end--;
      }
      return at[from] == 0 && end >= text.trimRight().length ? null : (at[from], end);
    }
    return null;
  }

  /// [text] as far as it's meant.
  String said(int verse, String text) => switch (part(verse, text)) { (final a, final b) => text.substring(a, b), _ => text };

  @override
  bool operator ==(Object other) => other is Cite && other.name == name;
  @override
  int get hashCode => name.hashCode;
}

// A break in a verse: what stands there, quotation marks behind it, and the gap.
final _break = RegExp('([.?!]|[;:]|[—–]|,)?[”’"\')\\]]*([—–]?)(\\s+|(?<=[—])(?=\\S))');
final _turns = RegExp(r'(?:but|so that|so|for|because|that|yet|nor|or|until|while|although|though|if|when|since|then|who|whom|which|just as|as|therefore)\b', caseSensitive: false), _and = RegExp(r'and\b', caseSensitive: false);

/// Where the parts of a verse begin that people call a, b and c. Nobody ever
/// fixed them, so this is the rule:
///
/// A verse is cut at its strongest break: the end of a sentence, then a
/// semicolon, colon or dash, then a line of poetry, then a comma, more so
/// before "but", "so that" and the like. The nearer to the middle (or to the
/// thirds, for [many] = 3), the more a break counts. If another break is nearly
/// as good, or the best one is weak, it's null: nobody can say for sure.
List<int>? verseParts(String text, [int many = 2]) {
  // Some psalms have a letter of the alphabet under a verse.
  final end = text.replaceFirst(RegExp(r'\n\S{1,2} \[[^\]\n]{2,9}\]\s*$'), '').trimRight().length, all = <({int at, double worth})>[];
  for (final m in _break.allMatches(text)) {
    if (m.end < 8 || end - m.end < 8) continue;
    final line = m[3]!.contains('\n'), dash = m[2]!.isNotEmpty;
    var w = switch (m[1]) { '.' || '?' || '!' => 5.0, ';' || ':' => 3.6, '—' || '–' => 3.2, ',' => 1.0, _ => dash ? 3.2 : 0.0 };
    if (w == 1) w += _turns.matchAsPrefix(text, m.end) != null ? .9 : _and.matchAsPrefix(text, m.end) != null ? .4 : 0;
    if (line) w += w > 3 ? .6 : 1.6;
    if (w > 0) all.add((at: m.end, worth: w));
  }
  // How much a break is worth [want] of the way through: nothing far from it.
  double at(({int at, double worth}) b, double want) {
    final off = (b.at / end - want).abs() * (many == 2 ? 2 : 3);
    return off >= 1 ? 0 : b.worth * (1 - off * off);
  }

  final ways = <(double, List<int>)>[
    if (many == 2) for (final b in all) (at(b, .5), [0, b.at])
    else for (final (i, b) in all.indexed) for (final c in all.skip(i + 1)) if (c.at - b.at > 8) (min(at(b, 1 / 3), at(c, 2 / 3)) * 2, [0, b.at, c.at]),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  if (ways.isEmpty || ways.first.$1 < (many == 2 ? .7 : 1.4)) return null;
  return ways.length > 1 && ways[1].$1 * 1.2 > ways.first.$1 ? null : ways.first.$2;
}

/// The ways each book is written, besides its name and JW Library's own short
/// one: as in the publications ("Gen."), and a few other common ones.
const _also = [
  'gen gn', 'exod exo', 'lev lv', 'num nm', 'deut deu dt', 'josh', 'judg', 'rut', '1sam', '2sam', '1kin 1kgs', '2kin 2kgs', '1chron 1chr', '2chron 2chr', 'ezr', 'neh', 'est esth', '', 'psalm psa pss', 'prov', 'eccl eccles ecc', //
  'song songofsongs songofsol', 'is', 'jerem', 'lam', 'ezek', 'dan', 'hos', '', 'amo', 'obad', '', 'mich', 'nah', 'habak', 'zeph', '', 'zech', '', 'matt mat', 'mk', 'luk lk', 'jn', 'act', 'rom', '1cor', '2cor', 'gal',
  'ephes', 'phil', 'col colos', '1thess 1thes', '2thess 2thes', '1tim', '2tim', 'tit', 'philem phlm', 'heb', 'jam', '1pet', '2pet', '1joh 1jn', '2joh 2jn', '3joh 3jn', '', 'rev',
];

String _bare(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s.]'), '');

/// Every way a book is written, without spaces.
Map<String, int> get bookNames => _byName;
final Map<String, int> _byName = {
  for (final b in books) ...{
    for (final a in _also[b.number - 1].split(' ')) if (a.isNotEmpty) a: b.number,
    _bare(b.short): b.number,
    _bare(b.name): b.number,
  },
};

/// The book somebody means by [typed], also half a name; null if none.
int? bookNamed(String typed) {
  final t = _bare(typed);
  if (t.isEmpty) return null;
  return _byName[t] ?? books.where((b) => _bare(b.name).startsWith(t)).firstOrNull?.number;
}

// Longest first, so "John" doesn't cut short "1 John" or "Jo" "Jonah".
final _book = RegExp(
  '(?<![\\p{L}\\p{N}])(${(_byName.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).map((k) => k == 'songofsolomon' || k == 'songofsongs' || k == 'songofsol' ? k.replaceFirst('songof', r'song\s+of\s+') : RegExp(r'^\d').hasMatch(k) ? '${k[0]}\\s?${k.substring(1)}' : k).join('|')})\\.?\\s{0,3}(?=\\d|ch(?:apter|\\.)?\\s+\\d)',
  caseSensitive: false,
  unicode: true,
);
// Also "12 v 5" and "12 verse 5"; "12.5" only after a name with its capital.
final _place = RegExp(r'(?:ch(?:apter|\.)?\s+)?(\d{1,3})\s{0,2}(?::|,?\s?v(?:erses?|v?\.)?(?![a-z]))\s{0,2}(\d{1,3})(?!\d)', caseSensitive: false), _dotted = RegExp(r'(\d{1,3})\.(\d{1,3})(?![\d%]|\.\d)'), _alone = RegExp(r'(\d{1,3})(?![\d:])');
// "16b", "16ab" and "16a, b"; "16 a friend" and "16ff" are something else.
final _letters = RegExp(r'(a\s?[,-]?\s?b(?:\s?[,-]?\s?c)?|b\s?[,-]?\s?c|[abc])(?![\p{L}\p{N}])', caseSensitive: false, unicode: true), _letter = RegExp(r'[abc](?![\p{L}\p{N}])', caseSensitive: false, unicode: true);
final _to = RegExp(r'\s?[-–—]\s?(\d{1,3})(\s?:\s?\d{1,3})?(?!\d)'), _more = RegExp(r',\s?(\d{1,3})(?!\d|\s?:)'), _next = RegExp(r'\s?[;,]\s?(?=\d{1,3}\s?:\s?\d)');

/// Everything a text cites, in order. [last]: how many verses a chapter has,
/// if that's known, so "Genesis 1:99" is left alone.
List<Cite> citesIn(String text, {int? Function(int book, int chapter)? last}) {
  final out = <Cite>[];
  for (final m in _book.allMatches(text)) {
    if (out.isNotEmpty && m.start < out.last.end) continue;
    // "I am 5:30 late" is no Amos, "it is 1:15" no Isaiah.
    if (const {'am', 'is'}.contains(m[1])) continue;
    final b = books[_byName[_bare(m[1]!)]! - 1];
    var from = m.start, at = m.end;
    while (true) {
      final p = _place.matchAsPrefix(text, at) ?? (at == m.end && RegExp(r'^(\d\s*)?[A-Z]').hasMatch(m[1]!) ? _dotted.matchAsPrefix(text, at) : null), one = p == null && b.chapters == 1 && at == m.end ? _alone.matchAsPrefix(text, at) : null;
      if (p == null && one == null) break;
      final chapter = one != null ? 1 : int.parse(p![1]!), first = int.parse(one != null ? one[1]! : p![2]!), most = last?.call(b.number, chapter) ?? 176;
      if (chapter < 1 || chapter > b.chapters || first < 1 || first > most) break;
      var end = (one ?? p)!.end;
      final verses = <(int, int)>[], letters = <(String, String)>[];
      String letter(RegExp which) {
        final l = which.matchAsPrefix(text, end);
        if (l == null) return '';
        end = l.end;
        return l[0]!.toLowerCase().replaceAll(RegExp('[^abc]'), '');
      }

      void range(int v) {
        final a = letter(_letters), t = _to.matchAsPrefix(text, end);
        if (t == null || (t[2] == null && int.parse(t[1]!) <= v)) {
          verses.add((v, v));
          letters.add((a, ''));
          return;
        }
        verses.add((v, t[2] != null ? 999 : int.parse(t[1]!)));
        end = t.end;
        final b = letter(_letter);
        letters.add((a, t[2] != null ? '' : b));
      }

      range(first);
      while (true) {
        final n = _more.matchAsPrefix(text, end);
        // The "2" of "Ge 1:1, 2 Timothy 1:3" begins the next book.
        if (n == null || _book.matchAsPrefix(text, n.end - n[1]!.length) != null) break;
        final v = int.parse(n[1]!);
        if (v <= verses.last.$2 || v > most) break;
        end = n.end;
        range(v);
      }
      out.add(Cite(b.number, chapter, verses, from, end, letters.any((l) => l.$1.isNotEmpty || l.$2.isNotEmpty) ? letters : const []));
      final n = _next.matchAsPrefix(text, end);
      if (n == null || b.chapters == 1) break;
      from = at = n.end;
    }
  }
  return out;
}
