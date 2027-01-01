import 'dart:convert';

import 'recount.dart';
import 'rich.dart';
import 'vault/change.dart';
import 'vault/vault.dart';

/// What two devices did apart and no question is needed for, but that one of
/// them would lose. Every device works out the very same, and once it's done
/// there's nothing left to do.
List<Edit> mending(Records all) {
  final looked = _looked[all] ??= {};
  // It's asked at every save while writing, and there are thousands of
  // highlights: what didn't change since there was nothing isn't gone over again.
  List<Edit> once(String what, List<String> kinds, Iterable<Edit> Function(Records) find) {
    final now = [for (final k in kinds) all.stamp(k)], was = looked[what];
    if (was != null && Iterable<int>.generate(now.length).every((i) => identical(now[i], was[i]))) return const [];
    final out = find(all).toList();
    if (out.isEmpty) looked[what] = now;
    return out;
  }

  return [...once('tags', const ['tag', 'tagged'], _tags), ...once('marks', const ['mark'], _twice), ...once('notes', const ['mark', 'note'], _notes), ..._parts(all)];
}

final _looked = Expando<Map<String, List<Object?>>>();

/// A tag that was renamed or deleted on one device while another put it on
/// something: it's there again, for that.
Iterable<Edit> _tags(Records all) sync* {
  final back = <String>{};
  for (final r in all.of('tagged')) {
    final i = r.id.indexOf('|'), name = r.id.substring(i + 1), tag = all['tag/$name'], away = tag == null || !tag.gone ? null : tag.whoSet('gone');
    if (away == null || back.contains(name)) continue;
    if (all['note/${r.id.substring(0, i)}']?.gone ?? all['page/${r.id.substring(0, i)}']?.gone ?? true) continue;
    final on = r.whoSet('on');
    if (on == null || away.covers(on)) continue;
    back.add(name);
    yield (kind: 'tag', id: name, fields: const {'on': true, 'gone': false});
  }
}

/// The same words highlighted on two devices before they met: once is enough.
/// Only those made in Ark go, whose words are counted as JW Library does. Which
/// one stays goes by their names alone, so that every device says the same
/// whatever it has heard of by then; the one that goes says for which
/// (`twin`), and its notes go along.
Iterable<Edit> _twice(Records all) sync* {
  final at = <String, List<Record>>{}, twins = <String>{};
  for (final m in all.everyone('mark')) {
    if (m.gone) {
      if (m['twin'] is String) twins.add(m.id);
      continue;
    }
    final w = m['words'];
    if (w is! List || w.isEmpty) continue;
    (at['${m['place']} ${w.first}'] ??= []).add(m);
  }
  for (final same in at.values) {
    if (same.length < 2) continue;
    final byWords = <String, List<Record>>{};
    for (final m in same) {
      (byWords[canonical(m['words'])] ??= []).add(m);
    }
    for (final some in byWords.values) {
      if (some.length < 2) continue;
      bool ours(Record m) => m['count'] == OldWords.newCount && !m.writers.keys.any((d) => d.contains('.'));
      some.sort((a, b) => ours(a) != ours(b) ? (ours(a) ? 1 : -1) : a.id.compareTo(b.id));
      final last = some.reduce((a, b) => (b.whoSet('colour')?.at ?? 0) > (a.whoSet('colour')?.at ?? 0) ? b : a)['colour'], go = some.skip(1).where(ours).toList();
      if (go.isEmpty) continue;
      if (some.length == go.length + 1 && some.first['colour'] != last) yield (kind: 'mark', id: some.first.id, fields: {'colour': last});
      for (final m in go) {
        yield (kind: 'mark', id: m.id, fields: {'gone': true, 'twin': some.first.id});
      }
    }
  }
  // Two devices that hadn't heard of the same ones can each have taken away
  // the other's: then one comes back.
  final seen = <String>{};
  for (final id in twins.toList()..sort()) {
    if (seen.contains(id)) continue;
    final round = <String>[];
    String? now = id;
    while (now != null && twins.contains(now) && !seen.contains(now)) {
      seen.add(now);
      round.add(now);
      now = all['mark/$now']!['twin'] as String?;
    }
    if (now == null || !round.contains(now)) continue;
    final back = round.sublist(round.indexOf(now)).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    yield (kind: 'mark', id: back, fields: const {'gone': false, 'twin': null});
  }
}

