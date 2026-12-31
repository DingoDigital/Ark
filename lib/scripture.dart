import 'study.dart' show books;

/// One citation in a text: "Gen 1:1-5", or the "2:4" of "Ge 1:1; 2:4".
class Cite {
  const Cite(this.book, this.chapter, this.verses, this.start, this.end);
  final int book, chapter;

  /// From and to, both included, in the order written.
  final List<(int, int)> verses;

  /// Where it stands in the text.
  final int start, end;

  int get first => verses.first.$1;
  bool has(int verse) => verses.any((v) => verse >= v.$1 && verse <= v.$2);

  /// "Genesis 1:1, 3-5".
  String get name => named(books[book - 1].name);

  /// The same with the book's name in another language.
  String named(String book) => '$book $chapter:${verses.map((v) => v.$1 == v.$2 ? '${v.$1}' : v.$2 >= 999 ? '${v.$1} on' : v.$2 == v.$1 + 1 ? '${v.$1}, ${v.$2}' : '${v.$1}-${v.$2}').join(', ')}';

  @override
  bool operator ==(Object other) => other is Cite && other.name == name;
  @override
  int get hashCode => name.hashCode;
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
      final verses = <(int, int)>[];
      void range(int v) {
        final t = _to.matchAsPrefix(text, end);
        if (t == null || (t[2] == null && int.parse(t[1]!) <= v)) return verses.add((v, v));
        verses.add((v, t[2] != null ? 999 : int.parse(t[1]!)));
        end = t.end;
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
      out.add(Cite(b.number, chapter, verses, from, end));
      final n = _next.matchAsPrefix(text, end);
      if (n == null || b.chapters == 1) break;
      from = at = n.end;
    }
  }
  return out;
}
