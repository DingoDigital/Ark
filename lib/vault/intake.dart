import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../recount.dart';
import 'change.dart';
import 'vault.dart';

/// What one JW Library holds: `kind/id` to its fields.
typedef Holding = Map<String, Map<String, Object?>>;

enum IntakeResult {
  done,

  /// Not newer than the last one from this device: nothing was changed.
  older,

  /// So much is missing that it looks like an old backup was restored there.
  /// Nothing was changed; take it in again with `sure` if it was meant.
  askFirst,
}

class Intake {
  const Intake(this.result, {this.notes = 0, this.marks = 0, this.same = 0, this.added = 0, this.changed = 0, this.missing = const [], this.cameBack = const []});
  final IntakeResult result;

  /// What's new or different to Ark itself, whichever device it had the rest
  /// from. [notes] and [marks] are among [added]; places aren't counted.
  final int added, changed, notes, marks;

  /// Came along, but Ark had it just so.
  final int same;

  /// Deleted on that device since its last backup.
  final List<String> missing;

  /// There again although deleted; stays deleted unless Luca says otherwise.
  final List<String> cameBack;
}

/// Takes in a backup from the JW Library called [source].
///
/// Luca's rule: it is compared with the *same* device's last one, by date.
/// There then and gone now was deleted. Never there says nothing, so a note
/// that only another device has is safe.
/// What [also] gives is remembered in the same breath, so a stop in between
/// can't leave half of it.
Future<Intake> takeIn(Vault vault, {required String source, required DateTime made, required Holding holding, bool sure = false, bool ours = true, Future<Map<String, Object?>> Function()? also}) async {
  var last = vault.local('source $source') as Map<String, Object?>?;
  if (last != null) {
    // One made while that device's clock was far ahead doesn't shut out all
    // the later ones. Only then: taking in one that's really older would
    // delete what came since.
    final then = DateTime.fromMillisecondsSinceEpoch(last['made']! as int), month = vault.now().add(const Duration(days: 30));
    if (!made.isAfter(then) && !(then.isAfter(month) && made.isBefore(month))) return const Intake(IntakeResult.older);
  }
  final had = last == null ? null : await _held(vault, last), turn = Breath();
  // Ark was put back from an older backup of itself, and that one's gone: then
  // it's like a first backup, which says nothing about what isn't in it.
  final gone = last != null && had == null;
  if (gone) last = null;
  var before = had ?? const <String, Map<String, Object?>>{};
  var knowing = ((last?['knowing'] ?? const <String, Object?>{}) as Map).cast<String, int>();
  holding = await _times(holding, (k) => before[k], turn);

  var used = false;

  // Did it restore what Ark last made for it? Nobody can tell us, but it
  // shows: it then holds things only that file could have given it.
  // Without what it held before, everything would look like that: then it can't be told.
  final given = vault.local('handed $source'), lost = gone && given != null;
  if (given case final Map<String, Object?> h when !lost) {
    final handed = await _held(vault, h), as = handed == null ? holding : await _times(holding, (k) => handed[k], turn);
    await turn.rest();
    if (handed != null && _restored(as, handed, before)) {
      before = handed;
      holding = as;
      knowing = (h['knowing']! as Map).cast<String, int>();
      used = true;
    }
  }
  holding = await _times(holding, (k) => before.containsKey(k) ? null : _said(vault.records[k]), turn);

  // JW Library tidies unused places away; that is no deletion.
  // Nor is it one if this isn't the same JW Library going on: an iPhone calls
  // itself only "iPhone", and there can be two. Then it has notes that were
  // there before the last backup, yet weren't in it and that Ark never saw.
  final other = last != null && _stranger(vault, source, last, before, holding);
  final missing = other ? const <String>[] : [for (final k in before.keys) if (!holding.containsKey(k) && !k.startsWith('place/')) k];
  // With a note its tags go too. They aren't said to be taken off: if the note
  // stays after all, because it was written in elsewhere, it keeps them.
  final left = {...missing};
  bool went(String k) => k.startsWith('tagged/') && left.contains('note/${k.substring(7, k.indexOf('|'))}');
  if (!sure && missing.length >= 10 && (missing.length * 5 > before.length || missing.length >= 25)) return Intake(IntakeResult.askFirst, missing: missing);

  // Before Ark took in answers, its memory of a device had none: then "it
  // wasn't there" says nothing. After that it means it was typed again.
  // The same goes for playlists.
  final edits = <Edit>[], cameBack = <String>[];
  var added = 0, changed = 0, same = 0, notes = 0, marks = 0;
  final sift = OldWords.sift(vault.records);
  for (final MapEntry(:key, value: now) in holding.entries) {
    if (turn.due) await turn.rest();
    final was = before[key], here = vault.records[key];
    final fields = was == null
        ? sift(key, now)
        : {
            for (final f in now.entries)
              if (canonical(f.value) != canonical(was[f.key])) f.key: f.value,
            for (final f in was.keys)
              if (!now.containsKey(f)) f: null,
          };
    if (was == null && (vault.records[key]?.gone ?? false)) {
      // A tag taken off there and put on again, or a bookmark set anew in the
      // same place: it's done by hand every day, and it counts.
      if (last != null && (last[_since(key)] == true || const {'tag', 'tagged', 'bookmark'}.contains(key.substring(0, key.indexOf('/'))))) {
        // As it is now, with nothing left of how it was before.
        edits.add(_edit(key, {for (final f in vault.records[key]!.names) f: null, ...now, 'gone': false}));
        added++;
        continue;
      }
      cameBack.add(key);
    }
    if (was != null && !used && key.startsWith('note/') && _older(was, now)) {
      // Its own date, and not one that another device's clock gave, went back: an older backup was put back there, and its
      // old words aren't new ones. Unless that date was of a clock that ran
      // ahead: then only words Ark had before are old for certain.
      final ahead = DateTime.parse('${was['modified']}').isAfter(made);
      fields.removeWhere((f, v) => const {'title', 'text', 'modified'}.contains(f) && (!ahead || (here?.had(f, v) ?? false)));
    }
    if (fields.isEmpty) continue;
    // A bookmark is said whole: the main device's may be another by now.
    if (was != null && key.startsWith('bookmark/')) fields.addAll({for (final f in was.keys) if (!now.containsKey(f)) f: null, ...now});
    // Where a note is, is said whole (Record._along).
    if (was != null && key.startsWith('note/') && (fields.containsKey('place') || fields.containsKey('block'))) fields.addAll({'place': now['place'], 'block': now['block']});
    // All of a first backup is written down as this device's, but most of it
    // may well be here, from another one.
    if (key.startsWith('place/') || here != null && here.gone) {
    } else if (here == null) {
      added++;
      if (key.startsWith('note/')) notes++;
      if (key.startsWith('mark/')) marks++;
    } else {
      fields.entries.every((f) => canonical(here[f.key]) == canonical(f.value)) ? same++ : changed++;
    }
    edits.add(_edit(key, fields));
  }
  edits.addAll([for (final k in missing) if (!went(k)) _edit(k, {'gone': true})]);

  final who = '${vault.device}.$source', more = await also?.call() ?? const <String, Object?>{};
  await _keep(vault, holding, (kept) => vault.write(edits, by: source, knowing: knowing, ours: ours, local: {
    ...more,
    // It's known to have that now. Looked at again next time, a tag taken off
    // and put back on by hand would pass for that file restored once more.
    // Only that one, and not a file that was made in the meantime.
    if ((used || lost) && identical(vault.local('handed $source'), given)) 'handed $source': null,
    'source $source': {'answers': true, 'lists': true, 'made': made.millisecondsSinceEpoch, 'holding': kept, 'was': ?last?['holding'], 'knowing': {...knowing, who: vault.records.count(who) + edits.length}},
  }));
  return Intake(IntakeResult.done, notes: notes, marks: marks, same: same, added: added, changed: changed, missing: missing, cameBack: cameBack);
}

