import 'package:flutter/material.dart';

import 'ark.dart';
import 'editor.dart' show colourNames;
import 'look.dart';
import 'note_search.dart' show dayName;
import 'parts.dart';
import 'vault/change.dart';

/// Things two devices changed apart, one question each.
class Questions extends StatelessWidget {
  const Questions({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final look = Look.of(context), all = ark.questions;
          return Scaffold(
            appBar: AppBar(title: const Text('Questions')),
            body: all.isEmpty
                ? Center(child: Text('All answered.', style: TextStyle(fontSize: 15, color: look.quiet)))
                : Narrow(children: [
                    Padding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 0), child: Text('These were changed on two devices. Tap the version to keep.', style: TextStyle(fontSize: 15, height: 1.45, color: look.ink))),
                    for (final c in all) _question(context, look, c),
                  ]),
          );
        },
      );

  Widget _question(BuildContext context, Look look, Conflict c) {
    final r = c.record, note = r.kind == 'note' ? ark.study.notes.where((n) => n.id == r.id).firstOrNull : null;
    final title = '${r['title'] ?? ''}'.isNotEmpty ? '${r['title']}' : note?.title ?? '';
    final what = switch (c.field) {
      'gone' => 'Deleted on one device, changed on another',
      'title' => 'The title',
      'text' => 'The words',
      'colour' => 'The colour',
      'section' => 'The section',
      _ => 'Where it belongs',
    };
    final texts = c.field == 'text' ? {for (final h in c.choices) '${h.value ?? ''}'}.where((t) => t.trim().isNotEmpty).toList() : const <String>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Heading([note?.place ?? (r.kind == 'mark' ? 'A highlight' : 'A page'), if (title.isNotEmpty) title].join(', ')),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(what, style: TextStyle(fontSize: 15, color: look.ink))),
      if (c.field == 'gone') ...[
        _choice(look, 'Keep it${'${r['text'] ?? ''}'.isEmpty ? '' : '\n${r['text']}'}', '', () => ark.settle(c, false)),
        _choice(look, 'Delete it', _who(c.choices.first), () => ark.settle(c, true)),
      ] else
        for (final h in _distinct(c.choices)) _choice(look, _show(c.field, h.value), _who(h), () => ark.settle(c, h.value), colour: c.field == 'colour' ? h.value as int? : null),
      if (texts.length > 1) _choice(look, 'Keep both, one after the other', '', () => ark.settle(c, texts.join('\n\n'))),
    ]);
  }

  static List<Held> _distinct(List<Held> all) {
    final seen = <String>{};
    return [for (final h in all) if (seen.add(canonical(h.value))) h];
  }

  String _who(Held h) => '${ark.nameOf(h.from.device)}, ${dayName(DateTime.fromMillisecondsSinceEpoch(h.from.at), DateTime.now())}';

  static String _show(String field, Object? v) => switch (field) {
        'colour' when v is int && v >= 1 && v <= 6 => colourNames[v - 1],
        'title' || 'text' || 'section' => '${v ?? ''}'.isEmpty ? '(empty)' : '$v',
        _ => v == null ? 'Nothing' : 'This version',
      };

  Widget _choice(Look look, String text, String who, VoidCallback pick, {int? colour}) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
        child: Material(
          color: look.soft,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: pick,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (colour != null) Padding(padding: const EdgeInsets.only(right: 12), child: Container(width: 24, height: 24, decoration: BoxDecoration(color: look.mark(colour), borderRadius: BorderRadius.circular(5)))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(text, style: TextStyle(fontFamily: serif, fontSize: 17, height: 1.4, color: look.ink)),
                    if (who.isNotEmpty) Text(who, style: TextStyle(fontSize: 12, height: 1.6, color: look.quiet)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Deleted notes and pages.
class Bin extends StatelessWidget {
  const Bin({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final look = Look.of(context), all = ark.bin;
          return Scaffold(
            appBar: AppBar(title: const Text('Bin')),
            body: all.isEmpty
                ? Center(child: Text('Nothing deleted.', style: TextStyle(fontSize: 15, color: look.quiet)))
                : ListView(children: [
                    for (final (:record, when: day) in all)
                      Line(
                        title: '${record['title'] ?? ''}'.isNotEmpty ? '${record['title']}' : '${record['text'] ?? 'No title'}'.split('\n').first,
                        under: '${record.kind == 'page' ? 'Page' : 'Note'}, deleted ${dayName(day, DateTime.now())}',
                        end: TextButton(onPressed: () => ark.bringBack(record), child: const Text('Bring back')),
                      ),
                  ]),
          );
        },
      );
}
