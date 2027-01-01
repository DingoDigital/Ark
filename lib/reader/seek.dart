import 'dart:math';

import '../jw/place.dart';
import '../search.dart' show Hit, Index, realWord, slips;
import 'article.dart';
import 'quote.dart';
import 'shelf.dart';

/// Letters and digits only, in lower case: how names are compared.
String bare(String s) => s.toLowerCase().replaceAll(RegExp('[\'’‘]'), '').replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// What somebody typed to find a place in a publication, however they put it:
/// "watchtower 2017 page 14 paragraph 2", "w91 12/15 p. 8", "insight faith".
class Asked {
  Asked._(this.loose, this.symbols, this.year, this.month, this.day, this.no, this.page, this.pageTo, this.part, this.from, this.to, this.words);

  /// Whether the number was only a number: "lff 5" can be a page or a lesson.
  final bool loose;

  /// The magazines or books it names, by their symbol. Empty if none.
  final Set<String> symbols;
  final int? year, month, day, no, page, pageTo, part, from, to;

  /// Everything else: words of a title.
  final String words;

  /// Whether [t] is in what's asked about: that magazine, that year.
  bool fits(Titled t) {
    final [s, i] = t.publication.split('|');
    final issue = int.parse(i);
    if (symbols.isNotEmpty && !symbols.contains(s) && !(s == 'wp' && symbols.contains('w')) && !(s == 'it' && symbols.any((x) => x.startsWith('it')))) return false;
    return (year == null || issue ~/ 10000 == year) && (month == null || issue ~/ 100 % 100 == month);
  }

  bool get dated => year != null || month != null || no != null;
  bool get magazine => symbols.any(_magazines.contains) || symbols.isEmpty && dated;
  static const _magazines = {'w', 'wp', 'ws', 'g', 'mwb', 'km'};

  /// Whether it comes out in issues, so that it says nothing without one.
  static bool inIssues(String symbol) => _magazines.contains(symbol);

  static final _symbols = {for (final k in publications.keys) k.toLowerCase(): k};
  static const _short = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

  /// What people call them, besides their full names.
  static const _called = {
    'watchtowers': 'w', 'watchtower': 'w', 'watch tower': 'w', 'wt': 'w', 'w': 'w', 'wp': 'wp', 'public watchtower': 'wp', 'awake': 'g', 'g': 'g', 'workbook': 'mwb', 'meeting workbook': 'mwb', 'mwb': 'mwb', 'kingdom ministry': 'km', 'our kingdom ministry': 'km', 'km': 'km', 'simplified watchtower': 'ws', 'ws': 'ws', //
    'insight on the scriptures': 'it', 'insight book': 'it', 'insight': 'it', 'it-1': 'it-1', 'it-2': 'it-2', 'it': 'it', 'reasoning book': 'rs', 'reasoning': 'rs', 'draw close': 'cl', 'enjoy life': 'lff', 'greatest man': 'gt', //
    'bible teach': 'bh', 'jesus the way': 'jy', 'the way book': 'jy', 'all scripture': 'si', 'proclaimers': 'jv', 'bearing witness': 'bt', 'imitate': 'ia', 'follower': 'cf', 'gods love': 'lvs', 'organized': 'od', 'song': 'sjj', 'songs': 'sjj', //
    'ministry school book': 'be', 'ministry school': 'be', 'teaching brochure': 'th', 'teacher book': 'lr', 'bible stories': 'my', 'live forever book': 'pe', 'knowledge book': 'kl', 'revelation book': 're', 'daniel book': 'dp', 'isaiah book': 'ip-1', //
  };

  static final _said = {for (final k in _called.keys) ...k.split(' '), 'january', 'february', 'march', 'april', 'august', 'september', 'october', 'november', 'december', 'page', 'pages', 'paragraph', 'paragraphs', 'chapter', 'lesson', 'number', 'issue', 'magazine', 'brochure'}.where((w) => w.length > 4).toList();

