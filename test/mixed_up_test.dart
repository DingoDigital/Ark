import 'dart:io';
import 'dart:math';

import 'package:ark/ark.dart';
import 'package:ark/copies.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/vault/change.dart';
import 'package:flutter_test/flutter_test.dart';

import 'safe_test.dart' show fresh, level;
import 'years.dart' show Library;

/// Undo, tags, bookmarks, colours and restores in any order on two devices:
/// what was undone is as it was, and both show the same in the end.
/// `FROM=1 TO=100 flutter test test/mixed_up_test.dart` does more.
Map<String, String> view(Ark a, {bool quiet = true}) {
  final r = a.records, out = <String, String>{};
  bool on(String k) => !(r[k]?.gone ?? true);
  for (final x in r.all) {
    if (x.gone || !const {'note', 'mark', 'tag', 'tagged', 'answer', 'bookmark', 'page'}.contains(x.kind)) continue;
    if (x.kind == 'tagged') {
      final i = x.id.indexOf('|');
      if (!on('note/${x.id.substring(0, i)}') || !on('tag/${x.id.substring(i + 1)}')) continue;
    }
    if (x.kind == 'mark' && (x['words'] as List).isEmpty) continue;
    final v = {...x.values}..removeWhere((k, v) => const {'modified', 'created', 'before', 'count', 'resized', 'moved', 'version', 'style', 'tint', 'on', 'gone', 'chosen'}.contains(k) || v == '');
    if (x.kind == 'note') {
      final m = r['mark/${v['mark']}'], words = m != null && !m.gone && (m['words'] as List).isNotEmpty;
      if (!words) v.remove('mark');
      v['colour'] = m != null && !m.gone ? m['colour'] : v['place'] == null ? 0 : x['tint'] ?? 0;
      if (v['block'] == null && '${v['place']}'.startsWith('nwtsty')) v['block'] = [2, 1];
    }
    if (x.kind == 'bookmark' && v.isEmpty) continue;
    out[x.key] = canonical(v);
  }
  return out;
}

