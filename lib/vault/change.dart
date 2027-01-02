import 'dart:convert';
import 'dart:isolate';

import 'package:cryptography/dart.dart';

/// Everything Ark holds is a list of changes, and nothing else is ever
/// stored or sent. Each says who made it, their how-manieth it is, and what
/// that device had seen by then. From that alone every device works out the
/// same result, in any order of arrival, with no server deciding anything.
class Change {
  const Change({required this.device, required this.seq, required this.at, required this.kind, required this.id, required this.fields, this.seen = const {}, this.primary = false});

  /// The writer. A JW Library that hands in backups writes as `<ark>.<name>`.
  final String device;

  /// 1, 2, 3… for each writer, never skipping.
  final int seq;

  /// Clock time, in ms. Only breaks ties; never decides what came first.
  final int at;
  final String kind, id;

  /// Only what changed. `gone: true` is a deletion.
  final Map<String, Object?> fields;

  /// How many changes of every other writer this one builds on.
  final Map<String, int> seen;

  /// Made on the primary device (see [Rule.primary]).
  final bool primary;

  String get key => '$kind/$id';

  /// This one was made knowing [o], so it replaces it.
  bool covers(Change o) => device == o.device ? seq >= o.seq : (seen[o.device] ?? 0) >= o.seq;

  Map<String, Object?> toJson() => {'d': device, 's': seq, 't': at, 'k': kind, 'i': id, 'f': fields, if (seen.isNotEmpty) 'v': seen, if (primary) 'p': 1};

  factory Change.fromJson(Map<String, Object?> j) => Change(
        device: j['d']! as String,
        seq: j['s']! as int,
        at: j['t']! as int,
        kind: j['k']! as String,
        id: j['i']! as String,
        fields: j['f']! as Map<String, Object?>,
        seen: {for (final e in ((j['v'] ?? const <String, Object?>{}) as Map).entries) e.key as String: e.value as int},
        primary: j['p'] == 1,
      );
}

/// What happens when two devices change the same thing without knowing of
/// each other.
enum Rule {
  /// Both are kept and Luca picks.
  ask,

  /// The later one wins (settings; a tag put on or taken off).
  latest,

  /// Only the primary device's changes count; others wait as suggestions.
  primary,
}

const _rules = {
  'setting': Rule.latest, 'tagged': Rule.latest, 'place': Rule.latest, 'folder': Rule.latest, 'audio': Rule.latest, 'picture': Rule.latest, //
  'list': Rule.latest, 'listed': Rule.latest, 'media': Rule.latest, //
  'bookmark': Rule.primary, 'favourite': Rule.primary, 'tagOrder': Rule.primary, 'playlist': Rule.primary,
};

/// Details nobody should be asked about: the later one is simply taken.
/// Formatting never argues: it's carried over to whichever words win (rich.dart).
const _quiet = {'created', 'modified', 'style', 'version', 'rich', 'before', 'tint', 'moved', 'resized', 'count', 'clock', 'section', 'sticky', 'under', 'twin'};

/// Where a note belongs isn't argued about either; its highlight stays put.
bool _calm(String kind, String field) => _quiet.contains(field) || kind == 'note' && const {'mark', 'place', 'block'}.contains(field) || kind == 'answer' && field == 'place';

/// Every kind with a rule of its own. Changing one of them is a change to how
/// Ark keeps things (test/vault/versions_test.dart).
Map<String, Rule> get rules => _rules;

Rule ruleFor(String kind) => _rules[kind] ?? Rule.ask;

/// The same text for the same value, whatever order its keys came in.
String canonical(Object? v) => switch (v) {
      Map() => '{${(v.keys.cast<String>().toList()..sort()).map((k) => '${jsonEncode(k)}:${canonical(v[k])}').join(',')}}',
      List() => '[${v.map(canonical).join(',')}]',
      _ => jsonEncode(v),
    };

typedef Held = ({Object? value, Change from});

