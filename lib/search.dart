/// Finds what somebody means, for every search in Ark. Known ways of doing it,
/// all on this device: words are compared without their endings and accents;
/// one that nothing has is taken for a slip of the finger or written as it
/// sounds; rare words count more than common ones (BM25), and words close
/// together and in order more than scattered ones. What's much weaker than the
/// best answer isn't shown at all.
library;

import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'kin.dart';
import 'scripture.dart';
import 'study.dart' show books;

/// Whether a word is a real one that Ark's dictionary has. Then it isn't a slip.
bool Function(String word) realWord = (_) => false;

// Words

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a', 'ą': 'a', 'æ': 'ae', 'ç': 'c', 'ć': 'c', 'č': 'c', 'ď': 'd', 'đ': 'd', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ę': 'e', 'ě': 'e', //
  'ğ': 'g', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ı': 'i', 'ł': 'l', 'ñ': 'n', 'ń': 'n', 'ň': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ø': 'o', 'ō': 'o', 'ő': 'o', 'œ': 'oe', 'ř': 'r', 'ś': 's', 'š': 's', 'ş': 's', 'ș': 's', //
  'ß': 'ss', 'ť': 't', 'ţ': 't', 'ț': 't', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ů': 'u', 'ű': 'u', 'ý': 'y', 'ÿ': 'y', 'ź': 'z', 'ż': 'z', 'ž': 'z', '\u0300': '', '\u0301': '', '\u0302': '', '\u0303': '', '\u0308': '', '\u0327': '',
};

// Of each sign once: 1 a letter or number, 2 one that's a word by itself
// (Chinese, Japanese, Thai), 3 only says how a name is spoken, 4 nothing.
final _signs = Uint8List(0x10000);
final _letter = RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true);
int _sign(int c) {
  if (c < 128) return c >= 97 && c <= 122 || c >= 65 && c <= 90 || c >= 48 && c <= 57 ? 1 : 4;
  return _signs[c] != 0
      ? _signs[c]
      : _signs[c] = const {0x2b9, 0xb7, 0xad, 0x200b, 0x2060, 0xfeff}.contains(c)
          ? 3
          : c >= 0x3040 && c <= 0x30ff || c >= 0x3400 && c <= 0x9fff || c >= 0x0e00 && c <= 0x0eff
              ? 2
              : c >= 0xd800 && c <= 0xdfff || _letter.hasMatch(String.fromCharCode(c))
                  ? 1
                  : 4;
}

/// The words of [text] as they're compared, and where each stands: "Midʹi·an's"
/// is `midian`.
Iterable<({int start, int end, String word})> wordsIn(String text) sync* {
  var i = 0;
  while (i < text.length) {
    final kind = _sign(text.codeUnitAt(i));
    if (kind > 2) {
      i++;
      continue;
    }
    final from = i++;
    if (kind == 2) {
      yield (start: from, end: i, word: text[from]);
      continue;
    }
    while (i < text.length) {
      final c = text.codeUnitAt(i), k = _sign(c);
      if (k == 1 || k == 3) {
        i++;
      } else if ((c == 0x27 || c == 0x2019) && i + 1 < text.length && _sign(text.codeUnitAt(i + 1)) == 1) {
        i += 2;
      } else {
        break;
      }
    }
    final word = _same(text.substring(from, i));
    if (word.isNotEmpty) yield (start: from, end: i, word: word);
  }
}

