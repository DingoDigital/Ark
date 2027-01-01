import '../jw/place.dart';
import 'article.dart';

/// A place in a publication that a text refers to, such as "w18.06 7 ¶16",
/// "lff lesson 5" or "Song 138". Only the place: its words are looked up when
/// it's opened (docs/READER.md).
class PubCite {
  const PubCite(this.publication, this.name, {this.document, this.first, this.last, this.page, this.pageTo, this.part, this.from, this.to, this.title = '', this.words = '', this.start = 0, this.end = 0});

  /// As `Place.publication` has it: `w|20180600`.
  final String publication;

  /// The way it's written.
  final String name;

  /// JW Library's number of the article, and of its paragraphs.
  final int? document, first, last;

  /// Or as people write it: the page, or the lesson, chapter or song; and the
  /// numbers printed at the paragraphs.
  final int? page, pageTo, part, from, to;

  /// The article's name, where that's how it's written: Insight “Faith” ¶3.
  final String title;

  /// What it says, where the file that refers to it brings that along.
  final String words;

  /// Where it stands in the text.
  final int start, end;

  /// [name], but one's own file by what it's called here. That's never kept in
  /// what is written: it doesn't leave this device.
  String get shown => isOwnPlace(publication) ? ownNames[publication] ?? name : name;

  PubCite named(String name) => PubCite(publication, name, document: document, first: first, last: last, page: page, pageTo: pageTo, part: part, from: from, to: to, title: title);
  Map<String, Object?> toJson() => {'pub': publication, 'name': name, 'doc': ?document, 'first': ?first, 'last': ?last, 'page': ?page, 'to page': ?pageTo, 'part': ?part, 'from': ?from, 'to': ?to, if (title.isNotEmpty) 'title': title};
  PubCite.fromJson(Map<String, Object?> j)
      : this(j['pub']! as String, j['name']! as String, document: j['doc'] as int?, first: j['first'] as int?, last: j['last'] as int?, page: j['page'] as int?, pageTo: j['to page'] as int?, part: j['part'] as int?, from: j['from'] as int?, to: j['to'] as int?, title: j['title'] as String? ?? '');

  @override
  bool operator ==(Object other) => other is PubCite && other.toJson().toString() == toJson().toString();
  @override
  int get hashCode => toJson().toString().hashCode;
}

/// What a reference turned out to be.
class Quote {
  const Quote(this.publication, this.title, this.document, this.article, this.blocks, {this.paragraph});

  /// From an issue that's only there as a PDF: its pages have no number of
  /// their own that a note could belong to.
  bool get loose => document == 0;

  /// The publication's name, and the article's.
  final String publication, title;
  final int document;
  final Article article;
  final List<Block> blocks;

  /// Where to go in it.
  final int? paragraph;
}

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
const _s = '[\\s\u200b]*', _gap = '[\\s\u200b]+', _pages = '(?:pp?\\.$_s)?(\\d{1,4})(?:$_s[-–,]$_s(\\d{1,4}))?', _pars = '(?:,?$_s(?:¶|pars?\\.)$_s(\\d{1,3})(?:$_s[-–,]$_s(\\d{1,3}))?)?';
final _magazine = RegExp('(?<![\\p{L}\\p{N}])(wp|ws|w|g)(\\d\\d)(?:\\.(\\d{1,2})|$_gap(\\d{1,2})/(\\d{1,2})|$_gap(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\\.?)$_gap$_pages$_pars(?!\\d|:)', unicode: true);
final _book = RegExp(
    '(?<![\\p{L}\\p{N}-])(lff|lfb|lmd|lvs|lv|th|bhs|bh|bt|jy|jr|cf|ia|cl|rr|wcg|kr|od|fg|it-[12]|ip-[12]|be|fy|jd|cj|re|dp|ypq|yp1|yp2|mrt|rs|si|jv|gt|kl|sjj)$_gap(?:(?:lessons?|study|studies|chapters?|chaps?\\.?|ch\\.|songs?)$_gap(\\d{1,3})(?:[-–]\\d{1,3})?|(pp?\\.$_s)?(\\d{1,4})(?:$_s[-–]$_s(\\d{1,4}))?)$_pars(?!\\d|:)',
    unicode: true);