bool _stranger(Vault vault, String source, Map<String, Object?> last, Holding before, Holding holding) {
  final then = DateTime.fromMillisecondsSinceEpoch(last['made']! as int).subtract(const Duration(days: 1));
  // Or it once came from here, was missing the last time, and is there again.
  bool strange(String k) => vault.records[k] == null || !vault.records[k]!.gone && vault.records[k]!.writers.containsKey('${vault.device}.$source');
  return holding.entries.any((e) => e.key.startsWith('note/') && !before.containsKey(e.key) && strange(e.key) && (DateTime.tryParse('${e.value['created']}')?.isBefore(then) ?? false));
}

/// Whether [holding] is from another JW Library than the one known as [source]:
/// it has notes from before that one's last backup that weren't in it, and that
/// no file from Ark brought there. Stricter than [_stranger], since here a doubt
/// costs only a question.
Future<bool> stranger(Vault vault, {required String source, required Holding holding}) async {
  final last = vault.local('source $source') as Map<String, Object?>?;
  if (last == null) return false;
  final then = DateTime.fromMillisecondsSinceEpoch(last['made']! as int).subtract(const Duration(days: 1)), before = await _held(vault, last);
  if (before == null) return false;
  final handed = switch (vault.local('handed $source')) { final Map<String, Object?> h => await _held(vault, h), _ => null } ?? const <String, Map<String, Object?>>{};
  return holding.entries.any((e) => e.key.startsWith('note/') && !before.containsKey(e.key) && !handed.containsKey(e.key) && (DateTime.tryParse('${e.value['created']}')?.isBefore(then) ?? false));
}

