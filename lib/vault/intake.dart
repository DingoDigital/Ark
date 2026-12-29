import 'dart:convert';
import 'dart:io';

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
  const Intake(this.result, {this.added = 0, this.changed = 0, this.missing = const [], this.cameBack = const []});
  final IntakeResult result;
  final int added, changed;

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
Future<Intake> takeIn(Vault vault, {required String source, required DateTime made, required Holding holding, bool sure = false}) async {
  final last = vault.local('source $source') as Map<String, Object?>?;
  if (last != null && !made.isAfter(DateTime.fromMillisecondsSinceEpoch(last['made']! as int))) return const Intake(IntakeResult.older);
  final before = last == null ? const <String, Map<String, Object?>>{} : _read(await vault.file(last['holding']! as String));

  final missing = [for (final k in before.keys) if (!holding.containsKey(k)) k];
  if (!sure && missing.length >= 10 && missing.length * 5 > before.length) return Intake(IntakeResult.askFirst, missing: missing);

  final edits = <Edit>[], cameBack = <String>[];
  var added = 0, changed = 0;
  for (final MapEntry(:key, value: now) in holding.entries) {
    final was = before[key];
    final fields = was == null
        ? now
        : {
            for (final f in now.entries)
              if (canonical(f.value) != canonical(was[f.key])) f.key: f.value,
            for (final f in was.keys)
              if (!now.containsKey(f)) f: null,
          };
    if (was == null && (vault.records[key]?.gone ?? false)) cameBack.add(key);
    if (fields.isEmpty) continue;
    was == null ? added++ : changed++;
    edits.add(_edit(key, fields));
  }
  edits.addAll(missing.map((k) => _edit(k, {'gone': true})));

  final who = '${vault.device}.$source';
  final knowing = ((last?['knowing'] ?? const <String, Object?>{}) as Map).cast<String, int>();
  await vault.write(edits, by: source, knowing: knowing, local: {
    'source $source': {'made': made.millisecondsSinceEpoch, 'holding': await vault.keepFile(_write(holding)), 'knowing': {...knowing, who: vault.records.count(who) + edits.length}},
  });
  return Intake(IntakeResult.done, added: added, changed: changed, missing: missing, cameBack: cameBack);
}

/// Call once [source] has restored what Ark made for it: from here on it
/// knows everything that was in it. [knowing] is [Records.seen] as it was when
/// the file was made.
Future<void> restored(Vault vault, {required String source, required DateTime made, required Holding holding, required Map<String, int> knowing}) async => vault.write(const [], local: {
      'source $source': {'made': made.millisecondsSinceEpoch, 'holding': await vault.keepFile(_write(holding)), 'knowing': knowing},
    });

Edit _edit(String key, Map<String, Object?> fields) {
  final i = key.indexOf('/');
  return (kind: key.substring(0, i), id: key.substring(i + 1), fields: fields);
}

List<int> _write(Holding h) => gzip.encode(utf8.encode(canonical(h)));
Holding _read(List<int> bytes) => (jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>).map((k, v) => MapEntry(k, v! as Map<String, Object?>));