/// The words of [text] as numbers, without making anything of them: for going
/// through a whole library. Of each two: the word, and how it begins, its first
/// [begin] letters or all of a shorter one. Gives back how many it put in [out],
/// which has to be longer than [text].
int codesIn(String text, Uint32List out, int begin) {
  var i = 0, n = 0;
  final long = text.length;
  while (i < long) {
    final from = i;
    var h = 0x811c9dc5, start = h, c = 0;
    while (i < long) {
      c = text.codeUnitAt(i);
      if (c >= 65 && c <= 90) {
        c |= 32;
      } else if (!(c >= 97 && c <= 122 || c >= 48 && c <= 57)) {
        break;
      }
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
      i++;
      if (i - from <= begin) start = h;
    }
    if (i < long && (c >= 128 || c == 0x27)) {
      // An accent, another alphabet, an apostrophe: the careful way, for this
      // stretch of it up to the next plain space.
      var to = i;
      while (to < long && text.codeUnitAt(to) != 32) {
        to++;
      }
      for (final w in wordsIn(text.substring(from, to))) {
        out[n++] = codeOf(w.word);
        out[n++] = codeOf(w.word, begin);
      }
      i = to;
    } else if (i > from) {
      out[n++] = h;
      out[n++] = start;
    } else {
      i++;
    }
  }
  return n;
}

/// The number [codesIn] gives a word, or its first [begin] letters.
int codeOf(String word, [int? begin]) {
  var h = 0x811c9dc5;
  for (var i = 0; i < word.length && (begin == null || i < begin); i++) {
    h = ((h ^ word.codeUnitAt(i)) * 0x01000193) & 0xffffffff;
  }
  return h;
}

