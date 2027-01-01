import 'dart:math';

import 'vault/change.dart' show Record;

/// What one voice said in one go: each word, and when it began, in hundredths
/// of a second from the start of the recording.
class Turn {
  const Turn(this.who, this.words, this.at);
  final int who;
  final List<String> words;
  final List<int> at;
  String get text => words.join(' ');
}

/// What's said in a recording, word by word. It's kept in the
/// recording's own record (fields `said …` and `voice …`).
class Said {
  const Said(this.turns, [this.names = const {}]);
  static const empty = Said([]);
  final List<Turn> turns;

  /// What the voices are called, for those that were given a name.
  final Map<int, String> names;
  bool get isEmpty => turns.isEmpty;

  /// Each turn is a field by itself, named after when it begins: changing a
  /// word then sends that paragraph and not the whole hour.
  static Said? of(Record? r, {bool all = false}) {
    if (r == null || r.gone && !all) return null;
    final turns = <Turn>[], names = <int, String>{};
    for (final f in r.names) {
      switch (r[f]) {
        case final String s when f.startsWith('voice '):
          names[int.tryParse(f.substring(6)) ?? 0] = s;
        case [final int who, final String text, final String starts] when f.startsWith('said '):
          final words = text.split(' '), at = <int>[];
          var now = 0;
          for (final d in starts.split(' ')) {
            at.add(now += int.tryParse(d, radix: 36) ?? 0);
          }
          if (words.length == at.length) turns.add(Turn(who, words, at));
      }
    }
    return Said(turns..sort((a, b) => a.at.first.compareTo(b.at.first)), names);
  }

  Map<String, Object?> get _fields => {
        for (final t in turns)
          'said ${t.at.first.toRadixString(36)}': [t.who, t.text, [for (var i = 0; i < t.at.length; i++) (i == 0 ? t.at[0] : t.at[i] - t.at[i - 1]).toRadixString(36)].join(' ')],
        for (final e in names.entries) 'voice ${e.key}': e.value,
      };

  /// What has to be kept, after [was].
  Map<String, Object?> since([Said was = empty]) {
    final now = _fields, had = was._fields;
    return {
      for (final e in now.entries) if ('${had[e.key]}' != '${e.value}') e.key: e.value,
      for (final k in had.keys) if (!now.containsKey(k)) k: null,
    };
  }

  Set<int> get voices => {for (final t in turns) t.who};
  String nameOf(int who) => names[who] ?? 'Voice ${voices.toList().indexOf(who) + 1}';

  /// What was said next goes with what the same voice said before, until
  /// that's a paragraph's worth.
  Said and(List<Turn> more) {
    final all = [...turns];
    for (final m in more) {
      final last = all.lastOrNull;
      if (last == null || last.who != m.who || _full(last, m.at.first)) {
        all.add(m);
      } else {
        all.last = Turn(last.who, [...last.words, ...m.words], [...last.at, ...m.at]);
      }
    }
    return Said(all, names);
  }

  static bool _full(Turn t, int next) {
    final ends = RegExp(r'''[.?!]["'”’)]*$''').hasMatch(t.words.last), rest = next - t.at.last;
    return t.words.length > 140 || ends && (t.words.length > 55 || t.words.length > 20 && rest > 180);
  }

  /// The word that's said at [d]: its turn and its place in it.
  (int, int)? at(Duration d) {
    final now = d.inMilliseconds ~/ 10 + 5;
    final t = _last(turns.length, (i) => turns[i].at.first <= now);
    return t < 0 ? null : (t, _last(turns[t].at.length, (i) => turns[t].at[i] <= now));
  }

  /// The last of [n] for which [is_] still holds, or -1.
  static int _last(int n, bool Function(int) is_) {
    var a = -1, z = n;
    while (z - a > 1) {
      final m = (a + z) ~/ 2;
      is_(m) ? a = m : z = m;
    }
    return a;
  }

  Duration when((int, int) w) => Duration(milliseconds: turns[w.$1].at[w.$2] * 10);

  /// Where nobody says anything for more than a second and a half.
  List<(Duration, Duration)> get gaps {
    final out = <(Duration, Duration)>[], all = [for (final t in turns) ...t.at];
    var last = 0;
    for (final a in all) {
      if (a - last > 230) out.add((Duration(milliseconds: (last + (last == 0 ? 0 : 80)) * 10), Duration(milliseconds: (a - 30) * 10)));
      last = a;
    }
    return out;
  }

  static final _not = RegExp(r"[^\p{L}\p{N}]", unicode: true);
  static String bare(String s) => s.toLowerCase().replaceAll(_not, '');

  /// Every place [q] is said: its first word, and how many. The last word may
  /// still be being written. A voice's name finds where it begins to speak.
  List<((int, int), int)> find(String q) {
    final want = [for (final w in q.split(RegExp(r'\s+'))) if (bare(w).isNotEmpty) bare(w)], out = <((int, int), int)>[];
    if (want.isEmpty) return out;
    final called = voices.length < 2 ? const <int>{} : {for (final v in voices) if (bare(nameOf(v)).startsWith(want.join())) v};
    for (final (i, t) in turns.indexed) {
      if (called.contains(t.who) && (i == 0 || turns[i - 1].who != t.who)) out.add(((i, 0), 0));
      final b = [for (final w in t.words) bare(w)];
      for (var k = 0; k + want.length <= b.length; k++) {
        var ok = b[k + want.length - 1].startsWith(want.last);
        for (var j = 0; ok && j < want.length - 1; j++) {
          ok = b[k + j] == want[j];
        }
        if (ok) out.add(((i, k), want.length));
      }
    }
    return out;
  }