  /// "Watchtwoer", "feburary", "paragragh": with the slip put right.
  static String _right(String w) {
    if (w.length < 5 || _said.contains(w) || realWord(w)) return w;
    for (var most = 1; most <= (w.length < 7 ? 1 : 2); most++) {
      for (final s in _said) {
        if (s[0] == w[0] && slips(w, s, most) <= most) return s;
      }
    }
    return w;
  }

  static Asked read(String typed) {
    var s = ' ${typed.toLowerCase().replaceAllMapped(RegExp('[a-z]{5,}'), (m) => _right(m[0]!)).replaceAll(RegExp('[’‘]'), "'").replaceAll(RegExp(r'\s+'), ' ')} ';
    Match? take(String what) {
      final m = RegExp(what).firstMatch(s);
      if (m != null) s = '${s.substring(0, m.start)} ${s.substring(m.end)}';
      return m;
    }

    int? n(Match? m, int i) => m?[i] == null ? null : int.parse(m![i]!);
    final symbols = <String>{};
    int? year, month, day, no, part;

    final par = take(r'(?:¶+|§|\bpar(?:agraph|a)?s?\b\.?) ?(\d{1,3})(?: ?[-–,] ?(\d{1,3}))?(?!\d)');
    final page = take(r'\b(?:pages?|pgs?|pp?)\b\.? ?(\d{1,4})(?: ?[-–,] ?(\d{1,4}))?(?!\d)');
    if (take(r"\bsongs? (?:no\.? ?)?(\d{1,3})\b") case final m?) {
      symbols.add('sjj');
      part = n(m, 1);
    }
    part ??= n(take(r'\b(?:lessons?|chapters?|chaps?|ch|study)\b\.? ?(\d{1,3})\b'), 1);
    int whole(int yy) => yy > 99 ? yy : yy < 50 ? 2000 + yy : 1900 + yy;
    // The short way: w17.02, w91, g95 4/8, and the number after it is a page.
    int? next;
    if (take(r'\b(wp|w|g|mwb) ?(\d\d)(?:[. ](\d{1,2})(?= |$)(?!/))?(?= |\.|$)(?: (\d{1,2})/(\d{1,2}))?(?: (\d{1,3})(?:-\d+)? )?') case final m?) {
      symbols.add(m[1]!);
      year = whole(n(m, 2)!);
      month = n(m, 3) ?? n(m, 4);
      day = n(m, 5);
      next = n(m, 6);
    }
    // 3/15 with or without its year; 3/2017; 2017-03.
    if (year == null || month == null) {
      if (take(r'\b(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d\d))?\b') case final m?) {
        month = n(m, 1);
        day = n(m, 2);
        if (m[3] != null) year = whole(n(m, 3)!);
      } else if (take(r'\b(\d{1,2})/((?:19|20)\d\d)\b') case final m?) {
        month = n(m, 1);
        year = n(m, 2);
      } else if (take(r'\b((?:19|20)\d\d)[-./](\d{1,2})(?:[-./](\d{1,2}))?\b') case final m?) {
        year = n(m, 1);
        month = n(m, 2);
        day = n(m, 3);
      }
    }
    no = n(take(r'(?:\b(?:no|nr|number|issue)\b\.?|#) ?(\d{1,2})\b'), 1);
    if (take(r'\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)(?:uary|ruary|ch|il|e|y|ust|t|tember|ober|ember)?\b\.?(?: (\d{1,2})(?:st|nd|rd|th)?\b(?! ?:))?') case final m?) {
      month ??= _short.indexOf(m[1]!) + 1;
      day ??= n(m, 2);
    }
    year ??= n(take(r'\b(19[0-9]\d|20[0-4]\d)\b'), 1);
    if (year == null) {
      if (take(r"'(\d\d)\b") case final m?) year = whole(n(m, 1)!);
    }

    // One for each year: that's what the year says then.
    var yearly = false;
    if (year != null) {
      final yy = '${year % 100}'.padLeft(2, '0');
      for (final (what, symbol) in const [(r'\byear ?books?\b', 'yb'), (r'\b(?:daily text|examining the scriptures|examining)\b', 'es')]) {
        if (publications.containsKey('$symbol$yy') && take(what) != null) {
          symbols.add('$symbol$yy');
          year = null;
          yearly = true;
          break;
        }
      }
    }

    // A name, the longest first, as whole words.
    for (final e in yearly ? <MapEntry<String, String>>[] : _called.entries.toList()..sort((a, b) => b.key.length.compareTo(a.key.length))) {
      // One or two letters are only a name where they come first.
      if (e.key.length < 3 ? !s.trimLeft().startsWith('${e.key} ') : !s.contains(RegExp('(?<![\\p{L}\\p{N}])${RegExp.escape(e.key)}(?![\\p{L}\\p{N}])', unicode: true))) continue;
      s = s.replaceFirst(e.key, ' ');
      symbols.add(e.value);
      break;
    }
    // A book's own symbol, as the first thing: "rs 100", "lff 5".
    if (symbols.isEmpty) {
      final m = RegExp(r'^ *([a-z][a-z0-9-]{1,9}) ').firstMatch(s);
      final symbol = _symbols[m?[1]];
      if (m != null && symbol != null && (page != null || part != null || RegExp(r'\d').hasMatch(s.substring(m.end)) || s.substring(m.end).trim().isEmpty)) {
        symbols.add(symbol);
        s = s.substring(m.end - 1);
      }
    }
    // A number that's left is a page, if there's something it can be in.
    int? loose;
    if (page == null && next == null && symbols.isNotEmpty) loose = n(take(r'(?<= )(\d{1,4})(?= )'), 1);
    s = s.replaceAll(RegExp(r'\b(?:edition|magazine|book|vol(?:ume)?|from|of|in|the|on|and|a)\b(?= )'), ' ');
    final song = symbols.contains('sjj');
    if (month != null && (month < 1 || month > 12)) month = null;
    // Where the pages were counted on through the year, the page says the issue.
    final on = n(page, 1) ?? next ?? loose;
    if (symbols.contains('w') && year != null && month == null && no == null && on != null) {
      if (issueWith(year, on) case final to?) {
        final i = int.parse(to.substring(2));
        month = i ~/ 100 % 100;
        day = i % 100;
      }
    }
    return Asked._(loose != null, symbols, year, month, day, no, song ? null : n(page, 1) ?? next ?? loose, n(page, 2), song ? part ?? loose : part, n(par, 1), n(par, 2) ?? n(par, 1), bare(s));
  }