String _same(String w) {
  var plain = true;
  for (var i = 0; i < w.length; i++) {
    final c = w.codeUnitAt(i);
    if (c < 97 && (c < 48 || c > 57) || c > 122) plain = false;
  }
  if (plain) return w;
  final out = StringBuffer(), low = w.toLowerCase();
  for (var i = 0; i < low.length; i++) {
    final c = low.codeUnitAt(i);
    if (c == 0x27 || c == 0x2019) {
      if (i == low.length - 2 && low[i + 1] == 's') break;
      continue;
    }
    if (c >= 128) {
      if (_sign(c) == 3) continue;
      out.write(_accents[low[i]] ?? low[i]);
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

final _number = RegExp(r'^\d+$'), _latin = RegExp(r'^[a-z]+$'), _sung = RegExp('[aeiouy]');

/// A word without its ending: forgive, forgives, forgiving, forgiveness.
String stem(String w) {
  if (irregular[w] case final s?) return s;
  if (w.length < 4 || !_latin.hasMatch(w)) return w;
  var s = w;
  if (s.length > 4 && (s.endsWith('ies') || s.endsWith('ied'))) {
    s = '${s.substring(0, s.length - 3)}y';
  } else if (RegExp('(?:ss|sh|ch|x|z|o)es\$').hasMatch(s)) {
    s = s.substring(0, s.length - 2);
  } else if (s.endsWith('s') && !RegExp('[sui]s\$').hasMatch(s)) {
    s = s.substring(0, s.length - 1);
  }
  if (irregular[s] case final t?) return t;
  if (s.length > 6 && s.endsWith('ness')) s = s.substring(0, s.length - 4);
  if (s.length > 5 && s.endsWith('ly')) s = s.substring(0, s.length - 2);
  for (final end in const ['ing', 'ed']) {
    if (!s.endsWith(end)) continue;
    final t = s.substring(0, s.length - end.length);
    if (t.length < 3 || !_sung.hasMatch(t)) break;
    s = t[t.length - 1] == t[t.length - 2] && !'lsz'.contains(t[t.length - 1]) ? t.substring(0, t.length - 1) : t;
    break;
  }
  // Both ways of writing English: honour and honor, baptise and baptize.
  if (s.length > 4 && s.endsWith('our')) s = '${s.substring(0, s.length - 3)}or';
  if (s.length > 4 && s.endsWith('e')) s = s.substring(0, s.length - 1);
  if (s.length > 5 && s.endsWith('is')) s = '${s.substring(0, s.length - 2)}iz';
  if (s.length > 3 && s.endsWith('y')) s = '${s.substring(0, s.length - 1)}i';
  return s;
}

/// Roughly how it sounds: Nebuchadnezzar and Nebakanezer come close.
String sound(String w) {
  var s = w
      .replaceAll('ph', 'f')
      .replaceAll(RegExp('[cs]ch|ck|ch|q'), 'k')
      .replaceAll(RegExp('c(?=[eiy])'), 's')
      .replaceAll('c', 'k')
      .replaceAll('x', 'ks')
      .replaceAll('z', 's')
      .replaceAll('gh', '')
      .replaceAll('th', 't')
      .replaceAll('v', 'f')
      .replaceAll('dg', 'j');
  if (s.isEmpty) return s;
  s = (_sung.hasMatch(s[0]) ? 'a' : s[0]) + s.substring(1).replaceAll(RegExp('[aeiouyhw]'), '');
  return s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
}

/// How many slips apart: a letter wrong, missing, too many, or two swapped.
/// More than [most] is only said to be more.
int slips(String a, String b, int most) {
  if ((a.length - b.length).abs() > most) return most + 1;
  var before = List.filled(b.length + 1, 0), last = List.generate(b.length + 1, (i) => i), now = List.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    now[0] = i;
    var least = i;
    for (var j = 1; j <= b.length; j++) {
      var n = min(min(last[j], now[j - 1]) + 1, last[j - 1] + (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1));
      if (i > 1 && j > 1 && a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) && a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) n = min(n, before[j - 2] + 1);
      now[j] = n;
      least = min(least, n);
    }
    if (least > most) return most + 1;
    final t = before;
    before = last;
    last = now;
    now = t;
  }
  return last[b.length];
}

int _allowed(String w) => w.length < 4 ? 0 : w.length < 6 ? 1 : w.length < 10 ? 2 : 3;

// Finding

/// Something found. [words]: which of its words answered, to mark them.
class Hit<T> {
  const Hit(this.item, this.score, this.words, {this.all = true});
  final T item;
  final double score;
  final Set<String> words;

  /// Everything that was asked for is in it.
  final bool all;
}

/// All words of many texts, ready to be asked. Numbers and words only, so it can
/// be made on another thread.
class Pile {
  Pile._(this.vocabulary, this._tokens, this._fields, this._starts, this._at, this._in, this._groups);

  /// Which texts belong together, such as the verses of a chapter: what's asked
  /// for may be spread over a few of them. Null if none do.
  final Uint32List? _groups;
  final List<String> vocabulary;
  final Uint32List _tokens, _starts, _at, _in; // by text: its words; by word: the texts with it
  final Uint8List _fields;
  int get length => _starts.length - 1;

  /// [texts]: the parts of each, with how much a word there counts (1 is plain).
  factory Pile(Iterable<List<(String, double)>> texts, {List<int>? groups}) {
    final ids = <String, int>{}, vocabulary = <String>[], starts = <int>[0];
    var tokens = Uint32List(1024), fields = Uint8List(1024), n = 0;
    for (final parts in texts) {
      for (final (text, weight) in parts) {
        final f = (weight * 20).round().clamp(1, 255);
        for (final w in wordsIn(text)) {
          if (n == tokens.length) {
            tokens = Uint32List(n * 2)..setAll(0, tokens);
            fields = Uint8List(n * 2)..setAll(0, fields);
          }
          tokens[n] = ids[w.word] ??= (vocabulary..add(w.word)).length - 1;
          fields[n++] = f;
        }
      }
      starts.add(n);
    }
    final many = Uint32List(vocabulary.length + 1), seen = Int32List(vocabulary.length)..fillRange(0, vocabulary.length, -1);
    void each(void Function(int word, int text) f) {
      seen.fillRange(0, seen.length, -1);
      for (var d = 0; d < starts.length - 1; d++) {
        for (var i = starts[d]; i < starts[d + 1]; i++) {
          if (seen[tokens[i]] == d) continue;
          seen[tokens[i]] = d;
          f(tokens[i], d);
        }
      }
    }

    each((w, _) => many[w + 1]++);
    for (var i = 1; i < many.length; i++) {
      many[i] += many[i - 1];
    }
    final next = Uint32List.fromList(many), inside = Uint32List(many.last);
    each((w, d) => inside[next[w]++] = d);
    return Pile._(vocabulary, Uint32List.sublistView(tokens, 0, n), Uint8List.sublistView(fields, 0, n), Uint32List.fromList(starts), many, inside, groups == null ? null : Uint32List.fromList(groups));
  }

  late final Map<String, int> _ids = {for (final (i, w) in vocabulary.indexed) w: i};
  late final Map<String, List<int>> _stems = () {
    final out = <String, List<int>>{};
    for (final (i, w) in vocabulary.indexed) {
      (out[stem(w)] ??= []).add(i);
    }
    return out;
  }();
  late final List<String> _sounds = [for (final w in vocabulary) w.length > 3 && _latin.hasMatch(w) ? sound(w) : ''];
  int _many(int word) => _at[word + 1] - _at[word];
  late final double _usual = length == 0 ? 1 : max(1, _tokens.length / length);

  final _meant = <String, Map<int, double>>{};

  /// The words here that [w] can stand for, and how sure that is. [open]: it may
  /// be half typed. [wide]: nothing was found, so guess more.
  Map<int, double> _means(String w, {required bool open, required bool wide}) {
    if (_meant.length > 400) _meant.clear();
    return _meant['$w $open $wide'] ??= () {
      final out = <int, double>{};
      void put(int id, double sure) => out[id] = max(out[id] ?? 0, sure);
      final exact = _ids[w];
      if (exact != null) put(exact, 1);
      if (_number.hasMatch(w)) return out;
      final root = stem(w);
      for (final id in _stems[root] ?? const <int>[]) {
        put(id, .92);
      }
      // Words that mean much the same, and those of older translations.
      for (final (k, sure) in kinOf(root)) {
        for (final id in _stems[k] ?? const <int>[]) {
          put(id, sure);
        }
      }
      var had = [for (final e in out.entries) if (e.value > .9) _many(e.key)].fold(0, (a, b) => a + b);
      if (w.length > 1 && (open && (had < 3 || w.length > 3) || had == 0 && w.length > 3)) {
        final sure = had == 0 ? .8 : .5;
        for (final (id, v) in vocabulary.indexed) {
          if (v.length > w.length && v.startsWith(w)) put(id, sure);
        }
        if (had == 0) had = out.length;
      }
      if ((had == 0 || wide) && w.length > 3 && _latin.hasMatch(w)) {
        // A real word that isn't here is only taken for one that sounds alike.
        final real = realWord(w);
        if (!real || wide) _slipped(w, real, put);
      }
      return out;
    }();
  }

  void _slipped(String w, bool real, void Function(int, double) put) {
    final most = real ? 1 : _allowed(w), said = sound(w), some = <(double, int, int)>[];
    for (final (id, v) in vocabulary.indexed) {
      if (v == w || v.length < 3 || (v.length - w.length).abs() > max(most, 4)) continue;
      final alike = _sounds[id] == said && said.length > 1;
      if (real && !alike) continue;
      var n = slips(w, v, real ? 1 : most + 2);
      if (n > (real ? 1 : most + 2)) continue;
      if (n > most) {
        if (said.length < 4 || _sounds[id].isEmpty || (alike ? 0 : slips(said, _sounds[id], 1)) > 1) continue;
        n = most + (alike ? 0 : 1);
      }
      some.add((n - (alike ? .6 : 0) + (v.codeUnitAt(0) == w.codeUnitAt(0) ? 0 : .5) - log(_many(id) + 1) * .06, id, n));
    }
    if (some.isEmpty) return;
    some.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (cost, id, n) in some.take(4)) {
      if (cost > some.first.$1 + .4) break;
      final sure = n < 2 ? .8 : n == 2 ? .7 : .6;
      put(id, sure);
      for (final same in _stems[stem(vocabulary[id])] ?? const <int>[]) {
        put(same, sure * .95);
      }
    }
  }

  int _exactly(String w) => _ids[w] == null ? 0 : _many(_ids[w]!);

  /// What was typed, as words to look for: two that were run together or torn
  /// apart are put right.
  List<String> _asked(String typed) {
    bool has(String w) => _stems.containsKey(stem(w));
    // "Loveth", "suffereth".
    String now(String w) => w.length > 5 && w.endsWith('eth') && !has(w) && (realWord(w.substring(0, w.length - 3)) || has(w.substring(0, w.length - 3))) ? w.substring(0, w.length - 3) : w;
    final all = [for (final w in wordsIn(typed)) now(w.word)], out = <String>[];
    for (var i = 0; i < all.length; i++) {
      final w = all[i];
      if (i + 1 < all.length && !_number.hasMatch(w) && _ids['$w${all[i + 1]}'] != null && (!has(w) || !has(all[i + 1]) || w.length + all[i + 1].length > 5 && _many(_ids['$w${all[i + 1]}']!) >= min(_exactly(w), _exactly(all[i + 1])))) {
        out.add('$w${all[++i]}');
        continue;
      }
      if (w.length > 6 && !has(w) && _latin.hasMatch(w) && !realWord(w) && _means(w, open: false, wide: false).isEmpty) {
        final cut = [for (var k = 3; k < w.length - 2; k++) if (_ids[w.substring(0, k)] case final a? when _ids.containsKey(w.substring(k))) (min(_many(a), _many(_ids[w.substring(k)]!)), k)]..sort((a, b) => b.$1.compareTo(a.$1));
        if (cut.isNotEmpty && i + 1 < all.length) {
          out
            ..add(w.substring(0, cut.first.$2))
            ..add(w.substring(cut.first.$2));
          continue;
        }
      }
      out.add(w);
    }
    return out.length > 24 ? out.sublist(0, 24) : out;
  }

  /// The best texts for [typed], the best first; nothing that's far from it.
  List<Hit<int>> find(String typed, {int most = 200, bool Function(int)? where}) {
    final asked = _asked(typed);
    if (asked.isEmpty || length == 0) return const [];
    final open = typed.isNotEmpty && _sign(typed.codeUnitAt(typed.length - 1)) == 1;
    if (asked.length == 1 && smallWords.contains(asked.first) && _exactly(asked.first) > max(20, length * .08)) return const [];
    final got = _find(asked, open, most, where);
    if (got.any((h) => h.all)) return got;
    // Not in one text: in a few that follow each other? Then guess more, and
    // last of all take what's nearest, a few at most.
    if (_groups != null) {
      final near = _find(asked, open, most, where, spread: true);
      if (near.any((h) => h.all)) return near;
    }
    if (got.isNotEmpty) return got;
    final wide = _find(asked, open, most, where, wide: true);
    return wide.isNotEmpty ? wide : _find(asked, open, 6, where, wide: true, spread: _groups != null, loose: true);
  }

  List<Hit<int>> _find(List<String> asked, bool open, int most, bool Function(int)? where, {bool wide = false, bool spread = false, bool loose = false}) {
    final n = asked.length, small = [for (final w in asked) smallWords.contains(w)];
    // Of nothing but small words, all count.
    final only = small.every((x) => x);
    if (only) small.fillRange(0, n, false);
    final means = [for (var i = 0; i < n; i++) small[i] ? <int, double>{?_ids[asked[i]]: 1} : _means(asked[i], open: open && i == n - 1, wide: wide)];
    final worth = Float64List(n), cover = Float64List(length), best = Float64List(length), touched = <int>[], every = <int>{}, held = Uint8List(length);
    final done = <String>{}, groups = spread ? _groups : null, own = groups == null ? null : Float64List(length), lent = groups == null ? null : Float64List(length);
    var total = 0.0, asks = 0;
    for (var i = 0; i < n; i++) {
      if (small[i] || !done.add(stem(asked[i]))) continue;
      asks++;
      touched.clear();
      for (final MapEntry(key: id, value: sure) in means[i].entries) {
        for (var k = _at[id]; k < _at[id + 1]; k++) {
          final d = _in[k];
          if (best[d] == 0) touched.add(d);
          if (sure > best[d]) best[d] = sure;
        }
      }
      final here = touched.length;
      if (groups != null) {
        for (var t = 0; t < here; t++) {
          final d = touched[t], sure = best[d];
          own![d] += sure;
          for (var by = 1; by < 4; by++) {
            for (final o in [d - by, d + by]) {
              if (o < 0 || o >= length || groups[o] != groups[d]) continue;
              final less = sure * (.8 - .1 * by);
              if (less > lent![o]) {
                if (lent[o] == 0 && best[o] == 0) touched.add(o);
                lent[o] = less;
              }
            }
          }
        }
      }
      // How telling it is. One that's nowhere still counts as asked for.
      final many = here == 0 ? 1 : here;
      worth[i] = log(1 + (length - many + .5) / (many + .5)) * (touched.isEmpty ? .7 : 1) + .05;
      total += worth[i];
      for (final d in touched) {
        cover[d] += worth[i] * max(best[d], lent?[d] ?? 0);
        lent?[d] = 0;
        held[d]++;
        best[d] = 0;
        every.add(d);
      }
    }
    if (every.isEmpty) return const [];
    // With part of the words only what has the telling ones will do; of a long,
    // vague question less has to fit.
    final least = loose ? (asks < 3 ? .5 : .34) : asks < 3 ? .75 : asks < 5 ? .6 : asks < 8 ? .48 : .4;
    final by = <int, List<(int, double)>>{};
    for (var i = 0; i < n; i++) {
      for (final e in means[i].entries) {
        (by[e.key] ??= []).add((i, e.value));
      }
    }
    final all = <(double, int, bool)>[];
    var whole = 0, top = 0.0;
    final count = Float64List(n), run = Int32List(n), was = Int32List(n), seenAt = Int32List(n);
    for (final d in every) {
      final full = held[d] == asks, c = cover[d] / total;
      if (!full && c < least || own != null && own[d] == 0 || where != null && !where(d)) continue;
      count.fillRange(0, n, 0);
      run.fillRange(0, n, 0);
      seenAt.fillRange(0, n, -1);
      var longest = 0, near = 1 << 20, kinds = 0;
      final from = _starts[d], to = _starts[d + 1];
      for (var p = from; p < to; p++) {
        final hits = by[_tokens[p]];
        if (hits == null) {
          run.fillRange(0, n, 0);
          continue;
        }
        was.setAll(0, run);
        run.fillRange(0, n, 0);
        for (final (i, sure) in hits) {
          count[i] += sure * _fields[p] / 20;
          run[i] = (i > 0 && p > from && _fields[p - 1] == _fields[p] ? was[i - 1] : 0) + 1;
          if (run[i] > longest) longest = run[i];
          if (small[i]) continue;
          if (seenAt[i] < 0) {
            kinds++;
            near = 1 << 20;
          }
          seenAt[i] = p;
        }
        if (kinds > 1) {
          var first = p;
          for (var i = 0; i < n; i++) {
            if (!small[i] && seenAt[i] >= 0) first = min(first, seenAt[i]);
          }
          near = min(near, p - first + 1);
        }
      }
      var score = 0.0;
      final long = .55 + .45 * (to - from) / _usual;
      for (var i = 0; i < n; i++) {
        if (worth[i] > 0 && count[i] > 0) score += worth[i] * count[i] * 2.2 / (count[i] + 1.2 * long);
      }
      score *= c * sqrt(c);
      if (kinds > 1) score *= 1 + .6 * kinds / max(kinds, near);
      if (n > 1) score *= 1 + .8 * (longest - 1) / (n - 1) + (longest == n ? .6 : 0);
      if (only && n > 1 && longest < n) continue;
      var little = 0, has = 0;
      for (var i = 0; i < n; i++) {
        if (!small[i]) continue;
        little++;
        if (count[i] > 0) has++;
      }
      if (little > 0) score *= 1 + .35 * has / n;
      if (longest == n && n > 2 && _starts[d] < to && by[_tokens[from]]?.any((h) => h.$1 == 0) == true) score *= 1.15;
      if (full) whole++;
      top = max(top, score);
      all.add((score, d, full));
    }
    all.sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : a.$2.compareTo(b.$2));
    final out = <Hit<int>>[], taken = <int>{};
    for (final (score, d, full) in all) {
      if (score < top * (loose ? .7 : full ? .3 : .5) || !full && whole > 7) continue;
      // Of a few that follow each other, the one that says most of it.
      if (groups != null && !taken.add(d) || groups != null && [for (var by = 1; by < 5; by++) ...[d - by, d + by]].any((o) => o >= 0 && o < length && groups[o] == groups[d] && taken.contains(o))) continue;
      final words = <String>{for (var p = _starts[d]; p < _starts[d + 1]; p++) if (by[_tokens[p]]?.any((h) => !small[h.$1]) ?? false) vocabulary[_tokens[p]]};
      out.add(Hit(d, score, words, all: full));
      if (out.length == most) break;
    }
    return out;
  }
}

