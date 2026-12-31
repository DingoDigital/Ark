import 'dart:convert';
import 'dart:io';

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
Future<Intake> takeIn(Vault vault, {required String source, required DateTime made, required Holding holding, bool sure = false, bool ours = true}) async {
  final last = vault.local('source $source') as Map<String, Object?>?;
  if (last != null && !made.isAfter(DateTime.fromMillisecondsSinceEpoch(last['made']! as int))) return const Intake(IntakeResult.older);
  var before = last == null ? const <String, Map<String, Object?>>{} : _read(await vault.file(last['holding']! as String));
  var knowing = ((last?['knowing'] ?? const <String, Object?>{}) as Map).cast<String, int>();

  // Did it restore what Ark last made for it? Nobody can tell us, but it
  // shows: it then holds things only that file could have given it.
  if (vault.local('handed $source') case final Map<String, Object?> h) {
    final handed = _read(await vault.file(h['holding']! as String));
    if (_restored(holding, handed, before)) {
      before = handed;
      knowing = (h['knowing']! as Map).cast<String, int>();
    }
  }

  // JW Library tidies unused places away; that is no deletion.
  final missing = [for (final k in before.keys) if (!holding.containsKey(k) && !k.startsWith('place/')) k];
  if (!sure && missing.length >= 10 && missing.length * 5 > before.length) return Intake(IntakeResult.askFirst, missing: missing);

  // Before Ark took in answers, its memory of a device had none: then "it
  // wasn't there" says nothing. After that it means it was typed again.
  // The same goes for playlists.
  final edits = <Edit>[], cameBack = <String>[];
  var added = 0, changed = 0, same = 0, notes = 0, marks = 0;
  final sift = OldWords.sift(vault.records);
  for (final MapEntry(:key, value: now) in holding.entries) {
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
      if (last != null && last[_since(key)] == true) {
        edits.add(_edit(key, {...now, 'gone': false}));
        added++;
        continue;
      }
      cameBack.add(key);
    }
    if (fields.isEmpty) continue;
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
  edits.addAll(missing.map((k) => _edit(k, {'gone': true})));

  final who = '${vault.device}.$source';
  await vault.write(edits, by: source, knowing: knowing, ours: ours, local: {
    'source $source': {'answers': true, 'lists': true, 'made': made.millisecondsSinceEpoch, 'holding': await vault.keepFile(_write(holding)), 'knowing': {...knowing, who: vault.records.count(who) + edits.length}},
  });
  return Intake(IntakeResult.done, notes: notes, marks: marks, same: same, added: added, changed: changed, missing: missing, cameBack: cameBack);
}

/// Which of the things Ark learned later [key] is.
String? _since(String key) => switch (key.substring(0, key.indexOf('/'))) { 'answer' => 'answers', 'list' || 'listed' => 'lists', _ => null };

/// Answers and playlists from the last backup of [source], for a device whose
/// backups were taken in before Ark knew about them. Nothing else is looked at
/// again.
Future<void> takeLater(Vault vault, {required String source, required Holding holding}) async {
  final last = vault.local('source $source') as Map<String, Object?>?;
  if (last == null || last['answers'] == true && last['lists'] == true) return;
  final knowing = (last['knowing']! as Map).cast<String, int>(), who = '${vault.device}.$source', now = {for (final e in holding.entries) if (_since(e.key) case final String s when last[s] != true) e.key: e.value};
  final edits = [for (final e in now.entries) _edit(e.key, e.value)];
  await vault.write(edits, by: source, knowing: knowing, ours: false, local: {
    'source $source': {...last, 'answers': true, 'lists': true, 'holding': await vault.keepFile(_write({..._read(await vault.file(last['holding']! as String)), ...now})), 'knowing': {...knowing, who: vault.records.count(who) + edits.length}},
  });
}

/// Remembers what Ark made for [source]. If that device restores it, its next
/// backup shows it, and from then on it is known to have all this.
/// [knowing] is [Records.seen] as it was when the file was made.
Future<void> handed(Vault vault, {required String source, required Holding holding, required Map<String, int> knowing}) async => vault.write(const [], local: {
      'handed $source': {'holding': await vault.keepFile(_write(holding)), 'knowing': knowing},
    });

/// Whether [now] was built on what Ark [handed] over: of what that file
/// brought or changed, at least as much is there as is still the old way.
/// Unsure means no: the worst that does is ask Luca something.
bool _restored(Holding now, Holding handed, Holding before) {
  var yes = 0, no = 0;
  for (final MapEntry(:key, :value) in handed.entries) {
    final was = canonical(before[key]), given = canonical(value), has = canonical(now[key]);
    if (given == was || key.startsWith('place/')) continue;
    if (has == given) yes++;
    if (has == was) no++;
  }
  return yes > 0 && yes >= no;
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
  final last = vault.local('source $source') as Map<String, Object?>?, before = last == null ? const <String, Map<String, Object?>>{} : _read(await vault.file(last['holding']! as String));
  var notes = 0, marks = 0, added = 0, changed = 0, gone = 0;
  final sift = OldWords.sift(vault.records);
  for (final MapEntry(:key, value: now) in holding.entries) {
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

List<int> _write(Holding h) => gzip.encode(utf8.encode(canonical(h)));
Holding _read(List<int> bytes) => (jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>).map((k, v) => MapEntry(k, v! as Map<String, Object?>));
