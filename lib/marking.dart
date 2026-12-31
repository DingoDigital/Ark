import 'ark.dart' show Ark;
import 'recount.dart' show OldWords;
import 'vault/change.dart' show Record;
import 'vault/vault.dart' show Edit;

/// The words of one verse or paragraph, as a backup has them: [1 for a
/// paragraph or 2 for a verse, its number, first word, last word].
typedef Words = List<Object?>;

/// What a new highlight changes. Whether JW Library takes two highlights on one
/// word isn't known, so the new one takes its words from the old: those keep the rest, and
/// one that's covered whole becomes the new one, with its notes still on it.
///
/// [solid] tells for each word of a verse or paragraph whether it has letters:
/// a comma alone isn't kept.
({List<Edit> edits, String id}) marking({required Iterable<Record> marks, required String place, required List<Words> words, required int colour, Map<int, List<bool>> solid = const {}, Iterable<Record> notes = const []}) {
  final edits = <Edit>[];
  String? id;
  bool worth(int block, int from, int? to) {
    final s = solid[block];
    return s == null ? to == null || from <= to : from < s.length && s.sublist(from, to == null || to >= s.length ? s.length : to + 1).contains(true);
  }

  for (final m in marks) {
    if (m.gone || m['place'] != place) continue;
    final left = <Words>[], tails = <Words>[];
    var touched = false;
    for (final w in (m['words'] as List?) ?? const []) {
      final [type, block, a, b] = w as List;
      final from = a as int? ?? 0, to = b as int?;
      final over = words.where((n) => n[0] == type && n[1] == block && (n[3]! as int) >= from && (to == null || (n[2]! as int) <= to)).firstOrNull;
      if (over == null) {
        left.add(w);
        continue;
      }
      touched = true;
      final start = over[2]! as int, end = over[3]! as int, head = from < start && worth(block as int, from, start - 1);
      if (head) left.add([type, block, from, start - 1]);
      if ((to == null || to > end) && worth(block! as int, end + 1, to)) (head ? tails : left).add([type, block, end + 1, to]);
    }
    if (!touched) continue;
    if (left.isNotEmpty) {
      edits.add((kind: 'mark', id: m.id, fields: {'words': left, 'resized': true, 'count': OldWords.newCount}));
      if (tails.isNotEmpty) edits.add((kind: 'mark', id: Ark.newId(), fields: {'colour': m['colour'], 'place': place, 'words': tails, 'count': OldWords.newCount}));
    } else if (id == null) {
      id = m.id;
    } else {
      edits.addAll(unmarking(m, notes));
    }
  }
  final reused = id != null, own = id ?? Ark.newId();
  edits.add((kind: 'mark', id: own, fields: {'colour': colour, 'words': words, 'count': OldWords.newCount, if (reused) 'resized': true else 'place': place}));
  return (edits: edits, id: own);
}

/// Takes a highlight away. Its notes stay on the verse, in the same colour.
List<Edit> unmarking(Record mark, Iterable<Record> notes) => [
      (kind: 'mark', id: mark.id, fields: {'gone': true}),
      for (final n in notes)
        if (!n.gone && n['mark'] == mark.id) (kind: 'note', id: n.id, fields: {'tint': mark['colour']}),
    ];
