import 'package:flutter/material.dart';

import 'ark.dart';
import 'chapter.dart' show NoteText;
import 'book_map.dart' show holds;
import 'editor.dart';
import 'jw/place.dart';
import 'look.dart';
import 'parts.dart';
import 'study.dart';

/// Everything on one publication, document by document. With no [publication]:
/// the notes that belong nowhere.
class PublicationPage extends StatelessWidget {
  const PublicationPage({super.key, required this.ark, this.publication});
  final Ark ark;
  final String? publication;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final study = ark.study, look = Look.of(context);
          final notes = publication == null ? study.loose : study.notes.where((n) => n.book == null && n.at?.publication == publication).toList();
          final docs = <String>{for (final n in notes) n.at?.key ?? '', if (publication != null) ...study.elsewhere.keys.where((k) => Place.parse(k).publication == publication)}.toList()
            ..sort((a, b) => _doc(a).compareTo(_doc(b)));
          void open([Note? n]) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NoteEditor(ark: ark, note: n)));
          return Scaffold(
            appBar: AppBar(title: Text(publication == null ? 'On their own' : publicationName(publication!))),
            floatingActionButton: publication == null ? FloatingActionButton.extended(heroTag: null, onPressed: open, icon: const Icon(Icons.add), label: const Text('New note')) : null,
            body: Narrow(bottom: publication == null ? 96 : 24, children: [
              for (final d in docs) ...[
                if (d.isNotEmpty)
                  Row(children: [
                    Expanded(child: Heading(study.titles[d] ?? 'Part ${docs.indexOf(d) + 1}')),
                    if (Place.parse(d).document case final int id) IconButton(tooltip: 'Open in JW Library', icon: const Icon(Icons.open_in_new), color: look.accent, onPressed: () => ark.native.document(id)),
                    const SizedBox(width: 8),
                  ]),
                if ((study.elsewhere[d] ?? 0) > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(holds(0, study.elsewhere[d]!), style: TextStyle(fontSize: 13, color: look.quiet))),
                for (final n in notes.where((n) => (n.at?.key ?? '') == d).toList()..sort((a, b) => d.isEmpty ? 0 : (a.paragraph ?? 0).compareTo(b.paragraph ?? 0)))
                  InkWell(
                    onTap: () => open(n),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(width: 5, height: 26, margin: const EdgeInsets.only(right: 13), decoration: BoxDecoration(color: look.mark(n.colour), borderRadius: BorderRadius.circular(2))),
                        Expanded(child: NoteText(note: n)),
                      ]),
                    ),
                  ),
              ],
            ]),
          );
        },
      );

  static int _doc(String k) => k.isEmpty ? 0 : Place.parse(k).document ?? 0;
}