/// A list of things that can be searched by what they say.
class Index<T> {
  Index(this.items, List<(String, double)> Function(T) says, {int Function(T)? group}) : pile = Pile(items.map(says), groups: group == null ? null : [for (final t in items) group(t)]);
  Index.of(this.items, this.pile);

  /// The same, made on another thread if it's much.
  static Future<Index<T>> made<T>(List<T> items, List<(String, double)> Function(T) says, {int Function(T)? group}) async {
    final all = [for (final t in items) says(t)], groups = group == null ? null : [for (final t in items) group(t)];
    return Index.of(items, _much(all) ? await _beside(all, groups) : Pile(all, groups: groups));
  }

  static bool _much(List<List<(String, double)>> all) => all.fold(0, (n, x) => n + x.fold(0, (m, y) => m + y.$1.length)) > 60000;
  static Future<Pile> _beside(List<List<(String, double)>> all, List<int>? groups) => Isolate.run(() => Pile(all, groups: groups));
  final List<T> items;
  final Pile pile;
  List<Hit<T>> find(String typed, {int most = 200, bool Function(T)? where}) =>
      [for (final h in pile.find(typed, most: most, where: where == null ? null : (i) => where(items[i]))) Hit(items[h.item], h.score, h.words, all: h.all)];
}

/// The part of [text] where the words that were found stand, for a line or two.
String glimpse(String text, Set<String> words, {int length = 150}) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (flat.length <= length) return flat;
  final at = [for (final w in wordsIn(flat)) if (words.contains(w.word)) w.start];
  if (at.isEmpty || at.first < length * .6) return flat;
  // Where most of them are together.
  var from = at.first, most = 0;
  for (final a in at) {
    final n = at.where((b) => b >= a && b < a + length * .8).length;
    if (n > most) {
      from = a;
      most = n;
    }
  }
  final cut = flat.lastIndexOf(' ', max(0, from - 30));
  return cut < 1 ? flat : '…${flat.substring(cut + 1)}';
}