  /// The issues it can be, newest first. Without a year or a month there are
  /// too many to say.
  List<String> issues(DateTime now) {
    if (!magazine || year == null && month == null) return const [];
    final out = <String>[], top = now.year + 1;
    for (final s in symbols.isEmpty ? const ['w', 'wp', 'g'] : symbols) {
      if (!_magazines.contains(s)) continue;
      for (final y in year != null ? [year!] : [for (var y = top; y > top - 12; y--) y]) {
        for (final i in _of(s, y)) {
          final m = i ~/ 100 % 100, d = i % 100;
          if (month != null && m != month && !(m + 1 == month && d == 0 && s != 'w' && y > 2015)) continue;
          if (day != null && d != 0 && d != day) continue;
          if (i ~/ 100 > now.year * 100 + now.month + 3) continue;
          out.add('$s|$i');
        }
      }
    }
    final counted = no == null || no! < 1 ? out : [for (final s in {for (final k in out) k.split('|').first}) ...[...out.where((k) => k.startsWith('$s|'))].reversed.skip(no! - 1).take(1)];
    return counted.toSet().toList()..sort((a, b) => int.parse(b.split('|')[1]).compareTo(int.parse(a.split('|')[1])));
  }

  /// Every issue of a year, as it came out then.
  static List<int> _of(String symbol, int y) {
    int at(int m, [int d = 0]) => (y * 100 + m) * 100 + d;
    if (symbol == 'km') return y < 1970 || y > 2015 ? const [] : [for (var m = 1; m < 13; m++) at(m)];
    if (symbol == 'ws') return y < 2011 || y > 2018 ? const [] : [for (var m = y == 2011 ? 7 : 1; m < 13; m++) at(m, y < 2016 ? 15 : 0)];
    if (symbol == 'w') return y < 1950 ? const [] : y < 2008 ? [for (var m = 1; m < 13; m++) ...[at(m, 1), at(m, 15)]] : [for (var m = 1; m < 13; m++) at(m, y < 2016 ? 15 : 0)];
    if (symbol == 'g' && y < 2006) return y < 1970 ? const [] : [for (var m = 1; m < 13; m++) ...[at(m, 8), at(m, 22)]];
    if (symbol == 'g' && y < 2016) return [for (var m = 1; m < 13; m++) at(m)];
    if (symbol == 'wp' && y < 2016) return y < 2008 ? const [] : [for (var m = 1; m < 13; m++) at(m, 1)];
    return [for (final k in issuesOf(symbol, DateTime(y + 1))) if (k.contains('|$y')) int.parse(k.split('|')[1])].reversed.toList();
  }
}

