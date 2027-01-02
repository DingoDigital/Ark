import 'dart:math';

import '../jw/place.dart';
import 'article.dart';
import 'seek.dart' show Asked;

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

/// Until 1977 the Watchtower counted its pages on through the whole year: 32 to
/// an issue, and 16 until the 1st of August 1950. The page that the issue of
/// this day began with, or null where each begins with 1.
int? yearlyFrom(int year, int month, int day) {
  final i = (month - 1) * 2 + (day >= 15 ? 1 : 0);
  return year < 1950 || year > 1977 ? null : year > 1950 ? i * 32 + 1 : i < 15 ? i * 16 + 1 : 240 + (i - 15) * 32 + 1;
}

/// The issue of that year with [page] in it, where the year alone says which.
String? issueWith(int year, int page) {
  if (page < 1 || yearlyFrom(year, 1, 1) == null) return null;
  for (var m = 12; m > 0; m--) {
    for (final d in const [15, 1]) {
      final from = yearlyFrom(year, m, d)!;
      if (page >= from) return page > from + 31 ? null : 'w|${year * 10000 + m * 100 + d}';
    }
  }
  return null;
}

/// "w77 9/15 p. 7" counts within the issue, though what's printed there is 551.
PubCite asPrinted(PubCite c) {
  final [symbol, issue] = c.publication.split('|');
  final at = int.tryParse(issue) ?? 0, page = c.page;
  if (symbol != 'w' || page == null || c.document != null) return c;
  final from = yearlyFrom(at ~/ 10000, at ~/ 100 % 100, at % 100);
  if (from == null || from == 1 || page >= from || page > 32) return c;
  return PubCite(c.publication, c.name, page: page + from - 1, pageTo: c.pageTo == null ? null : c.pageTo! + from - 1, part: c.part, from: c.from, to: c.to, title: c.title, words: c.words, start: c.start, end: c.end);
}

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
// How people write the pieces of a reference. What could be an ordinary
// sentence only counts where it says that it's a page, a chapter and so on.
const _s = '[\\s\u200b]*', _gap = '[\\s\u200b]+';

/// Between two numbers: "3-5", "3, 4", "3 and 4".
const _join = '(?:$_s[-–—,&]$_s|$_gap(?:and|to|through)$_gap)';
const _page = '(?:[Pp]ages?|[Pp]gs?\\.?|[Pp][Pp]?\\.?)', _unit = '(?:[Ll]essons?|[Ll]es\\.|[Ss]tudy|[Ss]tudies|[Cc]hapters?|[Cc]haps?\\.?|[Cc]hs?\\.?|[Ss]ongs?)';
const _par = '(?:¶{1,2}|§{1,2}|[Pp]ar(?:agraph|a|r)?s?\\.?|[Pp]gr?ph?s?\\.?|[Pp]oints?|[Pp]ts?\\.?)';
const _pages = '(?:(?<said>$_page)$_s)?(?<page>\\d{1,4})(?:$_join(?<pageTo>\\d{1,4}))?';

/// The same where it has to say "page".
const _paged = '(?<said>$_page)$_s(?<page>\\d{1,4})(?:$_join(?<pageTo>\\d{1,4}))?';
const _pars = '(?:[,;:]?$_s$_par$_s(?<from>\\d{1,3})(?:$_join(?<to>\\d{1,3}))?)?(?!\\d|:)';
const _name = '(?<month>Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec|JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[A-Za-z]{0,6}\\.?';
const _year = "['’]?(?:(?:19|20)(?=\\d\\d(?!\\d)))?(?<yy>\\d\\d)", _full = '(?<yyyy>(?:19|20)\\d\\d)';

/// "w17.02 p. 14 ¶2", "w91 12/15 8", "W26 12/1 page 3", "g95 Apr. 8, p. 3",
/// "w2017 no. 2 pg 5", "w26-12 p. 3".
final _magazine = RegExp('(?<![\\p{L}\\p{N}])(?<sign>wp|ws|w|g|mwb|W[Pp]|W[Ss]|W|G|MWB)(?<apart>$_s)$_year'
    '(?:\\.(?<no>\\d{1,2})(?!\\d)|(?:$_gap|[./-])(?<m>\\d{1,2})/(?<d>\\d{1,2})(?!\\d)|,?$_gap(?:[Nn]o\\.?|[Nn]umber|#)$_s(?<count>\\d{1,2})|(?:,?$_gap|[/-])(?<loose>\\d{1,2})(?=,?$_s$_page$_s\\d)'
    '|[,.]?$_s$_name(?:$_gap(?<md>\\d{1,2})(?:st|nd|rd|th)?(?=,?$_gap$_page$_s\\d))?)[,:]?$_gap$_pages$_pars', unicode: true);

