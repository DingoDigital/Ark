import 'package:flutter/material.dart';

import 'book_map.dart';
import 'chapter.dart';
import 'look.dart';
import 'note_search.dart';
import 'study.dart';

/// The Library. On a phone: the book map, and a tap opens a chapter. On a
/// wide window both sit side by side. Search takes the map's place.
class Home extends StatefulWidget {
  const Home({super.key, required this.study});
  final Study study;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool _searching = false;
  late Place _at = _first();

  Place _first() {
    final n = widget.study.notes.where((n) => n.chapter != null).firstOrNull;
    return n == null ? const Place(1, 1) : Place(n.book!, n.chapter!, verse: n.verse);
  }

  void _open(Place place, bool wide) {
    setState(() => _at = place);
    if (!wide) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChapterPage(study: widget.study, start: place)));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), wide = box.maxWidth >= 840;
        final left = Scaffold(
          appBar: _searching
              ? null
              : AppBar(title: const Text('Ark'), actions: [
                  IconButton(tooltip: 'Search notes', icon: const Icon(Icons.search), onPressed: () => setState(() => _searching = true)),
                  const SizedBox(width: 4),
                ]),
          body: _searching
              ? NoteSearch(study: widget.study, onClose: () => setState(() => _searching = false), onOpen: (p) => _open(p, wide))
              : BookMap(study: widget.study, selected: wide ? _at.book : null, onOpen: (b) => _open(Place(b, widget.study.opensAt(b)), wide)),
        );
        return PopScope(
          canPop: !_searching,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) setState(() => _searching = false);
          },
          // The same shape either way, so resizing the window keeps the search.
          child: Row(children: [
            SizedBox(key: const ValueKey('left'), width: wide ? (box.maxWidth * .36).clamp(380, 480) : box.maxWidth, child: left),
            if (wide)
              Column(children: [
                Container(width: 1, height: kToolbarHeight + MediaQuery.paddingOf(context).top, color: look.bar),
                Expanded(child: Container(width: 1, color: look.line)),
              ]),
            if (wide) Expanded(child: ChapterPage(key: ValueKey(_at), study: widget.study, start: _at)),
          ]),
        );
      });
}