String diff(Map<String, String> a, Map<String, String> b) => [for (final k in {...a.keys, ...b.keys}) if (a[k] != b[k]) '$k: ${a[k]} -> ${b[k]}'].join('\n');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final from = int.parse(Platform.environment['FROM'] ?? '1'), to = int.parse(Platform.environment['TO'] ?? '6');
  for (var seed = from; seed <= to; seed++) {
    test('everything mixed up, number $seed', () async {
      final dir = Directory.systemTemp.createTempSync('fuzz'), r = Random(seed), log = <String>[];
      final a = await fresh(dir, 'a'), b = await fresh(dir, 'b', a);
      await level(a, b);
      final jw = [Library('One', dir.path)..begin(), Library('Two', dir.path)..begin()];
      var day = DateTime.utc(2027, 2), n = 0;
      T pick<T>(List<T> l) => l[r.nextInt(l.length)];
      const places = [Place.verse(40, 5), Place.verse(45, 12), Place(symbol: 'w', issue: 20260100, language: 0, document: 2026242)];
      Put put() {
        final p = pick(places);
        return Put(p, block: r.nextInt(4) == 0 ? null : [p.isBible ? 2 : 1, 1 + r.nextInt(5)]);
      }
      Future<void> takeIn(int i, {bool must = false}) async {
        final got = await Ark.look(jw[i].file(day = day.add(const Duration(hours: 1)), const {}));
        await a.take(got, ours: i == 0, sure: true);
      }
      Future<void> settle(Ark x) async {
        while (x.records.conflicts.isNotEmpty) {
          final c = x.records.conflicts.first;
          await x.settle(c, c.choices.last.value);
        }
      }
      try {
        for (var step = 0; step < 60; step++) {
          final x = r.nextInt(4) == 0 ? b : a, notes = x.records.of('note').toList(), marks = [for (final m in x.records.of('mark')) if ((m['words'] as List).isNotEmpty) m], tags = [for (final t in x.records.of('tag')) t.id];
          final before = view(x);
          Future<void> Function()? undo;
          final what = r.nextInt(19);
          log.add('$step ${x == a ? 'a' : 'b'} $what');
          switch (what) {
            case 0 || 1:
              final p = pick(places), f = r.nextInt(9);
              final m = await x.highlight(Put(p), [[p.isBible ? 2 : 1, 1 + r.nextInt(3), f, f + r.nextInt(6)]], 1 + r.nextInt(6), keep: false);
              if (r.nextBool()) { final words = (x.records['mark/$m']!['words'] as List).first as List; await x.saveNote('n${++n}', title: 't$n', text: 'x$n', mark: m, put: Put(p, block: [words[0] as int, words[1] as int], mark: m)); }
            case 2:
              await x.saveNote('n${++n}', title: 't$n', text: 'x$n', colour: r.nextInt(7), put: r.nextInt(5) == 0 ? null : put(), add: {if (r.nextBool()) pick(['A', 'B', 'C'])});
            case 3 when notes.isNotEmpty: // colour, as the menu does
              final k = x.study.notes.firstWhere((e) => e.id == pick(notes).id, orElse: () => x.study.notes.first);
              await x.saveNote(k.id, colour: k.mark == null ? r.nextInt(7) : 1 + r.nextInt(6), mark: k.mark);
              log.add('  colour of ${k.id}');
            case 4 when notes.isNotEmpty: // move, as the menu does
              final k = x.study.notes[r.nextInt(x.study.notes.length)], m = marks.isNotEmpty && r.nextBool() ? pick(marks) : null, w = (m?['words'] as List?)?.first as List?;
              final to = m == null ? put() : Put(Place.parse(m['place'] as String), block: [w![0] as int, w[1] as int], mark: m.id, colour: m['colour'] as int);
              await x.saveNote(k.id, put: to, colour: k.mark == null || to.mark != null ? null : k.colour);
              log.add('  moved ${k.id} to ${to.place!.key} ${to.block} ${to.mark}');
            case 5 when notes.isNotEmpty:
              await x.saveNote(pick(notes).id, text: 'w${++n}');
            case 6 when notes.isNotEmpty:
              final k = pick(notes).id;
              await x.delete('note', k);
              undo = () => x.restore('note', k);
            case 7 when marks.isNotEmpty:
              await x.unmark(pick(marks).id);
            case 8 when tags.isNotEmpty:
              undo = await x.dropTag(pick(tags));
            case 9 when tags.isNotEmpty:
              final t = pick(tags), to = pick(['A', 'B', 'C', 'D', 'a']);
              if (t != to) undo = await x.renameTag(t, to);
              log.add('  $t to $to');
            case 10:
              await x.setBookmark('${Ark.filed(places.first).key} ${r.nextInt(2)}', x.bookmarkAt(put()));
            case 11 when x.records.of('bookmark').isNotEmpty:
              await x.dropBookmark(pick(x.records.of('bookmark').toList()).id);
            case 12:
              await x.saveAnswer(places.last, 'tt${r.nextInt(3)}', r.nextInt(4) == 0 ? '' : 'a${++n}');
            case 13: // go back to before some change, and maybe undo that
              final all = x.records.since(const {}), then = Records()..add(all.take(all.length - r.nextInt(min(30, all.length))));
              final e = [for (final e in backTo(x.records, then)) if (e.fields['gone'] != true || r.nextBool()) e];
              if (e.isNotEmpty) undo = await x.apply(e);
            case 14 when lately(x.records).any((d) => d.undo != null):
              final d = pick([for (final d in lately(x.records)) if (d.undo != null) d]);
              log.add('  lately ${d.record.key} ${d.what} ${d.undo!.fields}');
              undo = await x.apply([d.undo!]);
            case 15 when notes.isNotEmpty:
              await x.saveNote(pick(notes).id, add: {pick(['A', 'B', 'C'])}, drop: {if (tags.isNotEmpty) pick(tags)});
            case 16:
              await level(a, b);
              await settle(a);
              await level(a, b);
              if (view(a).toString().length != view(b).toString().length || diff(view(a), view(b)).isNotEmpty) fail('a and b differ: ${diff(view(a), view(b))}');
            case 17 || 18: // files for both JW Libraries, restored and taken in again
              await settle(a);
              for (var i = 0; i < 2; i++) {
                await takeIn(i);
                await settle(a);
                final f = await a.make(a.sources.firstWhere((s) => s.name == jw[i].name));
                await f.given();
                jw[i].restore(f.bytes);
                final was = view(a);
                if (r.nextBool()) jw[i].tidy();
                await takeIn(i);
                await settle(a);
                if (diff(was, view(a)) case final d when d.isNotEmpty) fail('restored in JW $i and taken in again: $d');
              }
            case _:
          }
          await x.keepBoth();
          if (undo != null && r.nextInt(3) > 0) {
            await undo();
            if (diff(before, view(x)) case final d when d.isNotEmpty) fail('undo of $what: $d');
          }
        }
      } catch (e) {
        fail('$seed: ${e is BackupError ? e.message : e is TestFailure ? e.message : e}\n   after ${log.skip(max(0, log.length - 14)).join('; ')}');
      } finally {
        for (final l in jw) { l.db.close(); }
        await a.close();
        await b.close();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        try { dir.deleteSync(recursive: true); } catch (_) {}
      }
    });
  }
}
