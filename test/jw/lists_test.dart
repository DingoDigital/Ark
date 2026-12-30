import 'dart:io';
import 'dart:typed_data';

import 'package:ark/jw/backup.dart';
import 'package:ark/jw/lists.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/intake.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

import 'made_up.dart';

/// A second device: the same playlist with a video of its own, cut and marked,
/// a song from a publication, and a playlist that only it has.
const more = '''
insert into IndependentMedia values (2,'own.mp4','6A1B-2.mp4','video/mp4','own'),(3,'song.jpg','song.jpg','image/jpeg','thumb');
insert into Location values (20,null,null,null,7,0,'sjjm',0,2,'A made-up song');
insert into PlaylistItem values (2,'My own video',10000000,20000000,2,1,null),(3,'A song',null,null,1,0,'song.jpg');
insert into PlaylistItemIndependentMediaMap values (2,2,900000000);
insert into PlaylistItemLocationMap values (3,20,2,1800000000);
insert into PlaylistItemMarker values (5,2,'Start here',50000000,10000000,0);
insert into PlaylistItemMarkerBibleVerseMap values (5,45012002); insert into PlaylistItemMarkerParagraphMap values (5,2026242,3,0);
insert into Tag values (8,2,'Only on Two');
insert into TagMap values (11,2,null,null,3,1),(12,3,null,null,3,2),(13,3,null,null,8,0);''';
final files = {'6A1B-2.mp4': List.filled(50, 7), 'song.jpg': [8, 8]};