/// Any other publication by its short name, if it's said that it's a page or a
/// chapter: "ct chap. 3", "yb79 p. 20", "CO-pgm25 p. 2".
final _other = RegExp('(?<![\\p{L}\\p{N}-])([A-Za-z][A-Za-z0-9-]{1,9})$_gap(?:(lessons?|study|chapters?|chaps?\\.?)$_gap(\\d{1,3})|(pp?\\.)$_s(\\d{1,4})(?:$_s[-–]$_s(\\d{1,4}))?)$_pars(?!\\d|:)', unicode: true);

/// Our Kingdom Ministry: "km 1/95 p. 3".
final _ministry = RegExp('(?<![\\p{L}\\p{N}-])km$_gap(\\d{1,2})/(\\d\\d)$_gap$_pages$_pars(?!\\d|:)', unicode: true);

/// A file of one's own, without its name: that never leaves the device.
final _mine = RegExp('(?<![\\p{L}\\p{N}-])My file ([A-Za-z0-9]{12}), part (\\d{1,5})(?: ¶(\\d{1,5})(?:-(\\d{1,5}))?)?(?!\\d)', unicode: true);
final _song = RegExp('(?<![\\p{L}\\p{N}])(?:Song|SONG)$_gap(\\d{1,3})(?!\\d|$_s:)', unicode: true);

final _named = RegExp('(?<![\\p{L}\\p{N}-])(?:(wp|ws|w|g)(\\d\\d)(?:\\.(\\d{1,2})|$_gap(\\d{1,2})/(\\d{1,2})|$_gap(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\\.?)|([a-z][a-z0-9-]{1,6})|(?:Insight|INSIGHT)(?: on the Scriptures)?),?$_gap[“"]([^“”"\\n]{2,100})[”"]$_pars', unicode: true);
/// Short names that are words, and never lead to a title: he is "it".
const _said = {'be', 're', 'th', 'od', 'it', 'is', 'my', 'we', 'am', 'us', 'go', 'at', 'in', 'on', 'to', 'of', 'or', 'as', 'by', 'so', 'if', 'do', 'he', 'me', 'no', 'up', 'an', 'word', 'song', 'say', 'said', 'the', 'and', 'for', 'was', 'are', 'but'};

/// These are words too: "it will be 3 days".
const _words = {'be', 're', 'th', 'od'};

/// "pp. 20, 21" is two pages; "pp. 20, 3" isn't a range.
int? _after(int? page, int? to) => page != null && to != null && to > page && to - page < 40 ? to : null;