/// The years a magazine came out in, the newest first, and its issues in one.
List<int> yearsOf(String symbol, DateTime now) => [for (var y = now.year + 1; y > 1949; y--) if (issuesIn(symbol, y, now).isNotEmpty) y];
List<String> issuesIn(String symbol, int year, DateTime now) => [for (final i in Asked._of(symbol, year).reversed) if (i ~/ 100 <= now.year * 100 + now.month + 3) '$symbol|$i'];

/// A title somewhere: in a publication that's here, or in the list each
/// magazine printed at the end of its year.
class Titled {
  Titled(this.publication, this.title, this.document);
  final String publication, title;

  /// Null where only the issue is known.
  final int? document;
  late final String _bare = bare(title);
}

/// Titles ready to be searched.
Index<Titled> titleIndex(List<Titled> all) => Index(all, _titleSays);
Future<Index<Titled>> titleIndexSoon(List<Titled> all) => Index.made(all, _titleSays);
List<(String, double)> _titleSays(Titled t) => [(t.title, 1)];

/// The best titles for [words], one line for each. Of two as good, the newer.
List<Hit<Titled>> bestIn(Index<Titled> all, String words, {int most = 30, bool Function(Titled)? where}) {
  final seen = <String>{}, now = DateTime.now().year, want = bare(words);
  double worth(Hit<Titled> h) {
    final y = int.parse(h.item.publication.split('|').last) ~/ 10000;
    return h.score * (h.item._bare == want ? 1.5 : 1) * (y == 0 ? 1 : 1 - (now - y).clamp(0, 80) / 1000);
  }

  final got = [for (final h in all.find(words, most: 400, where: where)) if (h.all || h.words.length > 1) (worth(h), h)]..sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final (_, h) in got) if (seen.add('${h.item.publication} ${h.item._bare}')) h].take(most).toList();
}

List<Titled> best(Iterable<Titled> all, String words, {int most = 30}) => [for (final h in bestIn(titleIndex(all.toList()), words, most: most)) h.item];

/// Books and brochures by their names, and by what people call them.
final Index<String> _pubNames = Index([for (final p in publications.keys) if (!Asked._magazines.contains(p) && p != 'ws') p],
    (s) => [(publications[s]!.name, 1), ('$s ${[for (final e in Asked._called.entries) if (e.value == s) e.key].join(' ')}', .8)]);
List<String> pubsNamed(String words, {int most = 4}) => [for (final h in _pubNames.find(words, most: most)) if (h.all || h.words.length > 1) h.item];

