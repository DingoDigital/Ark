import 'marking.dart' show Words;
import 'reader/words.dart';
import 'vault/change.dart';
import 'vault/vault.dart' show Edit;

/// Until 0.14 Ark counted "1:6" as three words where JW Library counts one, so
/// what it marked after such a reference has numbers that are too high. This
/// puts them right, on the very words that were chosen. What a JW Library
/// numbered was always right and stays as it is. From 0.14 until 0.15.5 it also
/// took a time of day, "10:00", for one word, where JW Library counts three:
/// then the numbers are too low.

typedef Paragraph = ({String text, Apart? skip});

/// The highlights that may need it, by place.
class OldWords {
  OldWords(Records all) {
    final altered = <String>{};
    for (final c in all.since(const {})) {
      if (c.kind != 'mark') continue;
      final words = c.fields['words'];
      if (!c.device.contains('.')) {
        if (words is List && !right(c.fields['count'], c.fields['clock'])) (_ark[c.id] ??= {}).add(canonical(words));
        if (_jw.containsKey(c.id)) altered.add(c.id);
      } else if (words is List && !_ark.containsKey(c.id)) {
        (_jw[c.id] ??= []).addAll(words.cast<List<Object?>>());
      }
    }
    for (final id in _ark.keys) {
      final r = all['mark/$id'];
      if (r == null || r.gone || right(r['count'], r['clock']) || !_ark[id]!.contains(canonical(r['words'])) || '${r['place']}'.isEmpty) continue;
      // The words of a Bible verse have no such references in them.
      if ((r['words']! as List).any((w) => (w as List)[0] == 1)) (places['${r['place']}'] ??= []).add(r);
    }
    // What Ark left over of a JW Library highlight still ends where that did.
    for (final id in altered) {
      final at = all['mark/$id']?['place'];
      if (at is String) (_cut[at] ??= []).addAll(_jw[id]!);
    }
  }

  /// In a highlight's `count`: it was made counting the way JW Library does.
  static const newCount = 2;

  /// What a highlight made now says: both are put right.
  static const counted = {'count': newCount, 'clock': true};
  static bool right(Object? count, Object? clock) => count == newCount && clock == true;

  /// What a JW Library says of the mark [id], less words that Ark has put right
  /// since: one that restored Ark's file before that still has the old ones.
  static Map<String, Object?> Function(String key, Map<String, Object?> now) sift(Records all) {
    OldWords? old;
    return (key, now) => key.startsWith('mark/') && right(all[key]?['count'], all[key]?['clock']) && ((old ??= OldWords(all))._ark[key.substring(5)]?.contains(canonical(now['words'])) ?? false) ? ({...now}..remove('words')) : now;
  }

  final places = <String, List<Record>>{};
  final _ark = <String, Set<String>>{}, _jw = <String, List<List<Object?>>>{}, _cut = <String, List<List<Object?>>>{};

  /// What puts the highlights at [place] right, going by its [paragraphs].
  List<Edit> edits(String place, Map<int, Paragraph> paragraphs, Count count) {
    final out = <Edit>[];
    for (final r in places[place] ?? const <Record>[]) {
      final mine = _jw[r.id], old = r['count'] == newCount ? count.joined : count.old;
      var changed = false, sure = true;
      final words = <Words>[
        for (final w in (r['words']! as List).cast<List<Object?>>())
          () {
            final [type, block, a, b] = w;
            final p = paragraphs[block];
            if (type != 1 || p == null) {
              sure = sure && type != 1;
              return w;
            }
            final was = old.words(p.text, skip: p.skip), now = count.words(p.text, skip: p.skip);
            int? to(int? n, {required bool end}) {
              if (n == null || n < 0) return n;
              if ((mine ?? _cut[place] ?? const []).any((j) => j[1] == block && j[end ? 3 : 2] == n && (mine != null || end))) return n;
              if (n >= was.length) {
                sure = false;
                return n;
              }
              // One word then can be three now: from the first of them to the last.
              return end ? now.lastIndexWhere((x) => x.$1 < was[n].$2 && x.$2 > was[n].$1) : now.indexWhere((x) => x.$1 < was[n].$2 && x.$2 > was[n].$1);
            }

            final from = to(a as int?, end: false), till = to(b as int?, end: true);
            if ((from ?? 0) < 0 || from != null && till != null && till >= 0 && till < from) sure = false;
            changed = changed || from != a || till != b;
            return [type, block, from, till];
          }(),
      ];
      if (sure) out.add((kind: 'mark', id: r.id, fields: {...counted, if (changed) ...{'words': words, 'resized': true}}));
    }
    return out;
  }
}