/// Only the year and the page, as in the Index: "w55 174", "w77 p. 550", "The
/// Watchtower, 1955, page 174". That's enough as long as they were counted on.
final _yearly = RegExp('(?<![\\p{L}\\p{N}])(?:(?<sign>w)$_year,?$_gap(?=$_page|\\d\\d)$_pages|(?:Watch$_s[Tt]ower|WATCHTOWER)[!”"’]*$_s(?:,$_s|of$_gap|for$_gap)?[(]?$_full[)]?,?$_gap$_paged|$_full$_gap(?:Watch$_s[Tt]ower|WATCHTOWER),?$_gap$_paged)(?![./]\\d)$_pars', unicode: true);

/// "km 1/95 p. 3", and the magazines in that way: "w 12/15/91 p. 8", "g 7/07 pp. 3-5".
final _ministry = RegExp('(?<![\\p{L}\\p{N}-])(?<sign>km|KM|wp|ws|w|g|W|G)$_gap(?<m>\\d{1,2})/(?:(?<d>\\d{1,2})/)?$_year,?$_gap$_pages$_pars', unicode: true);

/// "The Watchtower, December 15, 1991, page 8", "Awake! 7/07 p. 3",
/// "Watchtower (Study) Feb 2017 pg 14 par 2".
final _written = RegExp('(?<![\\p{L}\\p{N}])(?<long>Watch$_s[Tt]ower|WATCHTOWER|Awake|AWAKE|(?:Our )?Kingdom Ministry)[!”"’]*$_s(?:[(]?(?<kind>[Ss]tudy|[Pp]ublic|[Ss]implified)(?:$_gap[Ee]dition)?[)]?)?[,:;]?$_s(?:of$_gap|from$_gap|for$_gap|dated$_gap)?[(]?'
    '(?:$_name$_s(?:(?<md>\\d{1,2})(?:st|nd|rd|th)?,?$_gap)?,?$_s$_full|$_full,?$_gap$_name(?:$_gap(?<md2>\\d{1,2})(?!\\d))?|(?<m>\\d{1,2})/(?:(?<d>\\d{1,2})[/,]?$_s)?(?:19|20)?(?<yy>\\d\\d)(?!\\d)|(?:[Nn]o\\.?|[Nn]umber|#)$_s(?<count>\\d{1,2}),?$_gap(?:of$_gap)?$_full|$_full,?$_gap(?:[Nn]o\\.?|[Nn]umber|#)$_s(?<count2>\\d{1,2}))'
    '[)]?[,:;]?$_gap$_paged$_pars', unicode: true);
final _book = RegExp(
    '(?<![\\p{L}\\p{N}-])(?<sign>lff|lfb|lmd|lvs|lv|th|bhs|bh|bt|jy|jr|cf|ia|cl|rr|wcg|kr|od|fg|it-[12]|ip-[12]|be|fy|jd|cj|re|dp|ypq|yp1|yp2|mrt|rs|si|jv|gt|kl|sjj),?$_gap(?:(?<unit>$_unit)$_s(?<part>\\d{1,3})(?:$_join\\d{1,3}(?!\\d))?|$_pages)$_pars',
    unicode: true);

/// Insight by its volume: "it-1 p. 5" in other words.
final _insight = RegExp('(?<![\\p{L}\\p{N}-])(?:it|[Ii]nsight(?: on the Scriptures)?|INSIGHT)[”"]?,?(?:$_gap|-)(?:[Vv]ol(?:ume)?s?\\.?$_s)?(?<volume>[12]),?$_gap$_paged$_pars', unicode: true);

/// Any other publication by its short name, if it's said that it's a page or a
/// chapter: "ct chap. 3", "yb79 p. 20", "CO-pgm25 p. 2".
final _other = RegExp('(?<![\\p{L}\\p{N}-])(?<sign>[A-Za-z][A-Za-z0-9-]{1,9}),?$_gap(?:(?<unit>$_unit)$_s(?<part>\\d{1,3})|$_paged)$_pars', unicode: true);