// Scriptures

/// A scripture that was typed, however it's written. Without [verse] it's the
/// chapter.
typedef Aim = ({int book, int chapter, int? verse, int? to});

const _notBooks = {'january', 'february', 'march', 'april', 'may', 'june', 'july', 'august', 'september', 'october', 'november', 'december', 'page', 'pages', 'part', 'paragraph', 'lesson', 'chapter', 'song', 'study', 'week', 'year', 'watchtower', 'awake'};

/// The book that's meant, also with a slip in it: "Phillipians", "Isiah".
int? bookMeant(String typed) {
  var s = typed.toLowerCase().trim().replaceAllMapped(RegExp(r'^(first|1st|i|second|2nd|ii|third|3rd|iii)\s+(?=[a-z])'), (m) => '${const {'first': 1, '1st': 1, 'i': 1, 'second': 2, '2nd': 2, 'ii': 2}[m[1]] ?? 3}');
  s = s.replaceAll(RegExp(r"[^a-z0-9]"), '').replaceFirst(RegExp('^(?:the)?(?:bookof|gospelof|lettertothe)'), '');
  if (s.isEmpty) return null;
  if (bookNamed(s) case final b? when s.length > 1) return b;
  if (s.length < 4 || _notBooks.contains(s)) return null;
  int? best;
  var least = 9.0;
  for (final MapEntry(key: name, value: b) in bookNames.entries) {
    if (name.length < 4 || RegExp(r'^\d').hasMatch(name) != RegExp(r'^\d').hasMatch(s) || name[0] != s[0] && !RegExp('[a-z]').hasMatch(name[0])) continue;
    final most = _allowed(s), n = slips(s, name, most);
    if (n > most) continue;
    final cost = n - (sound(name) == sound(s) ? .7 : 0.0) + (name[0] == s[0] ? 0.0 : .8);
    if (cost < least) {
      best = b;
      least = cost;
    }
  }
  return least < 2.6 ? best : null;
}