/// One question for Luca: [field] was set to each of [choices] on devices
/// that hadn't heard from each other. For `gone` it is delete or keep.
class Conflict {
  const Conflict(this.record, this.field, this.choices);
  final Record record;
  final String field;
  final List<Held> choices;
}

/// One note, highlight, tag… as all the changes so far leave it.
class Record {
  Record(this.kind, this.id);
  final String kind, id;
  String get key => '$kind/$id';
  final _fields = <String, List<Held>>{};

  /// Changes another device made to something only the primary decides.
  final suggestions = <Change>[];

  /// Everyone who wrote to this, and when first.
  final writers = <String, int>{};

  Rule get rule => ruleFor(kind);
  Iterable<String> get names => _fields.keys.where((f) => f != 'gone');

  // Worked out once, until something changes: there are thousands of these,
  // and every tap asks.
  List<Conflict>? _conflicts;
  bool? _gone;

  /// Goes up with every change to this.
  int turn = 0;

  /// Every change to this, also those replaced since.
  final _past = <Change>[];

  void take(Change c) {
    _conflicts = _gone = null;
    _real0.clear();
    _past.add(c);
    turn++;
    writers.putIfAbsent(c.device, () => c.at);
    if (rule == Rule.primary) {
      if (!c.primary) return suggestions.add(c);
      suggestions.removeWhere(c.covers);
    }
    for (final f in c.fields.entries) {
      (_fields[f.key] ??= [])
        ..removeWhere((h) => c.covers(h.from))
        ..add((value: f.value, from: c));
    }
  }

  /// The value to show. While a conflict is open that's the later one.
  Object? operator [](String field) => kind == 'note' && (field == 'block' || field == 'mark') ? _along(field) : _shown(field)?.value;

  /// Of those that compete, the one that was said last. Saying again what
  /// another device had said isn't news: it counts from the first time.
  Held? _shown(String field) {
    final all = _real(field);
    if (all == null || all.length < 2 || rule != Rule.ask) return _latest(all);
    int first(Held h) => _past.fold(h.from.at, (t, c) => c.at < t && c.fields.containsKey(field) && _word(c, field) == _word(h.from, field) ? c.at : t);
    final at = {for (final h in all) h: first(h)};
    return all.reduce((a, b) => (at[a]!, a.from.device).compareTo((at[b]!, b.from.device)) >= 0 ? a : b);
  }

  /// Where a note is, is one thing: its verse and its highlight go with the
  /// place, or two devices that moved it would leave it on the verse of the
  /// one in the chapter of the other.
  Object? _along(String field) {
    final all = _fields[field], at = _shown('place')?.from;
    if (at != null && all != null && all.length + _fields['place']!.length > 2) {
      for (final h in all) {
        if (identical(h.from, at)) return h.value;
      }
      if (!at.fields.containsKey(field) && at.fields.containsKey('created')) {
        final here = [for (final h in all) if (!h.from.fields.containsKey('place') || canonical(h.from.fields['place']) == canonical(at.fields['place'])) h];
        return _latest(here)?.value;
      }
    }
    return _shown(field)?.value;
  }

  /// Whether it was put where it is now in Ark, and not by a JW Library.
  bool get placedInArk => this['moved'] == true || !(_shown('place')?.from.device.contains('.') ?? true);

  /// Whether its words were set in Ark, and not by a JW Library.
  bool get cutInArk => this['resized'] == true || !(_shown('words')?.from.device.contains('.') ?? true);

  /// All that was said of [field] by changes that hadn't heard of each other.
  List<Held> apart(String field) => [...?_fields[field]];

  /// Whether [field] ever was [value].
  bool had(String field, Object? value) => _past.any((c) => c.fields.containsKey(field) && canonical(c.fields[field]) == canonical(value));