/// The titles in the list a magazine prints at the end of its year: "Aquaculture,
/// 5/22", "Benefits of Giving, No. 2", "Do You Remember? Feb., June".
List<Titled> yearList(String symbol, int year, Iterable<String> lines) {
  // Whole: "San Marino" and "to Be Deceived" are no months.
  const months = 'Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|June?|July?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?';
  final line = RegExp('^(.*?)[,:]? ((?:(?:\\d{1,2}/\\d{1,2}|No\\. ?\\d{1,2}|(?:$months)\\.?)(?:, ?| and |\$))+)\$'), one = RegExp('(\\d{1,2})/(\\d{1,2})|No\\. ?(\\d{1,2})|($months)'), out = <Titled>[];
  List<int> numbered(String s) => Asked._of(s, year);
  // From 2018 on one list has them all, each under its own heading.
  var other = symbol == 'w' ? 'wp' : 'g';
  for (final l in lines) {
    final m = line.firstMatch(l.trim());
    if (m == null && l == l.toUpperCase()) other = l.contains('AWAKE') ? 'g' : l.contains('WATCHTOWER') ? 'wp' : other;
    if (m == null || m[1]!.trim().length < 3) continue;
    for (final r in one.allMatches(m[2]!)) {
      final String key;
      if (r[1] != null) {
        final d = int.parse(r[2]!);
        key = '${symbol == 'w' && d == 1 && year > 2007 ? 'wp' : symbol}|${(year * 100 + int.parse(r[1]!)) * 100 + (symbol == 'g' && year > 2005 ? 0 : d)}';
      } else if (r[3] != null) {
        final at = int.parse(r[3]!) - 1, all = numbered(other);
        if (at < 0 || at >= all.length) continue;
        key = '$other|${all[at]}';
      } else {
        key = '$symbol|${(year * 100 + Asked._short.indexOf(r[4]!.toLowerCase().substring(0, 3)) + 1) * 100}';
      }
      // An issue there never was would only be found, and never open.
      if (!Asked._of(key.split('|').first, year).contains(int.parse(key.split('|').last))) continue;
      out.add(Titled(key, m[1]!.trim().replaceFirst(RegExp(r',$'), ''), null));
    }
  }
  return out;
}

/// How a place is written so that Ark, and anybody else, finds it again.
abstract final class Written {
  /// "w17.02", "w91 12/15", "g95 4/8", "cl": what stands before the page.
  static String head(String publication) {
    final [symbol, issue] = publication.split('|');
    final i = int.parse(issue);
    if (i == 0) return symbol;
    final y = '${i ~/ 10000 % 100}'.padLeft(2, '0'), m = i ~/ 100 % 100, d = i % 100;
    if (symbol == 'km') return 'km $m/$y';
    if (d > 0) return '${symbol == 'wp' ? 'w' : symbol}$y $m/$d';
    if (i > 20160000 && (symbol == 'wp' || symbol == 'g')) {
      final n = Asked._of(symbol, i ~/ 10000).indexOf(i) + 1;
      if (n > 0) return '$symbol$y.$n';
    }
    return i > 20160000 ? '$symbol$y.${'$m'.padLeft(2, '0')}' : '$symbol$y ${const ['Jan.', 'Feb.', 'Mar.', 'Apr.', 'May', 'June', 'July', 'Aug.', 'Sept.', 'Oct.', 'Nov.', 'Dec.'][m - 1]}';
  }

  static String _pars(Iterable<int> n) => n.isEmpty ? '' : n.first == n.last ? ' ¶${n.first}' : ' ¶${n.first}-${n.last}';