  Said _with(int i, List<Turn> put) => Said([...turns.take(i), ...put, ...turns.skip(i + 1)], names);

  /// Other words in place of [n] from there; none takes them out.
  Said write((int, int) from, int n, String words) {
    final (i, k) = from;
    final t = turns[i], put = words.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final a = t.at[k], z = k + n < t.at.length ? t.at[k + n] : t.at[k + n - 1] + 20;
    final w = [...t.words.take(k), ...put, ...t.words.skip(k + n)], at = [...t.at.take(k), for (var j = 0; j < put.length; j++) a + (z - a) * j ~/ put.length, ...t.at.skip(k + n)];
    return _with(i, [if (w.isNotEmpty) Turn(t.who, w, at)]);
  }

  /// A new paragraph from that word on.
  Said split((int, int) from) {
    final (i, k) = from;
    final t = turns[i];
    return k == 0 ? this : _with(i, [Turn(t.who, t.words.sublist(0, k), t.at.sublist(0, k)), Turn(t.who, t.words.sublist(k), t.at.sublist(k))]);
  }

  /// That paragraph, or with [all] everything of its voice, is somebody else's.
  Said belongs(int i, int who, {bool all = false}) => Said([for (final (k, t) in turns.indexed) k == i || all && t.who == turns[i].who ? Turn(who, t.words, t.at) : t], names);
  Said called(int who, String name) => Said(turns, {for (final e in names.entries) if (e.key != who) e.key: e.value, if (name.trim().isNotEmpty) who: name.trim()});
  int get newVoice => voices.fold(-1, max) + 1;

  /// Without everything outside [keep], and as if it had never been there.
  Said cut(List<(Duration, Duration)> keep) {
    final out = <Turn>[];
    var gone = 0, had = 0;
    for (final (from, to) in keep) {
      final a = from.inMilliseconds ~/ 10, z = to.inMilliseconds ~/ 10;
      gone = a - had;
      had += z - a;
      for (final t in turns) {
        final ks = [for (var k = 0; k < t.at.length; k++) if (t.at[k] >= a && t.at[k] < z) k];
        if (ks.isNotEmpty) out.add(Turn(t.who, [for (final k in ks) t.words[k]], [for (final k in ks) t.at[k] - gone]));
      }
    }
    return Said(out, names);
  }

  /// To share, print or put in a study.
  String text({bool times = false}) {
    String clock(int at) => '${at ~/ 6000}:${(at ~/ 100 % 60).toString().padLeft(2, '0')}';
    final many = voices.length > 1;
    return [
      for (final (i, t) in turns.indexed)
        [
          if (times || many && (i == 0 || turns[i - 1].who != t.who)) [if (many) nameOf(t.who), if (times) clock(t.at.first)].join('  '),
          t.text,
        ].join('\n'),
    ].join('\n\n');
  }

  /// A name for the recording, out of what's said most and isn't said anyway.
  String? get title {
    final many = <String, int>{}, as_ = <String, String>{};
    for (final t in turns) {
      for (final (i, w) in t.words.indexed) {
        final b = bare(w);
        if (b.length < 4 || _plain.contains(b)) continue;
        many[b] = (many[b] ?? 0) + 1;
        // A name keeps its capital; the start of a sentence isn't one.
        if (i > 0 && !RegExp(r'[.?!]$').hasMatch(t.words[i - 1])) as_[b] = w.replaceAll(RegExp(r"^[^\p{L}\p{N}]+|('s|’s)?[^\p{L}\p{N}]+$", unicode: true), '');
      }
    }
    if (turns.fold(0, (a, t) => a + t.words.length) < 25) return null;
    bool named(String b) => as_[b] != null && as_[b] != as_[b]!.toLowerCase();
    final top = [for (final e in many.entries) MapEntry(e.key, e.value * (named(e.key) ? 2 : 1))]..sort((a, b) => b.value.compareTo(a.value));
    final best = [for (final e in top.take(3)) if (e.value > 2 || e.value * 2 >= top.first.value && e.value > 1) as_[e.key] ?? e.key];
    if (best.isEmpty) return null;
    final s = best.join(', ');
    return s[0].toUpperCase() + s.substring(1);
  }

  static final _plain = {
    ...'morning evening afternoon everyone everybody somebody nobody brother brothers sister sisters friends about above after again against also although always among another anything around away back because been before being below between both came cannot come comes could does doing done down during each either even ever every everything first from give given goes going gone good great have having hear here herself himself how however into isnt itself just keep kind know known last less like little long look made make makes many maybe mean means might more most much must myself need never next nothing now often once only other others ought ourselves over part people perhaps person please quite rather really right said same says see seem seen shall should since some someone something sometimes still such sure take taken tell than thank thats that their them themselves then there therefore these they thing things think this those though thought three through time times today together told took toward under until upon used very want wants well went were what whatever when where whether which while whole whom whose will with within without would year years yeah your yours yourself youre dont didnt doesnt lets theres were weve well theyre okay unto thou thee thine shall shalt hath saith ye also jehovah scripture verse chapter paragraph bible'.split(' '),
  };
}