/// The same moment can be written in more than one way, and the JW Library of
/// January 2027 wrote all of them anew. That's no change: here it gets the way
/// it's written in what it is compared with. To the second: the rest it drops.
Future<Holding> _times(Holding now, Map<String, Object?>? Function(String key) was, Breath turn) async {
  final out = <String, Map<String, Object?>>{};
  for (final MapEntry(:key, :value) in now.entries) {
    if (turn.due) await turn.rest();
    out[key] = key.startsWith('note/') && was(key) != null
            ? {for (final f in value.entries) f.key: const {'created', 'modified'}.contains(f.key) && _second(f.value) != null && _second(f.value) == _second(was(key)![f.key]) ? was(key)![f.key] : f.value}
            : value;
  }
  return out;
}

int? _second(Object? t) => switch (DateTime.tryParse('$t')) { final d? => d.millisecondsSinceEpoch ~/ 1000, _ => null };
Map<String, Object?>? _said(Record? r) => r == null ? null : {'created': r['created'], 'modified': r['modified']};

/// Which of the things Ark learned later [key] is.
String? _since(String key) => switch (key.substring(0, key.indexOf('/'))) { 'answer' => 'answers', 'list' || 'listed' => 'lists', _ => null };

/// Answers and playlists from the last backup of [source], for a device whose
/// backups were taken in before Ark knew about them. Nothing else is looked at
/// again.
Future<void> takeLater(Vault vault, {required String source, required Holding holding}) async {
  final last = vault.local('source $source') as Map<String, Object?>?;
  if (last == null || last['answers'] == true && last['lists'] == true) return;
  final held = await _held(vault, last);
  if (held == null) return;
  final knowing = (last['knowing']! as Map).cast<String, int>(), who = '${vault.device}.$source', now = {for (final e in holding.entries) if (_since(e.key) case final String s when last[s] != true) e.key: e.value};
  final edits = [for (final e in now.entries) _edit(e.key, e.value)];
  await _keep(vault, {...held, ...now}, (kept) => vault.write(edits, by: source, knowing: knowing, ours: false, local: {
    'source $source': {...last, 'answers': true, 'lists': true, 'holding': kept, 'was': last['holding'], 'knowing': {...knowing, who: vault.records.count(who) + edits.length}},
  }));
}

/// Remembers what Ark made for [source]. If that device restores it, its next
/// backup shows it, and from then on it is known to have all this.
/// [knowing] is [Records.seen] as it was when the file was made.
Future<void> handed(Vault vault, {required String source, required Holding holding, required Map<String, int> knowing}) => _keep(vault, holding, (kept) => vault.write(const [], local: {
      'handed $source': {'holding': kept, 'was': ?(vault.local('handed $source') as Map?)?['holding'], 'knowing': knowing},
    }));

bool _older(Map<String, Object?> was, Map<String, Object?> now) {
  final a = DateTime.tryParse('${was['modified']}'), b = DateTime.tryParse('${now['modified']}');
  return a != null && b != null && b.isBefore(a);
}

/// Whether [now] was built on what Ark [handed] over: of what that file
/// brought or changed, more is there than is still the old way.
/// A note or a highlight that only that file could have given it settles a
/// tie, and then what was written since the file was made and is away counts
/// too. A tag or a bookmark doesn't settle one: those are made again by hand.
/// If the file brought nothing, but all that was written since is away, and
/// that's more than a note and its highlight, it was restored late.
/// Unsure means no: the worst that does is ask Luca something.
bool _restored(Holding now, Holding handed, Holding before) {
  var yes = 0, no = 0, away = 0, there = 0, lost = 0, only = false;
  for (final MapEntry(:key, value: given) in handed.entries) {
    if (key.startsWith('place/')) continue;
    final was = before[key], has = now[key];
    if (was == null) {
      // Changed since or not: it's there, and nothing else could have brought it.
      final own = key.startsWith('note/') || key.startsWith('mark/');
      if (has == null) {
        no++;
      } else if (own || canonical(has) == canonical(given)) {
        yes++;
        if (own) only = true;
      }
      continue;
    }
    if (has == null) continue;
    for (final f in {...was.keys, ...given.keys}) {
      if (f == 'modified' || canonical(was[f]) == canonical(given[f])) continue;
      if (canonical(has[f]) == canonical(given[f])) yes++;
      if (canonical(has[f]) == canonical(was[f])) no++;
    }
  }
  for (final key in before.keys) {
    if (handed.containsKey(key) || key.startsWith('place/')) continue;
    now.containsKey(key) ? there++ : away++;
    if (!now.containsKey(key) && (key.startsWith('note/') || key.startsWith('mark/'))) lost++;
  }
  return yes > no || only && yes + away >= no + there || yes + no + there == 0 && lost > 2;
}

