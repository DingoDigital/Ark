import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Something in a line that may be wrong, and what it could be instead.
@immutable
class Flaw {
  const Flaw(this.from, this.to, {this.grammar = false, this.better = const [], this.why = '', this.sure = false});
  final int from, to;

  /// Else it's the spelling.
  final bool grammar;

  /// For grammar only: spelling is looked up when it's asked for ([Speller.suggest]).
  final List<String> better;
  final String why;

  /// So plain that it may be put right by itself.
  final bool sure;
}

/// Checks spelling and a little grammar, on this device alone. Every English
/// counts: colour and color are both right. Words of the Bible and the
/// publications that no dictionary has are learned from their own text.
class Speller extends ChangeNotifier {
  /// By word in small letters: 1 to 6 for how rare it is, 0 for a name.
  Map<String, int> _words = const {};

  /// Learned from publications: in small letters, and as it's written there.
  final _learned = <String, String>{};

  /// Out of files of his own: known while Ark is open, written nowhere.
  final _passing = <String, String>{};
  Set<String> _mine = const {};

  /// Left as they are on this device: words in small letters, and whole slips
  /// of grammar.
  Set<String> _left = const {};
  final _from = <String>{};
  File? _file;
  bool spelling = true, grammar = true, fixSpelling = false, fixGrammar = false;

  bool get ready => _words.isNotEmpty;
  int get learned => _learned.length;
  List<String> get mine => _mine.toList()..sort();
  List<String> get ignored => _left.toList()..sort();
  static String leaves(String t) => t.trim().toLowerCase().replaceAll('’', "'");

  Future<void> open(String folder) async {
    _file = File('$folder/words.json');
    final packed = await rootBundle.load('words/english.gz'), kept = await _file!.exists() ? await _file!.readAsString() : '';
    final (words, had) = await _unpack(packed.buffer.asUint8List(packed.offsetInBytes, packed.lengthInBytes), kept);
    if (had != null) {
      _from.addAll((had['from'] as List).cast<String>());
      for (final w in (had['words'] as List).cast<String>()) {
        _learned[w.toLowerCase()] = w;
      }
    }
    _words = words;
    _fresh();
  }

  static Future<(Map<String, int>, Map<String, Object?>?)> _unpack(Uint8List packed, String kept) => Isolate.run(() {
        final out = <String, int>{};
        for (final l in const LineSplitter().convert(ascii.decode(gzip.decode(packed)))) {
          final n = l.codeUnitAt(l.length - 1);
          out[l.substring(0, l.length - 1)] = n == 78 ? 0 : n - 48;
        }
        Map<String, Object?>? had;
        try {
          if (kept.isNotEmpty) had = jsonDecode(kept) as Map<String, Object?>;
        } on FormatException {
          had = null; // learned anew
        }
        return (out, had);
      });

  void _fresh() {
    _lines.clear();
    notifyListeners();
  }

  /// What's checked, and his own words. Only tells when something's different.
  void set({required bool spelling, required bool grammar, required bool fixSpelling, required bool fixGrammar, required Set<String> mine, Set<String> ignored = const {}}) {
    if (this.spelling == spelling && this.grammar == grammar && this.fixSpelling == fixSpelling && this.fixGrammar == fixGrammar && setEquals(_mine, mine) && setEquals(_left, ignored)) return;
    this.spelling = spelling;
    this.grammar = grammar;
    this.fixSpelling = fixSpelling;
    this.fixGrammar = fixGrammar;
    _mine = mine;
    _left = ignored;
    _fresh();
  }

  bool knowsSource(String source) => _from.contains(source);

  /// Takes the words no dictionary has out of [text], once for each [source].
  /// Not [keep]: they're from a file of his own, and are written nowhere.
  Future<void> learn(String source, List<String> text, {bool keep = true}) async {
    if (!ready || !_from.add(source)) return;
    final have = _words, found = text.fold(0, (n, t) => n + t.length) > 200000 ? await _beside(text, have) : _odd(text, have);
    final to = keep ? _learned : _passing;
    var fresh = false;
    for (final w in found) {
      final low = w.toLowerCase();
      if (to.containsKey(low)) continue;
      to[low] = w;
      fresh = true;
    }
    if (fresh) _fresh();
    if (!keep) return;
    final f = _file;
    if (f == null) return;
    final part = File('${f.path}.part');
    await (_writing = _writing.then((_) async {
      if (_shut) return;
      await part.writeAsString(jsonEncode({'from': [..._from.where((s) => !s.startsWith('own '))], 'words': [..._learned.values]}));
      await part.rename(f.path);
    }).onError((_, _) {}));
  }

  Future<void> _writing = Future.value();
  static Future<List<String>> _beside(List<String> text, Map<String, int> have) => Isolate.run(() => _odd(text, have));