  /// Everything that whoever wrote [c] had known [field] to be. What the same
  /// device wrote before counts only if it was built on nothing [c] hadn't
  /// heard of: a page that was open all along didn't see what came in under it.
  Iterable<Object?> knownTo(Change c, String field) => [for (final o in _past) if (!identical(o, c) && o.fields.containsKey(field) && c.covers(o) && _sawAll(c, o)) o.fields[field]];
  static bool _sawAll(Change c, Change o) => o.seen.entries.every((s) => s.key == c.device || (c.seen[s.key] ?? 0) >= s.value);

  /// What the writer of [c] had put down with something from elsewhere in it,
  /// that [c] then wrote over without having seen that.
  List<Held> under(Change c, String field) => [for (final o in _past) if (o.device == c.device && o.seq < c.seq && o.fields.containsKey(field) && !_sawAll(c, o)) (value: o.fields[field], from: o)];

  /// The change that set what [field] shows now.
  Change? whoSet(String field) => _shown(field)?.from;

  /// What a change says of [field], to tell if it was known before.
  String _word(Change c, String field) => canonical(kind == 'note' && field == 'place' ? [c.fields['place'], c.fields['block']] : c.fields[field]);

  /// Whether [value] is one that still stands for [field].
  bool stands(String field, Object? value) => _fields[field]?.any((h) => canonical(h.value) == canonical(value)) ?? false;

  /// What really competes for [field]. What was known and replaced gives way
  /// to what replaced it, nothing gives way to something, and words give way to
  /// a version that has all of them and more.
  List<Held>? _real(String field) {
    final held = _fields[field];
    if (held == null || held.length < 2 || rule != Rule.ask || field == 'gone') return held;
    return _real0[field] ??= _competing(field, held);
  }

  final _real0 = <String, List<Held>>{};

  List<Held> _competing(String field, List<Held> held) {
    final all = _unreplaced(field, held);
    final some = all.where((h) => h.value != null && h.value != 0 && !(h.value is String && (h.value! as String).trim().isEmpty)).toList();
    if (some.isEmpty) return all;
    if (field != 'text' && field != 'title') return some;
    String plain(Held h) => '${h.value}'.replaceAll(RegExp(r'\s+'), ' ').trim();
    final fullest = some.reduce((a, b) => plain(b).length > plain(a).length ? b : a), words = plain(fullest);
    return some.every((h) => words.contains(plain(h))) ? some.where((h) => plain(h) == words).toList() : some;
  }

  /// Without those that say what another one knew and replaced. The same JW
  /// Library may hand a backup to two Arks, and two may start from one
  /// backup: then old words are said once more, but nobody wrote them anew.
  List<Held> _unreplaced(String field, List<Held> held) {
    final said = [for (final h in held) _word(h.from, field)];
    if (said.toSet().length < 2) return held;
    final over = [
      for (final h in held) {for (final c in _past) if (c.fields.containsKey(field) && !identical(c, h.from) && h.from.covers(c)) _word(c, field)},
    ];
    final left = [
      for (final (i, h) in held.indexed)
        if (![for (var j = 0; j < held.length; j++) said[j] != said[i] && over[j].contains(said[i]) && !over[i].contains(said[j])].contains(true)) h,
    ];
    // Taken away there, and written otherwise here: what was taken away isn't
    // one of the choices any more.
    final away = [for (final d in _fields['gone'] ?? const <Held>[]) if (d.value == true) d.from];
    final rest = [for (final h in left) if (!away.any((d) => d.covers(h.from))) h];
    return rest.isNotEmpty ? rest : left.isNotEmpty ? left : held;
  }

  /// What goes along when Luca keeps something that was deleted elsewhere:
  /// the words that stand now, so older ones don't come up again.
  Map<String, Object?> get kept => {
        for (final f in names)
          if (!_calm(kind, f) && _fields[f]!.length > 1)
            if (_real(f)! case final left when left.length < _fields[f]!.length && {for (final h in left) canonical(h.value)}.length == 1) f: left.first.value,
      };