/// Behind the full name of one: "Enjoy Life Forever! lesson 12 point 3".
final _behind = RegExp('(?<![\\p{L}\\p{N}])(?:(?<unit>$_unit)$_s(?<part>\\d{1,3})|$_paged)$_pars', unicode: true);

String _plainly(String s) => s.toLowerCase().replaceAll(RegExp('[’\'‘]'), '').replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// The publications by their full names, and by what people say of a long one.
/// A name that several have isn't anybody's.
final Map<String, String> _names = () {
  final out = <String, String?>{};
  // Of a book and a brochure it's the book.
  for (final p in [...publications.values.where((p) => p.sort == Sort.book), ...publications.values.where((p) => p.sort != Sort.book)]) {
    if (Asked.inIssues(p.symbol) || p.sort == Sort.bible) continue;
    final quoted = RegExp('“([^”]+)”').firstMatch(p.name)?[1];
    for (final n in {p.name, p.name.split(RegExp('[—:!?]')).first, ?quoted}) {
      final k = _plainly(n);
      // One or two short words could be anything.
      if (k.length < 12 || !k.contains(' ')) continue;
      if (p.sort != Sort.book && publications[out[k]]?.sort == Sort.book) continue;
      out[k] = !out.containsKey(k) || out[k] == p.symbol ? p.symbol : null;
    }
  }
  return {for (final MapEntry(:key, :value) in out.entries) key: ?value};
}();

/// A file of one's own, without its name: that never leaves the device.
final _mine = RegExp('(?<![\\p{L}\\p{N}-])My file ([A-Za-z0-9]{12}), part (\\d{1,5})(?: ¶(\\d{1,5})(?:-(\\d{1,5}))?)?(?!\\d)', unicode: true);
final _song = RegExp('(?<![\\p{L}\\p{N}])(?:Song|SONG)$_gap(\\d{1,3})(?!\\d|$_s:)', unicode: true);

final _named = RegExp('(?<![\\p{L}\\p{N}-])(?:(?<sign>wp|ws|w|g)$_year(?:\\.(?<no>\\d{1,2})|$_gap(?<m>\\d{1,2})/(?<d>\\d{1,2})|$_gap$_name)|(?<book>[a-z][a-z0-9-]{1,6})|(?:Insight|INSIGHT)(?: on the Scriptures)?),?$_gap[“"](?<title>[^“”"\\n]{2,100})[”"]$_pars', unicode: true);
/// Short names that are words, and never lead to a title: he is "it".
const _said = {'be', 're', 'th', 'od', 'it', 'is', 'my', 'we', 'am', 'us', 'go', 'at', 'in', 'on', 'to', 'of', 'or', 'as', 'by', 'so', 'if', 'do', 'he', 'me', 'no', 'up', 'an', 'word', 'song', 'say', 'said', 'the', 'and', 'for', 'was', 'are', 'but'};

/// These are words too: "it will be 3 days".
const _words = {'be', 're', 'th', 'od'};

/// "pp. 20, 21" is two pages; "pp. 20, 3" isn't a range.
int? _after(int? page, int? to) => page != null && to != null && to > page && to - page < 40 ? to : null;

