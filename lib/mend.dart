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

  return [...once('tags', const ['tag', 'tagged'], _tags), ...once('marks', const ['mark'], _twice), ..._parts(all)];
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
/// Only one made in Ark goes, whose words are counted as JW Library does, and
/// only if no note hangs on it.
Iterable<Edit> _twice(Records all) sync* {
  final at = <String, List<Record>>{};
  for (final m in all.of('mark')) {
    final w = m['words'];
    if (w is! List || w.isEmpty) continue;
    (at['${m['place']} ${w.first}'] ??= []).add(m);
  }
  Set<Object?>? held;
  for (final same in at.values) {
    if (same.length < 2) continue;
    final byWords = <String, List<Record>>{};
    for (final m in same) {
      (byWords[canonical(m['words'])] ??= []).add(m);
    }
    for (final some in byWords.values) {
      if (some.length < 2) continue;
      held ??= {for (final n in all.of('note')) n['mark']};
      bool ours(Record m) => m['count'] == OldWords.newCount && !m.writers.keys.any((d) => d.contains('.')) && !held!.contains(m.id);
      some.sort((a, b) => ours(a) != ours(b) ? (ours(a) ? 1 : -1) : a.id.compareTo(b.id));
      final last = some.reduce((a, b) => (b.whoSet('colour')?.at ?? 0) > (a.whoSet('colour')?.at ?? 0) ? b : a)['colour'], go = some.skip(1).where(ours).toList();
      if (go.isEmpty) continue;
      if (some.length == go.length + 1 && some.first['colour'] != last) yield (kind: 'mark', id: some.first.id, fields: {'colour': last});
      for (final m in go) {
        yield (kind: 'mark', id: m.id, fields: const {'gone': true});
      }
    }
  }
}

/// A picture, table, recording, pin or words lying free, put in on one device
/// while the other wrote: the words that won get it too. Not if whoever wrote
/// them had seen it and taken it out.
Iterable<Edit> _parts(Records all) sync* {
  for (final r in [...all.of('page'), ...all.of('note')]) {
    if (!r.split('rich')) continue;
    final looks = r.apart('rich');
    if (r.conflicts.isNotEmpty) continue;
    final shown = looks.where((h) => Rich.parse(h.value)?.text == r['text']).toList();
    final top = (shown.isEmpty ? looks : shown).reduce((a, b) => a.from.at != b.from.at ? (b.from.at > a.from.at ? b : a) : b.from.device.compareTo(a.from.device) > 0 ? b : a);
    final has = _of(top.value).map((p) => p.$1).toSet(), knew = {for (final v in r.knownTo(top.from, 'rich')) for (final p in _of(v)) p.$1};
    final more = <String, Object>{for (final h in looks) if (!identical(h, top)) for (final (name, op) in _of(h.value)) if (!has.contains(name) && !knew.contains(name)) name: op};
    if (more.isEmpty) continue;
    final was = Rich.parse(top.value) ?? Rich.plain('${r['text'] ?? ''}');
    final names = more.keys.toList()..sort(), free = [for (final n in names) if (_free(n)) more[n]!], own = [for (final n in names) if (!_free(n)) more[n]!];
    final now = Rich.ops([for (final o in free) {'insert': o}, ...was.ops, for (final o in own) ...[{'insert': o}, {'insert': '\n'}]]);
    yield (kind: r.kind, id: r.id, fields: {'rich': now.kept, if (now.text != r['text']) 'text': now.text});
  }
}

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