  static Held? _latest(List<Held>? all) => all == null || all.isEmpty
      ? null
      : all.reduce((a, b) => (a.from.at, a.from.device).compareTo((b.from.at, b.from.device)) >= 0 ? a : b);

  /// Deleted, and nobody disagrees. Something still in question stays in sight.
  bool get gone => _gone ??= this['gone'] == true && (rule != Rule.ask || _overDeletion.isEmpty);

  /// Deleted somewhere and written in elsewhere: Luca hasn't said yet.
  bool get inQuestion => this['gone'] == true && !gone;

  /// When it was deleted.
  int? get goneAt => _latest(_fields['gone'])?.from.at;

  /// Edits made without knowing of the deletion. A device that merely still
  /// has the old, unchanged thing is no disagreement: deleted stays deleted.
  List<Held> get _overDeletion {
    final g = _fields['gone'] ?? const [];
    final deletions = g.where((h) => h.value == true).toList();
    if (deletions.isEmpty) return const [];
    return [
      ...g.where((h) => h.value != true),
      for (final f in names)
        if (!_calm(kind, f)) for (final h in _fields[f]!)
          if (deletions.every((d) => !d.from.covers(h.from) && !h.from.covers(d.from)) &&
              !_past.any((old) => old.fields.containsKey(f) && canonical(old.fields[f]) == canonical(h.value) && deletions.any((d) => d.from.covers(old))))
            h,
    ];
  }

  List<Conflict> get conflicts => _conflicts ??= _apart();
  List<Conflict> _apart() {
    if (rule != Rule.ask) return const [];
    final edits = _overDeletion;
    if (edits.isNotEmpty) return [Conflict(this, 'gone', [_fields['gone']!.firstWhere((h) => h.value == true), ...edits])];
    if (gone) return const [];
    return [
      for (final f in names)
        if (!_calm(kind, f))
          if (_real(f)! case final all when all.map((h) => canonical(h.value)).toSet().length > 1) Conflict(this, f, all),
    ];
  }

  /// What brings each field of this back to how [then] had it; empty if it's the
  /// same. Null for [then]: it wasn't there yet.
  Map<String, Object?> back(Record? then) {
    final had = then == null || then.gone ? null : then;
    if (had == null) return gone ? const {} : {'gone': true};
    return {
      if (gone) 'gone': false,
      for (final f in {...names, ...had.names})
        if (!const {'modified', 'created', 'before'}.contains(f) && canonical(this[f]) != canonical(had[f])) f: had[f],
    };
  }

  Map<String, Object?> get values => {
        for (final f in names)
          if (this[f] != null) f: this[f],
      };

  String get _state {
    String held(List<Held> all) => (all.map((h) => '${h.from.device}:${h.from.seq}=${canonical(h.value)}').toList()..sort()).join('|');
    return '$kind/$id ${(_fields.keys.toList()..sort()).map((f) => '$f:${held(_fields[f]!)}').join(';')} '
        '${(suggestions.map((c) => '${c.device}:${c.seq}').toList()..sort()).join(',')}';
  }
}

extension on (int, String) {
  int compareTo((int, String) o) => $1 != o.$1 ? $1.compareTo(o.$1) : $2.compareTo(o.$2);
}

/// All records, built from changes.
class Records {
  final _records = <String, Record>{}, _kinds = <String, List<Record>>{};
  final _history = <String, List<Change>>{}; // each writer's, in order

  // A new one for a kind whenever something of it changes, so what's worked
  // out from thousands of highlights stays while one note is written.
  final _stamps = <String, Object>{};
  Object? stamp(String kind) => _stamps[kind];
  final _waiting = <(String, int), Change>{};

  /// Two different changes under one number: a device was put back from a copy
  /// of its files and wrote on. Never settled quietly; see docs/SYNC.md.
  final clashes = <(Change, Change)>[];