/// Every publication a text refers to, in the short way the publications do and
/// in the other ways people write it.
List<PubCite> pubsIn(String text) {
  final out = <PubCite>[];
  // A group that's in some of the patterns only.
  String? g(RegExpMatch m, String name) => m.groupNames.contains(name) ? m.namedGroup(name) : null;
  int? n(RegExpMatch m, String name) => switch (g(m, name)) { final s? => int.parse(s), _ => null };
  String? issue(RegExpMatch m, String symbol) {
    final yy = n(m, 'yy'), year = n(m, 'yyyy') ?? (yy! < 50 ? 2000 + yy : 1900 + yy);
    final named = switch (g(m, 'month')) { final s? => _months.indexOf(s.toLowerCase()) + 1, _ => null };
    var month = named ?? n(m, 'm') ?? 0, day = n(m, 'md') ?? n(m, 'md2') ?? n(m, 'd') ?? 0;
    if (month == 0) {
      // From 2016 on these two count their numbers, not the months.
      final count = n(m, 'count') ?? n(m, 'count2'), at = count ?? n(m, 'no') ?? n(m, 'loose')!, few = symbol == 'wp' || symbol == 'g';
      if (year >= 2016 && few) {
        month = symbol == 'wp' ? (year < 2018 ? at * 2 - 1 : at * 4 - 3) : year < 2018 ? at * 2 : at * 4 - 1;
      } else if (count != null && symbol != 'km' && year < (symbol == 'g' ? 2006 : 2016)) {
        // Two a month then.
        month = (at + 1) ~/ 2;
        day = symbol == 'g' ? (at.isOdd ? 8 : 22) : at.isOdd ? 1 : 15;
      } else {
        month = at;
      }
    }
    // jw.org has none from before these.
    if (month < 1 || month > 12 || day > 31 || year < (symbol == 'g' ? 1970 : 1950)) return null;
    // "w26 12/1": since they come once a month they have no day.
    if (year >= 2016 || symbol == 'g' && year >= 2006 || symbol == 'km' || symbol == 'mwb') day = 0;
    if (symbol == 'mwb' && year >= 2021 && month.isEven) month--;
    // "w55.03 p. 174": the page knows which of the two it is.
    if (day == 0 && symbol == 'w' && n(m, 'page') != null) {
      if (issueWith(year, n(m, 'page')!) case final to? when int.parse(to.substring(2)) ~/ 100 == year * 100 + month) return to;
    }
    // The issues of the 1st were for the public.
    final s = symbol == 'w' && day == 1 && year > 2007 ? 'wp' : symbol;
    return '$s|${year * 10000 + month * 100 + day}';
  }

  void add(RegExpMatch m, String publication, {String title = '', int? part, int? page, int from = -1}) {
    // "251-4" goes on to 254.
    int? far(int? a, String? b) => a == null || b == null ? null : int.parse('$a'.length > b.length && !m[0]!.contains(RegExp('[,&]$_s$b')) && !m[0]!.contains(RegExp('and$_gap$b')) ? '$a'.substring(0, '$a'.length - b.length) + b : b);
    // "pp. 141, 155" are two pages, and nothing of what's between them.
    final until = far(page, g(m, 'pageTo')), apart = until != null && until > page! + 1 && m[0]!.contains(RegExp('\\d(?:$_s[,&]$_s|$_gap(?:and)$_gap)${g(m, 'pageTo')}'));
    final to = apart ? null : _after(page, until), first = n(m, 'from'), last = n(m, 'to');
    var start = from < 0 ? m.start : from, end = m.end;
    // "p. 14 and 3 others" is one page, and "par. 2, 1" one paragraph.
    String? extra;
    if (first != null && last != null && last <= first) {
      extra = g(m, 'to');
    } else if (first == null && page != null && to == null && !(apart && until - page < 40) && g(m, 'pageTo') != null) {
      extra = g(m, 'pageTo');
    }
    if (extra != null) end = start + text.substring(start, end - extra.length).replaceFirst(RegExp('(?:$_s[-–—,&]$_s|$_gap(?:and|to|through)$_gap)\$'), '').length;
    // A name in quotation marks takes both along, and brackets too.
    final now = text.substring(start, end);
    if (start > 0 && text[start - 1] == '“' && now.contains('”') && !now.contains('“')) start--;
    if (end < text.length && text[end] == ')' && now.contains('(') && !now.contains(')')) end++;
    if (out.any((o) => end > o.start && start < o.end)) return;
    final said = text.substring(start, end).replaceAll(RegExp('[\\s\u200b]+'), ' ').trim();
    out.add(PubCite(publication, said, title: title, part: part, page: page, pageTo: to, from: first, to: first == null ? null : last != null && last > first ? last : first, start: start, end: end));
  }

  // Only a text with a quotation mark can have one.
  if (text.contains('“') || text.contains('"')) {
    for (final m in _named.allMatches(text)) {
      final book = g(m, 'book'), to = g(m, 'sign') != null ? issue(m, g(m, 'sign')!) : book == null ? 'it|0' : _said.contains(book) || !publications.containsKey(book) ? null : '$book|0';
      if (to != null) add(m, to, title: g(m, 'title')!.trim());
    }
  }
  // First: the "10/07" of "g 10/07 p. 3" is October, not 2010.
  for (final m in _ministry.allMatches(text)) {
    final sign = g(m, 'sign')!.toLowerCase();
    if (sign != 'km' && g(m, 'said') == null) continue;
    if (issue(m, sign) case final to?) add(m, to, page: n(m, 'page'));
  }
  for (final m in _magazine.allMatches(text)) {
    final sign = g(m, 'sign')!, paged = g(m, 'said') != null;
    // "W26" is also a road, and "w 26" nothing much: then it has to say "page".
    if (!paged && (sign != sign.toLowerCase() || g(m, 'apart')!.isNotEmpty || g(m, 'count') != null)) continue;
    if (issue(m, sign.toLowerCase()) case final to?) add(m, to, page: n(m, 'page'));
  }
  for (final m in _yearly.allMatches(text)) {
    final page = n(m, 'page')!, year = n(m, 'yyyy') ?? 1900 + n(m, 'yy')!;
    if (issueWith(year, page) case final to?) add(m, to, page: page);
  }
  // What follows has no short name to look for: a digit alone would do.
  if (_says.hasMatch(text)) {
    for (final m in _written.allMatches(text)) {
      final long = g(m, 'long')!.toLowerCase(), kind = g(m, 'kind')?.toLowerCase();
      if (issue(m, long.startsWith('a') ? 'g' : !long.startsWith('w') ? 'km' : kind == 'public' ? 'wp' : kind == 'simplified' ? 'ws' : 'w') case final to?) add(m, to, page: n(m, 'page'));
    }
    for (final m in _insight.allMatches(text)) {
      add(m, 'it-${m.namedGroup('volume')}|0', page: n(m, 'page'));
    }
  }
  for (final m in _book.allMatches(text)) {
    final sign = g(m, 'sign')!, unit = g(m, 'unit');
    if (unit == null && g(m, 'said') == null && g(m, 'from') == null && _words.contains(sign)) continue;
    final song = sign == 'sjj';
    add(m, '$sign|0', part: n(m, 'part') ?? (song ? n(m, 'page') : null), page: song ? null : n(m, 'page'));
  }
  for (final m in _other.allMatches(text)) {
    // "LV chap. 3"; but "Re chap. 18" is Revelation.
    final sign = g(m, 'sign')!, unit = g(m, 'unit'), said = g(m, 'said'), symbol = publications.containsKey(sign) || sign != sign.toUpperCase() ? sign : sign.toLowerCase();
    if (!((publications[symbol]?.year ?? 0) > 0)) continue;
    if (_said.contains(sign.toLowerCase()) && !RegExp(r'^pp?\.$|^ch.*\.$').hasMatch(said ?? unit!)) continue;
    add(m, '$symbol|0', part: n(m, 'part'), page: n(m, 'page'));
  }
  if (_says.hasMatch(text)) {
    for (final m in _behind.allMatches(text)) {
      if (m.start < 10) continue;
      final before = text.substring(max(0, m.start - 110), m.start), line = before.substring(before.lastIndexOf('\n') + 1), words = _plainly(line).split(' ');
      for (var i = max(0, words.length - 16); i < words.length - 1; i++) {
        final symbol = _names[words.skip(i).join(' ')];
        if (symbol == null) continue;
        // The link begins where the name does.
        var at = line.length;
        while (at > 0 && !_plainly(line.substring(at)).startsWith(words.skip(i).join(' '))) {
          at--;
        }
        add(m, '$symbol|0', part: n(m, 'part'), page: n(m, 'page'), from: m.start - line.length + at);
        break;
      }
    }
  }
  if (text.contains('My file ')) {
    for (final m in _mine.allMatches(text)) {
      int? n(String? s) => s == null ? null : int.parse(s);
      out.add(PubCite('own-${m[1]}|0', m[0]!, part: n(m[2]), first: n(m[3]), last: n(m[4]) ?? n(m[3]), start: m.start, end: m.end));
    }
  }
  for (final m in _song.allMatches(text)) {
    final no = int.parse(m[1]!);
    if (no > 0 && out.every((o) => m.end <= o.start || m.start >= o.end)) out.add(PubCite('sjj|0', 'Song $no', part: no, start: m.start, end: m.end));
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

/// Whether anything says "page", "chapter" and so on: most lines don't.
final _says = RegExp('(?<![\\p{L}\\p{N}])(?:$_page|$_unit)$_s\\d', unicode: true);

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
  return Block(b.kind, pid: b.pid, runs: out, number: b.number, picture: b.picture, about: b.about, boxed: b.boxed, aside: b.aside, count: b.count, step: b.step);
}
