import 'dart:io';

import 'package:ark/vault/intake.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

/// What's remembered of each JW Library is all of it, every time.
void main() {
  late Directory dir;
  late Vault v;
  Holding holds(List<int> notes) => {for (final i in notes) 'note/n$i': {'title': 'Note $i', 'text': 'Made up', 'created': '2026-01-01T10:00:00Z', 'modified': '2026-01-01T10:00:00Z'}};
  int files() => Directory('${dir.path}/a.files').listSync().length;
  var day = DateTime(2026, 6);
  Future<Intake> take(String source, List<int> notes) => takeIn(v, source: source, made: day = day.add(const Duration(days: 1)), holding: holds(notes));

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ark');
    v = await Vault.open('${dir.path}/a', Secret.fresh(), device: 'a');
  });
  tearDown(() async {
    await v.close();
    dir.deleteSync(recursive: true);
  });

  test('only the last and the one before it stay, and a deletion still counts', () async {
    for (var i = 1; i < 12; i++) {
      await take('phone', [for (var n = 0; n < i; n++) n]);
      await handed(v, source: 'phone', holding: holds([100 + i]), knowing: v.records.seen);
    }
    expect(files(), 4);
    expect((await take('phone', [for (var n = 1; n < 11; n++) n])).missing, ['note/n0']);
  });

  test('two that are the same to the letter: neither throws away what the other needs', () async {
    for (var i = 1; i < 8; i++) {
      final now = [for (var n = 0; n < i; n++) n];
      await Future.wait([take('phone', now), take('tablet', now), handed(v, source: 'phone', holding: holds(now), knowing: v.records.seen)]);
    }
    for (final s in ['phone', 'tablet']) {
      expect((await take(s, [1, 2, 3, 4, 5, 6])).missing, ['note/n0'], reason: s);
    }
  });

  test('Ark put back from an old backup of itself: what it remembered is gone, and nothing is lost or refused', () async {
    await take('phone', [1, 2, 3]);
    await v.dropFile((v.local('source phone')! as Map)['holding'] as String);
    expect((await difference(v, source: 'phone', holding: holds([1, 2, 3, 5]))).added, 1);
    final got = await take('phone', [1, 2, 5]);
    expect((got.result, got.added, got.missing.length), (IntakeResult.done, 1, 0));
    expect(v.records['note/n3']!.gone, isFalse);
    // And from there on as ever.
    expect((await take('phone', [1, 2])).missing, ['note/n5']);
  });

  test('put back likewise, with a file made for it still known: what only other devices have stays', () async {
    await take('phone', [1, 2, 3]);
    await v.write([(kind: 'note', id: 'pc', fields: {'title': 'Of the PC', 'text': 'Made up', 'created': '2026-01-01T10:00:00Z', 'modified': '2026-01-01T10:00:00Z'})]);
    await handed(v, source: 'phone', holding: {...holds([1, 2, 3]), 'note/pc': holds([1])['note/n1']!}, knowing: v.records.seen);
    await v.dropFile((v.local('source phone')! as Map)['holding'] as String);
    for (var i = 0; i < 2; i++) {
      expect((await take('phone', [1, 2, 3])).missing, isEmpty);
      expect(v.records['note/pc']!.gone, isFalse);
    }
  });
}