  /// How many changes of each writer are in.
  Map<String, int> get seen => {for (final e in _history.entries) e.key: e.value.length};
  int count(String device) => _history[device]?.length ?? 0;

  /// Arrived, but something they build on hasn't.
  Iterable<Change> get waiting => _waiting.values;

  Iterable<Record> get all => _records.values;
  Iterable<Record> of(String kind) => (_kinds[kind] ?? const <Record>[]).where((r) => !r.gone);

  /// Those that are gone as well.
  Iterable<Record> everyone(String kind) => _kinds[kind] ?? const [];
  Record? operator [](String key) => _records[key];
  List<Conflict> get conflicts => [for (final r in all) ...r.conflicts];

  /// How it all looks once [edits] by [who] are in: only to show, while they're
  /// being written. Nothing here changes, and nothing of it is kept.
  Records soon(Iterable<({String kind, String id, Map<String, Object?> fields})> edits, String who, {required bool primary}) {
    final out = Records().._records.addAll(_records).._kinds.addAll(_kinds).._stamps.addAll(_stamps), now = seen, at = DateTime.now().millisecondsSinceEpoch, fresh = <String, Map<String, Record>>{};
    for (final (i, e) in edits.indexed) {
      final key = '${e.kind}/${e.id}', was = out._records[key];
      if (!(fresh[e.kind]?.containsKey(e.id) ?? false)) {
        final r = out._records[key] = Record(e.kind, e.id);
        if (was != null) {
          r
            .._fields.addAll({for (final f in was._fields.entries) f.key: [...f.value]})
            .._past.addAll(was._past)
            ..writers.addAll(was.writers)
            ..turn = was.turn;
        }
        (fresh[e.kind] ??= {})[e.id] = r;
      }
      out._stamps[e.kind] = Object();
      out._records[key]!.take(Change(device: who, seq: count(who) + i + 1, at: at, kind: e.kind, id: e.id, fields: e.fields, seen: {...now}..remove(who), primary: primary));
    }
    // Each list once, however many changed: a tag can be on hundreds.
    for (final MapEntry(key: kind, value: some) in fresh.entries) {
      out._kinds[kind] = [for (final x in out._kinds[kind] ?? const <Record>[]) if (!some.containsKey(x.id)) x, ...some.values];
    }
    return out;
  }

  /// Every change past [from], each after all it builds on.
  List<Change> since(Map<String, int> from) {
    final out = <Change>[], at = {for (final d in _history.keys) d: (from[d] ?? 0).clamp(0, count(d))};
    var moved = true;
    while (moved) {
      moved = false;
      for (final d in _history.keys) {
        while (at[d]! < count(d)) {
          final c = _history[d]![at[d]!];
          if (c.seen.entries.any((s) => (at[s.key] ?? 0) < s.value)) break;
          out.add(c);
          at[d] = at[d]! + 1;
          moved = true;
        }
      }
    }
    return out;
  }

  /// Everything as it was at [when], going by the clocks of the devices.
  /// A clock can have been wrong, so nothing counts as later than what the same
  /// device wrote after it: else all of that would be missing too.
  Records asOf(DateTime when) {
    final to = when.millisecondsSinceEpoch, upTo = <String, int>{}, next = <Change>[];
    void until(String device, int n) {
      final from = upTo[device] ?? 0;
      if (n <= from) return;
      upTo[device] = n;
      next.addAll(_history[device]!.sublist(from, n));
    }

    for (final MapEntry(key: device, value: all) in _history.entries) {
      until(device, (_steady(all).where((i) => all[i].at <= to).lastOrNull ?? -1) + 1);
    }
    // What these had seen was there too, whatever its clock said.
    final out = <Change>[];
    while (next.isNotEmpty) {
      final c = next.removeLast();
      out.add(c);
      for (final s in c.seen.entries) {
        if (_history.containsKey(s.key)) until(s.key, s.value);
      }
    }
    return Records()..add(out);
  }

