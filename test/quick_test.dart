import 'dart:convert';
import 'dart:math';

import 'package:ark/study.dart';
import 'package:ark/vault/change.dart';
import 'package:flutter_test/flutter_test.dart';

/// What's kept from the last time must always be what a fresh count gives.
void main() {
  // Everything a page can show, in an order that doesn't hang on chance.
  String all(Study s) {
    final notes = [for (final n in s.notes) [n.id, n.title, n.text, n.where, n.colour, n.mark, n.verse, '${n.changed}', n.device, n.kept, ([...n.tags]..sort()).join(',')]];
    for (var i = 1; i < s.notes.length; i++) {
      expect(s.notes[i].changed.isAfter(s.notes[i - 1].changed), isFalse, reason: 'newest first');
    }
    notes.sort((a, b) => '$a'.compareTo('$b'));
    return jsonEncode([
      notes,
      [for (final m in s.marks) '${m.id} ${m.colour} ${m.start} ${m.end}']..sort(),
      [for (final p in s.pages) [p.id, p.title, p.text, p.section, p.colour, p.tags.join(',')].join('|')]..sort(),
      [for (final e in s.titles.entries) '${e.key} ${e.value}']..sort(),
      [for (final e in s.elsewhere.entries) '${e.key} ${e.value}']..sort(),
    ]);
  }

  test('one change at a time gives the same as all of it anew', () {
    final by = Random(7), records = Records(), log = <Change>[];
    void put(String kind, String id, Map<String, Object?> fields) {
      final c = Change(device: 'a', seq: records.count('a') + 1, at: 1000 + log.length, kind: kind, id: id, fields: fields);
      log.add(c);
      records.add([c]);
    }

    for (var i = 0; i < 700; i++) {
      final n = by.nextInt(40), when = '2027-01-${'${1 + by.nextInt(28)}'.padLeft(2, '0')}T10:00:${'${by.nextInt(60)}'.padLeft(2, '0')}Z';
      switch (by.nextInt(9)) {
        case 0 || 1 || 2:
          put('note', 'n$n', {'title': 'T$i', 'text': 'Words $i', 'modified': when, if (by.nextBool()) 'place': 'nwtsty|0|0|0|1|${1 + n}|3', if (by.nextBool()) 'mark': 'm${by.nextInt(20)}'});
        case 3:
          put('note', 'n$n', {'gone': by.nextInt(3) > 0});
        case 4:
          put('mark', 'm${by.nextInt(20)}', {'colour': 1 + by.nextInt(6), 'gone': by.nextInt(4) == 0});
        case 5:
          put('tagged', 'n$n|Talks', {'on': true, 'gone': by.nextBool()});
        case 6:
          put('tag', 'Talks', {'gone': by.nextInt(4) == 0});
        case 7:
          put('page', 'p${by.nextInt(9)}', {'title': 'P$i', 'text': 'x', 'modified': when, 'gone': by.nextInt(5) == 0});
        case _:
          put('setting', by.nextBool() ? 'from:a' : 'x', {'name': 'Device ${by.nextInt(3)}'});
      }
      // What's being written shows before it's kept, and leaves nothing behind.
      if (i % 5 == 0) {
        final soon = records.soon([(kind: 'note', id: 'n$n', fields: {'text': 'Soon $i', 'gone': false})], 'a', primary: true);
        expect(Study.from(soon).notes.firstWhere((x) => x.id == 'n$n').text, 'Soon $i');
      }
      final quick = all(Study.from(records)), anew = all(Study.from(Records()..add(log)));
      expect(quick, anew, reason: 'after change $i');
      expect(all(Study.from(records)), quick);
    }
  });

  test('thousands of changes of two devices go in at once, in any order', () {
    final log = <Change>[], seen = <String, int>{};
    for (var i = 0; i < 6000; i++) {
      final d = (i ~/ 3).isEven ? 'a' : 'b', n = (seen[d] ?? 0) + 1;
      log.add(Change(device: d, seq: n, at: i, kind: 'note', id: 'x${i % 900}', fields: {'text': 'Words $i'}, seen: {...seen}..remove(d)));
      seen[d] = n;
    }
    final right = Records()..add(log), w = Stopwatch()..start(), mixed = Records();
    expect(mixed.add([...log]..shuffle(Random(3))), hasLength(6000));
    expect((mixed.digest, mixed.waiting.length), (right.digest, 0));
    // It was one round per change: seconds here, minutes on an old tablet.
    expect(w.elapsedMilliseconds, lessThan(2000));
  });

  test('the check that is worked out in bites is the same, also when something changes in between', () async {
    final r = Records();
    for (var i = 1; i <= 9000; i++) {
      r.add([Change(device: 'a', seq: i, at: i, kind: 'note', id: 'x$i', fields: {'title': 'T$i', 'text': 'Some made-up words ' * 9})]);
    }
    final soon = r.digestBeside();
    await Future<void>.delayed(const Duration(milliseconds: 6));
    r.add([const Change(device: 'a', seq: 9001, at: 1, kind: 'note', id: 'x5', fields: {'text': 'Other'})]);
    final (:seen, :digest) = await soon;
    expect((seen['a'], digest), (9001, r.digest));
  });
}