  /// The ways [chosen] of [a] can be said, the one people use first.
  static List<String> all(String publication, Article a, String title, List<Block> chosen, {int? chapter}) {
    // His own file is never named.
    if (isOwnPlace(publication)) return const ['From a file of mine'];
    final h = head(publication), whole = chosen.isEmpty || chosen.length >= a.blocks.where((b) => b.text.trim().isNotEmpty).length, out = <String>[];
    final from = chosen.isEmpty ? -1 : a.blocks.indexOf(chosen.first);
    // The numbers printed at them; a point belongs to the number above it.
    final printed = [for (final b in chosen) ?b.printed];
    if (printed.isEmpty && from >= 0) {
      final up = a.blocks.sublist(0, from + 1).lastWhere((b) => b.printed != null, orElse: () => const Block(BlockKind.text)).printed;
      if (up != null) printed.add(up);
    }
    final numbered = a.blocks.any((b) => b.printed != null), said = whole ? '' : _pars(printed);
    // The page it starts on.
    int? page;
    for (final e in a.pages.entries) {
      final i = a.blocks.indexWhere((b) => b.pid == e.value);
      if (i >= 0 && i <= (from < 0 ? 0 : from) && (page == null || e.key > page)) page = e.key;
    }
    if (whole && a.pages.isNotEmpty) page = a.pages.keys.reduce((a, b) => a < b ? a : b);
    // The place among those without numbers; for a heading, of what's before it.
    int count(int start, Block b) {
      final all = a.counted(start), i = a.blocks.indexOf(b);
      final at = all.indexOf(b);
      return at >= 0 ? at + 1 : max(1, all.where((x) => !x.aside && a.blocks.indexOf(x) <= i).length);
    }
    final named = title.replaceAll(RegExp('[“”"]'), '').replaceAll('\n', ' ').trim();
    String byName() => '${h.startsWith('it') ? 'Insight' : h} “${named.length > 90 ? named.substring(0, 90).trimRight() : named}”${whole ? '' : numbered ? said : _pars({count(0, chosen.first), count(0, chosen.last)})}';
    if (h.startsWith('it')) out.add(byName());
    if (RegExp(r'^\D{0,9}(\d{1,3})(?!\d|:|-)').firstMatch(title)?[1] ?? (chapter == null ? null : '$chapter') case final String n when publication.endsWith('|0') && !h.startsWith('it')) {
      final at = h == 'sjj' ? 'Song $n' : '$h ${const {'lff', 'lfb', 'lmd', 'th'}.contains(h) ? h == 'th' ? 'study' : 'lesson' : 'chap.'} $n';
      if (!whole && !numbered && h != 'sjj') out.add('$at${_pars({count(0, chosen.first), count(0, chosen.last)})}');
      out.add('$at$said');
    }
    if (page != null) {
      // "be 9" and "ct 9" could be anything: it's said that it's a page.
      final p = publication.endsWith('|0') && pubsIn('$h $page').isEmpty ? 'p. $page' : '$page';
      if (whole || numbered && said.isNotEmpty) out.add('$h $p$said');
      final start = a.blocks.indexWhere((b) => b.pid == a.pages[page]);
      if (!whole && !numbered && start >= 0 && from >= start) out.add('$h $p${_pars({count(start, chosen.first), count(start, chosen.last)})}');
    }
    if (!h.startsWith('it')) out.add(byName());
    return out;
  }

  /// The first of them that leads back to [chosen]; else to the article.
  static Future<String?> of(Shelf shelf, String publication, int document, Article a, String title, List<Block> chosen) async {
    String? near;
    final v = await shelf.open(publication);
    if (isOwnPlace(publication)) {
      final part = v.contents.indexWhere((c) => c.document == document), pids = [for (final b in chosen) ?b.pid];
      return 'My file ${publication.substring(4, 16)}, part ${part + 1}${pids.isEmpty ? '' : _pars({pids.first, pids.last})}';
    }
    for (final s in all(publication, a, title, chosen, chapter: v.chapter(document))) {
      final to = pubsIn(s).where((c) => c.start == 0 && c.end == s.length).firstOrNull;
      if (to == null) continue;
      try {
        final q = await shelf.find(to);
        if (q.document != document) continue;
        final got = [for (final b in q.blocks) if (b.text.trim().isNotEmpty) b.pid], want = [for (final b in chosen) b.pid];
        if (chosen.isEmpty || got.firstOrNull == want.first && want.every(got.contains) && got.length <= want.length + 6) return s;
        near ??= s;
      } on ShelfError {
        continue;
      }
    }
    return near;
  }
}