  /// The places in [all] of the changes whose times go up together: the most
  /// there are. One made while the clock was wrong isn't among them.
  static List<int> _steady(List<Change> all) {
    final ends = <int>[], before = List.filled(all.length, -1);
    for (var i = 0; i < all.length; i++) {
      var a = 0, b = ends.length;
      while (a < b) {
        final m = (a + b) >> 1;
        all[ends[m]].at <= all[i].at ? a = m + 1 : b = m;
      }
      if (a > 0) before[i] = ends[a - 1];
      a == ends.length ? ends.add(i) : ends[a] = i;
    }
    final out = <int>[];
    for (var i = ends.lastOrNull ?? -1; i >= 0; i = before[i]) {
      out.add(i);
    }
    return out.reversed.toList();
  }

  Record _fresh(Change c) {
    final r = Record(c.kind, c.id);
    (_kinds[c.kind] ??= []).add(r);
    return r;
  }

  bool _ready(Change c) => c.seq == count(c.device) + 1 && c.seen.entries.every((s) => count(s.key) >= s.value);

  /// Takes changes in any order, any number of times. Returns the ones that
  /// took effect now, in the order they did.
  List<Change> add(Iterable<Change> changes) {
    for (final c in changes) {
      if (c.seq <= count(c.device)) {
        final had = _history[c.device]![c.seq - 1];
        if (canonical(had.toJson()) != canonical(c.toJson())) clashes.add((had, c));
      } else {
        _waiting[(c.device, c.seq)] = c;
      }
    }
    // Of each writer only the next one can be ready, so that's all that's
    // looked at: a device that joins has thousands waiting.
    final done = <Change>[], who = {for (final (d, _) in _waiting.keys) d}.toList()..sort();
    for (var moved = true; moved;) {
      moved = false;
      for (final d in who) {
        for (var c = _waiting[(d, count(d) + 1)]; c != null && _ready(c); c = _waiting[(d, count(d) + 1)]) {
          (_history[d] ??= []).add(c);
          (_records[c.key] ??= _fresh(c)).take(c);
          _stamps[c.kind] = Object();
          _waiting.remove((d, c.seq));
          done.add(c);
          moved = true;
        }
      }
    }
    return done;
  }

  /// Puts [c] where the writer's last change was: the same number, about the
  /// same thing, with all that one had. Only for one nobody else has seen.
  void retake(Change c) {
    final mine = _history[c.device]!, was = mine.last;
    if (was.seq != c.seq || was.key != c.key) throw StateError('Not the last one');
    mine.last = c;
    _stamps[c.kind] = Object();
    _records[c.key]!
      .._past.remove(was)
      ..take(c);
  }

  /// The same on two devices that hold the same.
  String get digest => _digest([for (final r in _records.values) r._state]);

  /// The same, but worked out beside the screen: it goes over everything
  /// there is. It says what was seen by then, as things can change meanwhile.
  Future<({Map<String, int> seen, String digest})> digestBeside() async {
    for (var tries = 0;; tries++) {
      final then = seen, last = {for (final e in _history.entries) e.key: e.value.lastOrNull}, all = <String>[], w = Stopwatch()..start();
      for (final r in _records.values.toList()) {
        all.add(r._state);
        // In small bites, so nothing on the screen waits for it.
        if (tries < 4 && w.elapsedMilliseconds >= 4) {
          await Future<void>.delayed(const Duration(milliseconds: 4));
          w.reset();
        }
      }
      if (_history.length == last.length && _history.entries.every((e) => identical(e.value.lastOrNull, last[e.key]))) return (seen: then, digest: await _beside(all));
    }
  }

  // On its own, so nothing else goes along.
  static Future<String> _beside(List<String> all) => Isolate.run(() => _digest(all));

  static String _digest(List<String> all) {
    final text = (all..sort()).join('\n');
    return base64Url.encode(const DartSha256().hashSync(utf8.encode(text)).bytes);
  }
}