  /// Words [have] lacks. One that's always written with a capital is a name.
  static List<String> _odd(List<String> text, Map<String, int> have) {
    final out = <String, String>{};
    for (final t in text) {
      for (final m in _word.allMatches(_plain(t))) {
        final w = _bare(m[0]!), low = w.toLowerCase();
        if (w.length < 3 || have.containsKey(low) || !_latin.hasMatch(w) || w == w.toUpperCase()) continue;
        final had = out[low];
        if (had == null || had != low && w == low) out[low] = w;
      }
    }
    return out.values.toList();
  }

  // Looking at a line

  static final _word = RegExp(r"\p{L}(?:[\p{L}\p{M}'’ʹ·\u00ad]*[\p{L}ʹ])?", unicode: true), _latin = RegExp(r"^[A-Za-z'’]+$");
  /// Without the marks that say how a name is spoken: "Midʹi·an".
  static String _plain(String t) => t.replaceAll(_spoken, '');
  static final _spoken = RegExp('[ʹ·\u00ad]');
  static const _short = {
    "don't", "can't", "won't", "isn't", "aren't", "wasn't", "weren't", "doesn't", "didn't", "hasn't", "haven't", "hadn't", "wouldn't", "couldn't", "shouldn't", "mustn't", "needn't", "mightn't", "shan't", "ain't", "oughtn't", //
    "i'm", "o'clock", "let's", "ma'am", "y'all",
  };
  static final _sung = RegExp('[aeiouyAEIOUY]');

  /// In the lists, but here it's always a slip.
  static const _never = {'jehova'};
  static String _bare(String w) => w.replaceFirst(RegExp(r"['’]s$", caseSensitive: false), '');

  bool knows(String word) {
    final w = _plain(word).toLowerCase().replaceAll('’', "'");
    if (_has(w) || _short.contains(w) || _left.contains(w)) return true;
    final cut = w.indexOf("'");
    return cut > 0 && const {"'s", "'ll", "'ve", "'re", "'d"}.contains(w.substring(cut)) && _has(w.substring(0, cut));
  }

  bool _has(String w) => _mine.contains(w) || !_never.contains(w) && (_words.containsKey(w) || _learned.containsKey(w) || _passing.containsKey(w));

  /// Each line is looked at once, until its words change.
  final _lines = <String, List<Flaw>>{};
  List<Flaw> line(String text) {
    if (!ready || !spelling && !grammar || text.length < 2) return const [];
    if (_lines[text] case final had?) return had;
    if (_lines.length > 1500) _lines.clear();
    return _lines[text] = [if (spelling) ..._spelt(text), if (grammar) for (final f in _said(text)) if (_left.isEmpty || !_left.contains(leaves(text.substring(f.from, f.to)))) f];
  }

  List<Flaw> _spelt(String text) {
    final out = <Flaw>[];
    var words = 0, odd = 0;
    for (final m in _word.allMatches(text)) {
      final w = _plain(m[0]!);
      words++;
      // "kg", "vs" and the like are no words.
      if (w.length < 2 || w.length == 2 && !_sung.hasMatch(w) || knows(w)) continue;
      odd++;
      // Part of an address, a number or a name with signs in it.
      final before = m.start == 0 ? ' ' : text[m.start - 1], after = m.end >= text.length ? ' ' : text[m.end];
      if ('0123456789@/\\_#.'.contains(before) || '0123456789@/\\_'.contains(after) || after == '.' && m.end + 1 < text.length && RegExp('[a-z]').hasMatch(text[m.end + 1])) continue;
      if (!_latin.hasMatch(w) || w == w.toUpperCase()) continue;
      if (w.substring(1) != w.substring(1).toLowerCase()) continue;
      // A name nobody told it isn't wrong, unless it's nearly one it knows.
      if (w[0] != w[0].toLowerCase() && (w.length < 6 || !_near(w.toLowerCase()).any(_learnedName))) continue;
      out.add(Flaw(m.start, m.end));
    }
    // Mostly words it doesn't have: another language.
    return words >= 4 && odd * 10 > words * 6 ? const [] : out;
  }

  bool _learnedName(String w) => _learned.containsKey(w) || (_words[w] ?? 9) < (w.length > 7 ? 7 : 4);

  // What was meant

  static const _letters = 'abcdefghijklmnopqrstuvwxyz';

  /// Known words one slip away from [w].
  Iterable<String> _near(String w) => {
        for (var i = 0; i < w.length; i++) ...[
          if (i + 1 < w.length) w.substring(0, i) + w[i + 1] + w[i] + w.substring(i + 2),
          w.substring(0, i) + w.substring(i + 1),
          for (var c = 0; c < 26; c++) w.substring(0, i) + _letters[c] + w.substring(i + 1),
        ],
        for (var i = 0; i <= w.length; i++) for (var c = 0; c < 26; c++) w.substring(0, i) + _letters[c] + w.substring(i),
      }.where((x) => x != w && x.isNotEmpty && _has(x));

