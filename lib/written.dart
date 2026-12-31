import 'package:flutter/material.dart';

import 'ark.dart';
import 'bubble.dart' show noteName;
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'scripture.dart';
import 'study.dart';

// Everything that's written about one verse, wherever it is.

/// "Mentioned in 3 notes", or in the one by its name. [all] are [Note]s,
/// [Leaf]s and [Answer]s.
String mentionedIn(List<Object> all) {
  if (all.length == 1) return 'Mentioned in ${writtenName(all.single)}';
  final studies = all.every((o) => o is Leaf && !o.sticky), notes = all.every((o) => o is Note || o is Leaf && o.sticky);
  return 'Mentioned in ${all.length} ${studies ? 'studies' : notes ? 'notes' : 'places'}';
}

String writtenName(Object o) => switch (o) { final Note n => noteName(n), final Leaf p => p.name, final Answer _ => 'an answer of yours', _ => '' };

/// Opens the note, study or article it is.
void openWritten(BuildContext context, Object o) {
  final go = Go.of(context);
  switch (o) {
    case final Note n:
      go.note(n);
    case final Leaf p:
      p.sticky ? go.sticky(p) : go.page(p);
    case Answer(:final at) when at.document != null:
      go.document(at.publication, at.document!);
  }
}

Future<void> showWritten(BuildContext context, Ark ark, Place at, int verse) async {
  final o = await lift<Object>(context: context, width: 600, builder: (_) => _Written(ark: ark, book: at.book!, chapter: at.chapter!, verse: verse));
  if (o != null && context.mounted) openWritten(context, o);
}

class _Written extends StatelessWidget {
  const _Written({required this.ark, required this.book, required this.chapter, required this.verse});
  final Ark ark;
  final int book, chapter, verse;

  /// The words around where it's mentioned.
  static (String, String, String) _around(String text, Cite? c) {
    final t = text.replaceAll('\n', ' ');
    if (c == null) return (t.length > 180 ? '${t.substring(0, 180).trimRight()}…' : t, '', '');
    var from = c.start <= 70 ? 0 : t.lastIndexOf(' ', c.start - 60) + 1, to = c.end + 100 >= t.length ? t.length : t.indexOf(' ', c.end + 90);
    if (from < 0 || from > c.start) from = c.start;
    if (to < 0) to = t.length;
    return ('${from > 0 ? '…' : ''}${t.substring(from, c.start)}', t.substring(c.start, c.end), '${t.substring(c.end, to)}${to < t.length ? '…' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), quiet = TextStyle(fontSize: 14, height: 1.4, color: look.quiet), study = ark.study, now = DateTime.now();
    ark.mentions(book, chapter);
    DateTime? when(Object o) => switch (o) { final Note n => n.changed, final Leaf p => p.changed, _ => null };
    final here = [for (final n in study.notes) if (n.book == book && n.chapter == chapter && n.verse == verse) n];
    final all = <Object>[...here, ...study.elsewhereOn(book, chapter, verse)]..sort((a, b) => (when(b) ?? DateTime(1900)).compareTo(when(a) ?? DateTime(1900)));
    Widget line(Object o) {
      final at = when(o), its = here.contains(o), text = switch (o) { final Note n => n.text, final Leaf p => '${p.plain}\n${p.laid}', final Answer a => a.text, _ => '' };
      final cite = its ? null : citesIn(text).where((c) => c.book == book && c.chapter == chapter && c.has(verse)).firstOrNull;
      final (before, said, after) = _around(text.trimRight(), cite);
      final place = [
        switch (o) { final Note _ when its => 'On this verse', final Note n => n.where, final Leaf p => p.sticky ? 'Sticky note' : p.section.isEmpty ? 'Study' : p.section.replaceAll('/', ', '), final Answer a => study.titles[a.at.key] ?? publicationName(a.at.publication), _ => '' },
        if (at != null) dayName(at, now),
      ].where((s) => s.isNotEmpty).join(', ');
      return InkWell(
        onTap: () => Navigator.pop(context, o),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2, right: 14), child: Sign(switch (o) { final Note _ => Icons.edit_note_rounded, final Leaf p when p.sticky => Icons.push_pin_outlined, final Leaf _ => Icons.history_edu_rounded, _ => Icons.short_text_rounded }, tone: o is Note ? 1 : o is Leaf ? 0 : 3)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o is Answer ? 'Your answer' : writtenName(o), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
                Text(place, style: quiet.copyWith(fontSize: 13)),
                if ('$before$said$after'.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text.rich(TextSpan(children: [TextSpan(text: before), TextSpan(text: said, style: TextStyle(fontWeight: FontWeight.w700, color: look.accent)), TextSpan(text: after)]), maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.4, color: look.ink)),
                  ),
              ]),
            ),
          ]),
        ),
      );
    }

    var year = now.year;
    return ListView(shrinkWrap: true, padding: const EdgeInsets.only(top: 10, bottom: 16), children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text('${books[book - 1].name} $chapter:$verse', style: TextStyle(fontFamily: round, fontSize: 21, fontWeight: FontWeight.w800, color: look.ink))),
      Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('What you\'ve written about it, newest first', style: quiet)),
      for (final o in all) ...[
        if (when(o) case final d? when d.toLocal().year != year) Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 2), child: Text('${year = d.toLocal().year}', style: TextStyle(fontFamily: round, fontSize: 15, fontWeight: FontWeight.w800, color: look.quiet))),
        line(o),
      ],
    ]);
  }
}
