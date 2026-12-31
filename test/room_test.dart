import 'dart:io';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:flutter_test/flutter_test.dart';

import 'jw/made_up.dart';
import 'try_ark.dart';
import 'vault/join_test.dart' show TestRooms;

/// What Ark keeps doesn't grow for ever.
void main() {
  late Directory dir;
  late Ark ark;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ark');
    ark = Ark(folder: dir.path, keys: TestKeys(), native: TestNative(), sound: TestSound(), rooms: TestRooms());
    await ark.start();
    await ark.create();
  });
  tearDown(() async {
    await ark.close();
    clear(dir);
  });

  test('of each JW Library the last file stays, and the one before', () async {
    final raws = <String>[];
    for (var i = 0; i < 4; i++) {
      await ark.take(await Ark.look(madeUp(made: DateTime(2027, 1, 1 + i), also: (db) => db.execute("update Note set Title = 'Turn $i' where NoteId = 1"))), ours: true, sure: true);
      raws.add(ark.sources.single.raw);
    }
    expect(raws.toSet(), hasLength(4));
    expect([for (final r in raws) await ark.vault.hasFile(r)], [false, false, true, true]);
    // The same file once more takes nothing away.
    expect((await ark.make(ark.sources.single)).bytes, isNotEmpty);
  });

  test('a recording deleted for good on another device goes here too', () async {
    await ark.addAudio(Uint8List.fromList([1, 2, 3]), 'One', 'm4a');
    await ark.addAudio(Uint8List.fromList([4, 5, 6]), 'Two', 'm4a');
    final gone = ark.clips.firstWhere((c) => c.title == 'One'), stays = ark.clips.firstWhere((c) => c.title == 'Two');
    // As it comes in from the other one: only the word that it's gone.
    await ark.save([(kind: 'audio', id: gone.id, fields: {'gone': true, 'erased': true})]);
    expect(await ark.vault.hasFile(gone.file), isTrue);
    await ark.vault.close();
    await ark.start();
    for (var i = 0; i < 100 && await ark.vault.hasFile(gone.file); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect((await ark.vault.hasFile(gone.file), await ark.vault.hasFile(stays.file)), (false, true));
  });
}