  /// The lower, the likelier: how common the word is, and how easy the slip.
  double _odds(String w, String to) {
    final rare = _mine.contains(to) ? 1 : _words[to] ?? 3, common = rare == 0 ? 3 : rare;
    var slip = 2.0;
    final a = w.split('')..sort(), b = to.split('')..sort();
    if (a.join() == b.join()) {
      slip = .4; // letters that changed places
    } else if (_once(w) == _once(to)) {
      slip = .5; // a double letter, or one too few
    } else if (w.length < to.length) {
      slip = 1.4;
    }
    if (w[0] != to[0]) slip += 2;
    return common + slip * 1.5;
  }

  static String _once(String w) => w.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);

  static int _apart(String a, String b, int most) {
    if ((a.length - b.length).abs() > most) return most + 1;
    var row = List.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final next = List.filled(b.length + 1, i);
      var least = i;
      for (var j = 1; j <= b.length; j++) {
        next[j] = min(min(next[j - 1], row[j]) + 1, row[j - 1] + (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1));
        least = min(least, next[j]);
      }
      if (least > most) return most + 1;
      row = next;
    }
    return row.last;
  }

  /// At most four words [word] may have been meant to be, the likeliest first.
  List<String> suggest(String marked) {
    final word = _plain(marked), w = word.toLowerCase().replaceAll('’', "'"), found = <String, double>{for (final x in _near(w)) x: _odds(w, x)};
    final whole = _short.where((s) => s.replaceAll("'", '') == w.replaceAll("'", '')).firstOrNull;
    if (whole != null) found[whole] = 0;
    for (var i = 1; i < w.length; i++) {
      final a = _words[w.substring(0, i)] ?? 9, b = _words[w.substring(i)] ?? 9;
      if (a == 1 && b <= 2 && b > 0 && (i > 1 || w[0] == 'a' || w[0] == 'i') && w.length - i > 2) found['${w.substring(0, i)} ${w.substring(i)}'] = 3.2;
    }
    if (found.length < 2 && w.length > 3) {
      for (final x in _words.keys.followedBy(_learned.keys)) {
        if (x.codeUnitAt(0) != w.codeUnitAt(0) || found.containsKey(x)) continue;
        if (_apart(w, x, 2) <= 2) found[x] = _odds(w, x) + 4;
      }
    }
    final all = found.keys.toList()..sort((a, b) => found[a]!.compareTo(found[b]!));
    return [for (final x in all.take(4)) _like(word, x)];
  }

  /// [to] with the capitals [word] has, or its own if it's a name.
  String _like(String word, String to) {
    final name = _learned[to] ?? to;
    if (word.length > 1 && word == word.toUpperCase()) return to.toUpperCase();
    return word[0] != word[0].toLowerCase() || _words[to] == 0 ? name[0].toUpperCase() + name.substring(1) : name;
  }

  /// The one word [word] must have been, or null if there's any doubt. Names
  /// are never touched.
  String? sure(String word) {
    final w = word.toLowerCase().replaceAll('’', "'");
    if (word != w && word[0] != 'I' || w.length < 3 || knows(w)) return null;
    if (_short.where((s) => s != "ain't" && s.replaceAll("'", '') == w).firstOrNull case final s?) return s;
    final all = [for (final x in _near(w)) (x, _odds(w, x))]..sort((a, b) => a.$2.compareTo(b.$2));
    if (all.isEmpty) return null;
    final (best, odds) = all.first;
    // A short word is one slip from many others.
    if (odds > (w.length < 5 ? 1.7 : 3.2) || (_words[best] ?? 9) > 3 || _words[best] == 0) return null;
    return all.length > 1 && all[1].$2 - odds < (w.length < 5 ? 1.5 : 1.2) ? null : best;
  }

  // Grammar: a few things that are wrong wherever they stand.

  static RegExp _r(String s) => RegExp(s, caseSensitive: false);
  static final _rules = <(RegExp, String, bool, String? Function(Match m))>[
    (RegExp(r"\bi(?=(?:['’](?:m|ve|ll|d))?(?:\s|[,;!?]|$))(?!\.)"), 'A capital I', true, (_) => 'I'),
    (_r(r"(?<!\b(?:the|full|and|his|her|its|your|my|our|their|great|all) )\b(could|should|would|might|must) of\b(?! course)"), '"Have", not "of"', true, (m) => '${m[1]} have'),
    (_r(r"\b([a-z]{2,})\s+\1\b"), 'The same word twice', false, (m) => const {'had', 'that', 'very', 'holy', 'amen', 'truly', 'no', 'many', 'come', 'ha', 'eloi', 'eli', 'lord', 'father', 'really', 'bye'}.contains(m[1]!.toLowerCase()) || m[1]!.startsWith(RegExp('[A-Z]')) && m[0]!.endsWith(m[1]!) ? null : m[1]!),
    (_r(r"\b(a)\s+(?=([a-z]+))"), '"An" before a vowel', false, (m) => _vowel(m[2]!) == true ? '${m[1]}n ' : null),
    (_r(r"\b(an)\s+(?=([a-z]+))"), '"A" before a consonant', false, (m) => _vowel(m[2]!) == false ? '${m[1]![0]} ' : null),
    (_r(r"(?<=[a-z] )(more|less|better|worse|rather|greater|fewer|older|younger|higher|lower|larger|smaller|stronger) then\b(?! (?:he|she|it|they|we|i|you|the)\b)"), '"Than" compares', false, (m) => '${m[1]} than'),
    (_r(r"(?<=^|[.!?;,]\s|\b(?:and|but|because|that|if|when|so)\s)(we|they|you) was\b"), '"Were" goes with it', false, (m) => '${m[1]} were'),
    (_r(r"(?<=^|[.!?;,]\s|\b(?:and|but|because|that|so)\s)(he|she|it) don(['’])t\b"), '"Doesn\'t" goes with it', false, (m) => '${m[1]} doesn${m[2]}t'),
    (_r(r"(?<=^|[.!?;,]\s)(he|she|it) have\b"), '"Has" goes with it', false, (m) => '${m[1]} has'),
    (_r(r"\btheir (is|are|was|were)\b"), '"There"', false, (m) => '${m[0]!.startsWith('T') ? 'There' : 'there'} ${m[1]}'),
    (_r(r"\byour welcome\b(?! \w)"), '"You\'re" is "you are"', false, (m) => m[0]!.startsWith('Y') ? "You're welcome" : "you're welcome"),
    (RegExp(r"(?<=\p{L}) +([,;?!])(?=\s|$)", unicode: true), 'No space before this', false, (m) => m[1]),
  ];

  /// Whether [next] sounds as if it starts with a vowel; null if it isn't sure.
  static bool? _vowel(String next) {
    final w = next.toLowerCase();
    if (next.length < 2 || next == next.toUpperCase()) return null;
    if (RegExp(r'^(hour|honest|honou?r|heir)').hasMatch(w)) return true;
    if (RegExp(r'^(uni(?!n|m|d)|unanim|uten|use|usu|uti|ura|eu|ewe|one\b|once|ubiq|u[ks]|herb)').hasMatch(w)) return w.startsWith('herb') ? null : false;
    if (const {'and', 'or', 'as', 'is', 'in', 'of', 'on', 'at', 'if', 'it', 'historic', 'historical', 'hotel', 'hundred'}.contains(w)) return null;
    return 'aeiou'.contains(w[0]);
  }

  List<Flaw> _said(String line) {
    // The same length, but a name stays one word: the "i" of "Aʹi" is no word.
    final out = <Flaw>[], text = line.replaceAll(_spoken, 'x');
    for (final (rule, why, sure, better) in _rules) {
      for (final m in rule.allMatches(text)) {
        final b = better(m);
        if (b == null || b == m[0] || out.any((f) => f.from < m.end && f.to > m.start)) continue;
        // The space after "a" is only there to find the next word.
        final end = m[0]!.endsWith(' ') ? m.end - (m[0]!.length - m[0]!.trimRight().length) : m.end;
        out.add(Flaw(m.start, end, grammar: true, better: [b.trimRight()], why: why, sure: sure));
      }
    }
    return out..sort((a, b) => a.from.compareTo(b.from));
  }

  /// What goes right by itself in [text] once something was typed at [at],
  /// just after a word.
  ({int from, int to, String put})? fix(String text, int at) {
    if (!ready || !fixSpelling && !fixGrammar || at < 1 || at > text.length) return null;
    if (fixSpelling) {
      final m = _word.allMatches(text).where((m) => m.end == at).firstOrNull;
      if (m != null && line(text).any((f) => !f.grammar && f.from == m.start) || m != null && !spelling && _spelt(text).any((f) => f.from == m.start)) {
        if (sure(m[0]!) case final String to) return (from: m.start, to: m.end, put: to);
      }
    }
    if (fixGrammar) {
      for (final f in _said(text)) {
        if (f.sure && f.to == at) return (from: f.from, to: f.to, put: f.better.first);
      }
    }
    return null;
  }

  Future<void> settled() => _writing;

  /// Ark closes: what's being written is finished, and nothing after it.
  bool _shut = false;
  Future<void> close() {
    _shut = true;
    return _writing;
  }
}