void main() {
  late Directory dir;
  late Vault vault;
  var day = 1;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ark');
    vault = await Vault.open('${dir.path}/v', Secret(List.filled(20, 1)), device: 'ark');
  });
  tearDown(() async {
    await vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<Backup> take(String source, Uint8List file) async {
    final b = Backup.open(file);
    final done = await takeIn(vault, source: source, made: DateTime.utc(2027, 1, day++), holding: b.read(), sure: true);
    expect(done.result, IntakeResult.done);
    await vault.write([for (final m in b.media().entries) (kind: 'media', id: m.key, fields: {'name': m.value.name, 'path': m.value.path, 'type': m.value.type})]);
    return b;
  }

  Map<String, List<String>> lists(Holding h) => {
        for (final e in h.entries)
          if (e.key.startsWith('list/')) e.key.substring(5): [for (final id in e.value['order']! as List) ((h['listed/${e.key.substring(5)}|$id']!['item'] as Map)['Label'] as String)],
      };
  final media = {'own': Uint8List.fromList(files['6A1B-2.mp4']!), 'thumb': Uint8List.fromList(files['song.jpg']!)};
  final now = DateTime.utc(2027, 2);

  test('playlists of two devices come together, whole, with their files', () async {
    final one = await take('one', madeUp()), two = await take('two', madeUp(device: 'Two', also: (db) => db.execute(more), files: files));
    expect(vault.records.conflicts, isEmpty);
    expect(one.lacks(vault.records), {'own', 'thumb'});
    final (out, holds) = one.merged(vault.records, now, media);
    expect(lists(holds), {'My list': ['A made-up item', 'My own video', 'A song'], 'Only on Two': ['A song']});
    // What it plays, how it's cut and what's marked in it: all as it was.
    for (final e in two.read().entries.where((e) => e.key.startsWith('listed/'))) {
      expect(canonical(holds[e.key]), canonical(e.value));
    }
    final again = Backup.open(out).media();
    expect(again['own']!.bytes, files['6A1B-2.mp4']);
    expect(again['thumb']!.path, 'song.jpg');
    // The other already has all of it.
    expect(two.lacks(vault.records), isEmpty);
    final (_, same) = two.merged(vault.records, now);
    expect(lists(same), lists(holds));
    // Restored there and backed up again: nothing is new.
    await handed(vault, source: 'one', holding: holds, knowing: vault.records.seen);
    final before = vault.records.seen;
    await take('one', out);
    expect(lists(vault.records.of('list').isEmpty ? {} : holds).length, 2);
    expect(vault.records.seen['ark.one'], before['ark.one']);
  });

  test('what\'s removed on one device goes on the other, and what\'s put back returns', () async {
    await take('one', madeUp(also: (db) => db.execute(more), files: files));
    final two = await take('two', madeUp(device: 'Two', also: (db) => db.execute(more), files: files));
    const less = "delete from TagMap where TagId = 8 or PlaylistItemId = 2; delete from Tag where TagId = 8; delete from PlaylistItemMarkerBibleVerseMap; delete from PlaylistItemMarkerParagraphMap; delete from PlaylistItemMarker; delete from PlaylistItemIndependentMediaMap; delete from PlaylistItem where PlaylistItemId = 2;";
    await take('one', madeUp(also: (db) => db.execute(more + less), files: files));
    expect(vault.records.conflicts, isEmpty);
    final (out, holds) = two.merged(vault.records, now);
    expect(lists(holds), {'My list': ['A made-up item', 'A song']});
    expect(Backup.open(out).media().keys, contains('own'));
    await take('one', madeUp(also: (db) => db.execute(more), files: files));
    expect(lists(two.merged(vault.records, now).$2), {'My list': ['A made-up item', 'My own video', 'A song'], 'Only on Two': ['A song']});
  });

  test('another order goes to the others, the same thing twice stays twice, and a taken file name is no trouble', () async {
    final one = await take('one', madeUp(also: (db) => db.execute("insert into IndependentMedia values (9,'x.jpg','SONG.jpg','image/jpeg','other')"), files: {'SONG.jpg': [5]}));
    await take('two', madeUp(device: 'Two', also: (db) => db.execute('$more insert into PlaylistItem select 4, Label, StartTrimOffsetTicks, EndTrimOffsetTicks, Accuracy, EndAction, ThumbnailFilePath from PlaylistItem where PlaylistItemId = 1; insert into TagMap values (14,4,null,null,3,3); update TagMap set Position = 50 where TagMapId = 4;'), files: files));
    final (out, holds) = one.merged(vault.records, now, media);
    expect(lists(holds)['My list'], ['My own video', 'A song', 'A made-up item', 'A made-up item']);
    expect(Backup.open(out).media()['thumb']!.bytes, files['song.jpg']);
    expect(Backup.open(out).media()['other']!.bytes, [5]);
  });

  test('an item whose file isn\'t here yet waits, and isn\'t taken for deleted', () async {
    final one = await take('one', madeUp());
    await take('two', madeUp(device: 'Two', also: (db) => db.execute(more), files: files));
    final (out, holds) = one.merged(vault.records, now, {'thumb': media['thumb']!});
    expect(lists(holds), {'My list': ['A made-up item', 'A song'], 'Only on Two': ['A song']});
    await handed(vault, source: 'one', holding: holds, knowing: vault.records.seen);
    await take('one', out);
    expect(listsOf(vault.records)['My list'], hasLength(3));
    final (_, none) = one.merged(vault.records, now);
    expect(lists(none), {'My list': ['A made-up item']});
  });

  test('added to on one device while deleted on the other: what was added stays', () async {
    await take('one', madeUp());
    await take('two', madeUp(device: 'Two'));
    final one = await take('one', madeUp(also: (db) => db.execute('delete from TagMap where TagId = 3; delete from Tag where TagId = 3; delete from PlaylistItem')));
    await take('two', madeUp(device: 'Two', also: (db) => db.execute(more), files: files));
    expect(lists(one.merged(vault.records, now, media).$2)['My list'], ['My own video', 'A song']);
  });

  test('a backup taken in before Ark knew playlists is looked at again', () async {
    final b = Backup.open(madeUp()), old = {for (final e in b.read().entries) if (!e.key.startsWith('list')) e.key: e.value};
    await takeIn(vault, source: 'one', made: DateTime.utc(2027), holding: old);
    await vault.write(const [], local: {'source one': {...vault.local('source one')! as Map<String, Object?>}..remove('lists')});
    await takeLater(vault, source: 'one', holding: b.read());
    expect(listsOf(vault.records).keys, ['My list']);
    final seen = vault.records.seen;
    await takeLater(vault, source: 'one', holding: const {});
    expect(vault.records.seen, seen);
  });
}