/// The highlight that's there for [mark]: itself, or the one just like it.
/// Null if it was taken off.
String? standing(Records all, String? mark) {
  for (var n = 0; mark != null && n < 9; n++) {
    final r = all['mark/$mark'];
    if (r == null || !r.gone) return mark;
    mark = r['twin'] as String?;
  }
  return null;
}

/// A note on a highlight that went for its twin hangs on that one.
Iterable<Edit> _notes(Records all) sync* {
  if (!all.everyone('mark').any((m) => m.gone && m['twin'] is String)) return;
  for (final n in all.of('note')) {
    final mark = n['mark'];
    if (mark is! String || !(all['mark/$mark']?.gone ?? false)) continue;
    if (standing(all, mark) case final String on) yield (kind: 'note', id: n.id, fields: {'mark': on});
  }
}

/// A picture, table, recording, pin or words lying free, put in on one device
/// while the other wrote: the words that won get it too. Not if whoever wrote
/// them had seen it and taken it out.
Iterable<Edit> _parts(Records all) sync* {
  for (final r in [...all.of('page'), ...all.of('note')]) {
    // Looked at once after each change of it.
    if (_still[r] == r.turn) continue;
    _still[r] = r.turn;
    final looks = r.apart('rich');
    if (looks.isEmpty) continue;
    if (looks.length == 1) looks.addAll(r.under(looks.first.from, 'rich'));
    if (looks.length < 2) continue;
    if (r.conflicts.isNotEmpty) {
      _still[r] = null; // settled first
      continue;
    }
    final heads = r.apart('rich'), shown = heads.where((h) => Rich.parse(h.value)?.text == r['text']).toList();
    final top = (shown.isEmpty ? heads : shown).reduce((a, b) => a.from.at != b.from.at ? (b.from.at > a.from.at ? b : a) : b.from.device.compareTo(a.from.device) > 0 ? b : a);
    final has = _of(top.value).map((p) => p.$1).toSet(), knew = {for (final v in r.knownTo(top.from, 'rich')) for (final p in _of(v)) p.$1};
    final more = <String, Object>{for (final h in looks) if (!identical(h, top)) for (final (name, op) in _of(h.value)) if (!has.contains(name) && !knew.contains(name)) name: op};
    // Changed on one device, and left as it was on the other.
    final other = <String, Object>{};
    for (final h in looks) {
      if (identical(h, top)) continue;
      final before = [for (final v in r.knownTo(h.from, 'rich')) for (final p in _of(v)) canonical([p.$1, p.$2])].toSet(), seen = {for (final v in r.knownTo(top.from, 'rich')) for (final p in _of(v)) canonical([p.$1, p.$2])};
      final tops = {for (final p in _of(top.value)) p.$1: p.$2};
      for (final (name, op) in _of(h.value)) {
        final mine = tops[name];
        if (mine != null && canonical(mine) != canonical(op) && before.contains(canonical([name, mine])) && !seen.contains(canonical([name, op]))) other[canonical(mine)] = op;
      }
    }
    if (more.isEmpty && other.isEmpty) continue;
    _still[r] = null; // until it's written
    // The words are those that won, whoever gave them their looks.
    final was = Rich.on('${r['text'] ?? ''}', top.value).rich;
    final names = more.keys.toList()..sort(), free = [for (final n in names) if (_free(n)) more[n]!], own = [for (final n in names) if (!_free(n)) more[n]!];
    final now = Rich.ops([for (final o in free) {'insert': o}, ...[for (final o in was.ops) other.containsKey(canonical(o['insert'])) ? {...o, 'insert': other[canonical(o['insert'])]} : o], for (final o in own) ...[{'insert': o}, {'insert': '\n'}]]);
    yield (kind: r.kind, id: r.id, fields: {'rich': now.kept, if (now.text != r['text']) 'text': now.text});
  }
}

final _still = Expando<int>();

bool _free(String name) => name.startsWith('placed ') || name.startsWith('pin ');

/// What's in [kept] besides words, and what each is known by.
Iterable<(String, Object)> _of(Object? kept) sync* {
  if (kept is! String || !kept.contains('"insert":{')) return;
  try {
    for (final o in jsonDecode(kept) as List) {
      if (o case {'insert': final Map<String, Object?> what} when what.length == 1 && Part.from(what) is! Bubble && Part.from(what) != null) {
        final kind = what.keys.first, v = what.values.first;
        final id = switch (kind) { 'placed' => (jsonDecode('$v') as Map)['id'], 'picture' => (jsonDecode('$v') as Map)['file'], _ => v };
        yield ('$kind $id', what);
      }
    }
  } on FormatException {
    // Spoiled: it has nothing to give.
  }
}
