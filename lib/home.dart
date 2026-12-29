import 'dart:io';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'backups.dart';
import 'book_map.dart';
import 'chapter.dart';
import 'jw/place.dart';
import 'look.dart';
import 'note_search.dart';
import 'pages.dart';
import 'parts.dart';
import 'publications.dart';

/// Library, Pages and Backups. In the Library on a wide window, the book map
/// and a chapter sit side by side; search takes the map's place.
class Home extends StatefulWidget {
  const Home({super.key, required this.ark, this.opened});
  final Ark ark;
  final File? opened;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool _searching = false;
  int _tab = 0;
  Spot? _at;
  final _body = GlobalKey(); // so turning or resizing keeps what's open

  @override
  void initState() {
    super.initState();
    widget.ark.native.listen(_incoming);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _incoming();
      final f = widget.opened;
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (mounted) await takeBackup(context, widget.ark, bytes);
    });
  }

  /// A backup shared to Ark, or opened with it.
  Future<void> _incoming() async {
    try {
      final bytes = await widget.ark.native.incoming();
      if (bytes != null && mounted) await takeBackup(context, widget.ark, bytes);
    } catch (_) {
      if (mounted) say(context, 'The shared file couldn\'t be read. Try sharing it again.');
    }
  }

  Spot _first() {
    final n = widget.ark.study.notes.where((n) => n.chapter != null).firstOrNull;
    return n == null ? const Spot(1, 1) : Spot(n.book!, n.chapter!, verse: n.verse);
  }

  void _open(Spot spot, bool wide) {
    setState(() => _at = spot);
    if (!wide) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChapterPage(ark: widget.ark, start: spot)));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), wide = box.maxWidth >= 840, questions = widget.ark.questions.length;
        final icons = [
          (Icons.menu_book_outlined, Icons.menu_book, 'Library', 0),
          (Icons.description_outlined, Icons.description, 'Pages', 0),
          (Icons.sync_outlined, Icons.sync, 'Backups', questions),
        ];
        Widget icon(IconData i, int n) => Badge(isLabelVisible: n > 0, label: Text('$n'), child: Icon(i));
        final body = KeyedSubtree(key: _body, child: switch (_tab) {
          0 => _library(look, wide, wide ? box.maxWidth - 81 : box.maxWidth),
          1 => Pages(ark: widget.ark),
          _ => Backups(ark: widget.ark),
        });
        void go(int t) => setState(() => _tab = t);
        return PopScope(
          canPop: _tab == 0 && !_searching,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) setState(() => _tab == 0 ? _searching = false : _tab = 0);
          },
          child: wide
              ? Row(children: [
                  NavigationRail(
                    minWidth: 80,
                    scrollable: true,
                    backgroundColor: look.soft,
                    labelType: NavigationRailLabelType.all,
                    selectedIndex: _tab,
                    onDestinationSelected: go,
                    destinations: [for (final (off, on, name, n) in icons) NavigationRailDestination(icon: icon(off, n), selectedIcon: icon(on, n), label: Text(name))],
                  ),
                  Container(width: 1, color: look.line),
                  Expanded(child: body),
                ])
              : Scaffold(
                  body: body,
                  bottomNavigationBar: NavigationBar(
                    height: 64,
                    backgroundColor: look.soft,
                    selectedIndex: _tab,
                    onDestinationSelected: go,
                    destinations: [for (final (off, on, name, n) in icons) NavigationDestination(icon: icon(off, n), selectedIcon: icon(on, n), label: name)],
                  ),
                ),
        );
      });

  Widget _library(Look look, bool wide, double width) {
    final ark = widget.ark, study = ark.study, at = _at ??= _first();
    void push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    final below = [
      if (study.notes.isEmpty && study.marks.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 18, 6, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Nothing here yet. Bring in a backup from JW Library to fill it.', style: TextStyle(fontSize: 15, height: 1.45, color: look.ink)),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => setState(() => _tab = 2), child: const Text('Go to Backups')),
          ]),
        ),
      if (study.publications.isNotEmpty) const _Flush(Heading('Publications')),
      for (final p in study.publications) _Flush(Line(title: publicationName(p.key), under: holds(p.notes, p.marks), onTap: () => push(PublicationPage(ark: ark, publication: p.key)))),
      const _Flush(Heading('Also')),
      _Flush(Line(title: 'Notes on their own', under: holds(study.loose.length, 0), onTap: () => push(PublicationPage(ark: ark)))),
      if (study.bookmarks.isNotEmpty) const _Flush(Heading('Bookmarks')),
      for (final b in study.bookmarks)
        _Flush(Line(
          icon: Icons.bookmark_outline,
          title: b.title,
          under: b.at.isBible ? b.snippet : [publicationName(b.at.publication), if (b.snippet.isNotEmpty) b.snippet].join(', '),
          onTap: () {
            if (b.at.isBible && b.at.chapter != null) return _open(Spot(b.at.book!, b.at.chapter!, verse: b.verse), wide);
            if (b.at.document case final int id) ark.native.document(id);
          },
        )),
    ];
    final left = Scaffold(
      appBar: _searching
          ? null
          : AppBar(title: const Text('Ark'), actions: [
              IconButton(tooltip: 'Search notes', icon: const Icon(Icons.search), onPressed: () => setState(() => _searching = true)),
              const SizedBox(width: 4),
            ]),
      body: _searching
          ? NoteSearch(ark: ark, onClose: () => setState(() => _searching = false), onOpen: (p) => _open(p, wide))
          : BookMap(study: study, selected: wide ? at.book : null, below: below, onOpen: (b) => _open(Spot(b, study.opensAt(b)), wide)),
    );
    // The same shape either way, so resizing the window keeps the search.
    return Row(children: [
      SizedBox(key: const ValueKey('left'), width: wide ? (width * .38).clamp(340, 480) : width, child: left),
      if (wide)
        Column(children: [
          Container(width: 1, height: kToolbarHeight + MediaQuery.paddingOf(context).top, color: look.bar),
          Expanded(child: Container(width: 1, color: look.line)),
        ]),
      if (wide) Expanded(child: ChapterPage(key: ValueKey(at), ark: ark, start: at)),
    ]);
  }
}

/// The map has its own margin; these lines bring theirs.
class _Flush extends StatelessWidget {
  const _Flush(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Transform.translate(offset: const Offset(-18, 0), child: SizedBox(width: double.infinity, child: child));
}