/// All of [typed] as a scripture: "jhon 3 16", "1st cor 13", "ps 8318", "3:16
/// john". Null if it's anything else. [last]: how many verses a chapter has.
Aim? spotIn(String typed, {int? Function(int book, int chapter)? last}) {
  final s = typed.toLowerCase().replaceAll(RegExp('[–—]'), '-').replaceAll(RegExp(r'\b(?:chapter|chap|ch|verses?|vs?|vv)\b\.?'), ' ').replaceAllMapped(RegExp(r'(\d)\s*(?:to|through|until|till)\s*(?=\d)'), (m) => '${m[1]}-').trim();
  final m = RegExp(r"^((?:[123]\s*)?[a-z][a-z .']*?)[\s.,:]*(\d{1,6})(?:[\s:.,;-]+(\d{1,3})(?:\s*[-,]\s*(\d{1,3}))?)?$").firstMatch(s) ?? RegExp(r"^((?:1st|2nd|3rd)\s+[a-z]+)[\s.,:]*(\d{1,6})(?:[\s:.,;-]+(\d{1,3})(?:\s*[-,]\s*(\d{1,3}))?)?$").firstMatch(s);
  String? name = m?[1], a = m?[2], b = m?[3], c = m?[4];
  if (m == null) {
    final r = RegExp(r"^(\d{1,3})(?:[\s:.,]+(\d{1,3})(?:\s*-\s*(\d{1,3}))?)?\s+(?:of\s+|in\s+)?([a-z][a-z .']*)$").firstMatch(s);
    if (r == null) return null;
    (name, a, b, c) = (r[4], r[1], r[2], r[3]);
    // "1 john" is a book, not a place in John.
    if (b == null) return null;
  }
  final book = bookMeant(name!);
  if (book == null) return null;
  final chapters = books[book - 1].chapters;
  int most(int chapter) => last?.call(book, chapter) ?? 176;
  bool fits(int chapter, int? verse) => chapter > 0 && chapter <= chapters && (verse == null || verse > 0 && verse <= most(chapter));
  var chapter = int.parse(a!), verse = b == null ? null : int.parse(b);
  // Jude 5 is a verse; 8318 is 83:18, and 316 of John 3:16.
  if (verse == null && chapters == 1 && chapter > 1) (chapter, verse) = (1, chapter);
  if (verse == null && !fits(chapter, null)) {
    for (var cut = a.length - 1; cut > 0; cut--) {
      final x = int.parse(a.substring(0, cut)), y = int.parse(a.substring(cut));
      if (a[cut] != '0' && fits(x, y)) {
        (chapter, verse) = (x, y);
        break;
      }
    }
  }
  if (!fits(chapter, verse)) return null;
  final to = c == null || verse == null ? null : int.parse(c);
  return (book: book, chapter: chapter, verse: verse, to: to != null && to > verse! && to <= most(chapter) ? to : null);
}

/// "Romans 12", "Romans 12:2", "Romans 12:2-5".
String spotName(Aim s) => '${books[s.book - 1].name} ${s.chapter}${s.verse == null ? '' : ':${s.verse}'}${s.to == null ? '' : '-${s.to}'}';