Edit _edit(String key, Map<String, Object?> fields) {
  final i = key.indexOf('/');
  return (kind: key.substring(0, i), id: key.substring(i + 1), fields: fields);
}

/// What taking [holding] in would change, without doing it.
typedef Difference = ({int notes, int marks, int added, int changed, int gone});

extension NoDifference on Difference {
  bool get none => added + changed + gone == 0;
}

Future<Difference> difference(Vault vault, {required String source, required Holding holding}) async {
  final last = vault.local('source $source') as Map<String, Object?>?, before = (last == null ? null : await _held(vault, last)) ?? const <String, Map<String, Object?>>{}, turn = Breath();
  holding = await _times(await _times(holding, (k) => _said(vault.records[k]), turn), (k) => before[k], turn);
  var notes = 0, marks = 0, added = 0, changed = 0, gone = 0;
  final sift = OldWords.sift(vault.records);
  for (final MapEntry(:key, value: now) in holding.entries) {
    if (turn.due) await turn.rest();
    final was = before[key];
    if (key.startsWith('place/') || canonical(was) == canonical(now)) continue;
    // Ark may have it already, from another device or because it made it.
    final here = vault.records[key];
    if (here != null && !here.gone && sift(key, now).entries.every((f) => canonical(here[f.key]) == canonical(f.value))) continue;
    if (here != null && here.gone && was == null) continue;
    was == null && here == null ? added++ : changed++;
    if (was == null && here == null) key.startsWith('note/') ? notes++ : key.startsWith('mark/') ? marks++ : null;
  }
  for (final k in before.keys) {
    if (!holding.containsKey(k) && !k.startsWith('place/') && !(vault.records[k]?.gone ?? true)) gone++;
  }
  return (notes: notes, marks: marks, added: added, changed: changed, gone: gone);
}

Future<Uint8List> _written(Holding h) => Isolate.run(() => Uint8List.fromList(gzip.encode(utf8.encode(canonical(h)))));

/// What was remembered of a JW Library, or null if that's gone.
Future<Holding?> _held(Vault vault, Map<String, Object?> of) async {
  final name = of['holding']! as String;
  return await vault.hasFile(name) ? await _opened(await vault.file(name)) : null;
}

/// Keeps what a JW Library holds, and [write]s down that it's so. Each is all of
/// it over again, so only the last and the one before it stay, as with its
/// backups (`_oneBack`). One after the other: two may be the same to the letter,
/// and then one would throw away what the other is about to name.
Future<void> _keep(Vault vault, Holding holding, Future<void> Function(String kept) write) async {
  final bytes = await _written(holding), mine = (_keeping[vault] ?? Future.value()).then((_) async {
    Iterable<Map<String, Object?>> all() => [...vault.locals('source ').values, ...vault.locals('handed ').values].whereType<Map<String, Object?>>();
    Set<Object?> named() => {for (final m in all()) ...[m['holding'], m['was']]};
    final then = named();
    await write(await vault.keepFile(bytes));
    for (final old in then.difference(named()).whereType<String>()) {
      try {
        await vault.dropFile(old);
      } on FileSystemException {
        // It only takes up room.
      }
    }
  });
  _keeping[vault] = mine.onError((_, _) {});
  return mine;
}

final _keeping = Expando<Future<void>>();

/// Lets the screen draw in between, in something long that's done beside nothing.
class Breath {
  final _since = Stopwatch()..start();
  bool get due => _since.elapsedMilliseconds > 7;
  Future<void> rest() async {
    await Future<void>.delayed(Duration.zero);
    _since.reset();
  }
}

/// Beside the screen: every note of a JW Library is in it.
Future<Holding> _opened(List<int> bytes) => Isolate.run(() => _read(bytes));
Holding _read(List<int> bytes) => (jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>).map((k, v) => MapEntry(k, v! as Map<String, Object?>));