/// Every publication a text refers to, in the short way the publications do.
List<PubCite> pubsIn(String text) {
  final out = <PubCite>[];
  int? n(String? s) => s == null ? null : int.parse(s);
  bool free(Match m) => out.every((o) => m.end <= o.start || m.start >= o.end);
  String said(Match m) => m[0]!.replaceAll(RegExp('[\\s\u200b]+'), ' ').trim();
  String? issue(Match m) {
    final yy = int.parse(m[2]!), year = yy < 50 ? 2000 + yy : 1900 + yy, printed = n(m[3]) ?? n(m[4]) ?? _months.indexOf(m[6]!.toLowerCase()) + 1, day = n(m[5]) ?? 0;
    // From 2016 on these two count their numbers, not the months.
    final month = m[3] == null || year < 2016 || m[1] == 'w' || m[1] == 'ws' ? printed : m[1] == 'wp' ? (year < 2018 ? printed * 2 - 1 : printed * 4 - 3) : year < 2018 ? printed * 2 : printed * 4 - 1;
    // The issues of the 1st were for the public.
    final symbol = m[1] == 'w' && day == 1 && year > 2007 && year < 2016 ? 'wp' : m[1];
    return month < 1 || month > 12 || day > 31 ? null : '$symbol|${year * 10000 + month * 100 + day}';
  }

  // Only a text with a quotation mark can have one.
  if (text.contains('“') || text.contains('"')) {
    for (final m in _named.allMatches(text)) {
      final to = m[1] != null ? issue(m) : m[7] == null ? 'it|0' : _said.contains(m[7]) || !publications.containsKey(m[7]) ? null : '${m[7]}|0';
      if (to != null) out.add(PubCite(to, said(m), title: m[8]!.trim(), from: n(m[9]), to: n(m[10]) ?? n(m[9]), start: m.start, end: m.end));
    }
  }
  for (final m in _magazine.allMatches(text)) {
    final to = free(m) ? issue(m) : null;
    if (to == null) continue;
    out.add(PubCite(to, said(m), page: n(m[7]), pageTo: _after(n(m[7]), n(m[8])), from: n(m[9]), to: n(m[10]) ?? n(m[9]), start: m.start, end: m.end));
  }
  for (final m in _book.allMatches(text)) {
    if (!free(m) || m[2] == null && m[3] == null && m[6] == null && _words.contains(m[1])) continue;
    final song = m[1] == 'sjj';
    out.add(PubCite('${m[1]}|0', said(m), part: n(m[2]) ?? (song ? n(m[4]) : null), page: song ? null : n(m[4]), pageTo: song ? null : _after(n(m[4]), n(m[5])), from: n(m[6]), to: n(m[7]) ?? n(m[6]), start: m.start, end: m.end));
  }
  for (final m in _ministry.allMatches(text)) {
    final month = int.parse(m[1]!), yy = int.parse(m[2]!);
    if (!free(m) || month < 1 || month > 12) continue;
    out.add(PubCite('km|${((yy < 50 ? 2000 : 1900) + yy) * 10000 + month * 100}', said(m), page: n(m[3]), pageTo: _after(n(m[3]), n(m[4])), from: n(m[5]), to: n(m[6]) ?? n(m[5]), start: m.start, end: m.end));
  }
  for (final m in _other.allMatches(text)) {
    if (!free(m) || !((publications[m[1]]?.year ?? 0) > 0) || _said.contains(m[1]) && m[4] == null && !m[2]!.endsWith('.')) continue;
    out.add(PubCite('${m[1]}|0', said(m), part: n(m[3]), page: n(m[5]), pageTo: _after(n(m[5]), n(m[6])), from: n(m[7]), to: n(m[8]) ?? n(m[7]), start: m.start, end: m.end));
  }
  if (text.contains('My file ')) {
    for (final m in _mine.allMatches(text)) {
      out.add(PubCite('own-${m[1]}|0', said(m), part: n(m[2]), first: n(m[3]), last: n(m[4]) ?? n(m[3]), start: m.start, end: m.end));
    }
  }
  for (final m in _song.allMatches(text)) {
    if (free(m) && int.parse(m[1]!) > 0) out.add(PubCite('sjj|0', 'Song ${m[1]}', part: n(m[1]), start: m.start, end: m.end));
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

/// [b] with links on [at], where it has none yet. Its words stay the same.
Block linked(Block b, List<({int start, int end, String link})> at) {
  if (at.isEmpty) return b;
  final out = <Run>[];
  var from = 0;
  final taken = <(int, int)>[];
  for (final r in b.runs) {
    if (r.link != null) taken.add((from, from + r.text.length));
    from += r.text.length;
  }
  final now = [for (final l in at) if (taken.every((t) => t.$2 <= l.start || t.$1 >= l.end)) l];
  if (now.isEmpty) return b;
  from = 0;
  for (final r in b.runs) {
    final end = from + r.text.length;
    for (var i = from; i < end;) {
      final l = now.where((l) => l.end > i && l.start < end).firstOrNull, to = l == null ? end : l.start > i ? l.start : l.end < end ? l.end : end;
      out.add(Run(r.text.substring(i - from, to - from), bold: r.bold, italic: r.italic, raised: r.raised, link: r.link ?? (l != null && l.start <= i ? l.link : null)));
      i = to;
    }
    if (r.text.isEmpty) out.add(r);
    from = end;
  }
  return Block(b.kind, pid: b.pid, runs: out, number: b.number, picture: b.picture, about: b.about, boxed: b.boxed, aside: b.aside);
}
