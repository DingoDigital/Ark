import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'parts.dart';
import 'passages.dart';
import 'reader/article.dart';
import 'reader/shelf.dart';
import 'study.dart';

/// A publication's cover, fetched when it comes into sight.
class Cover extends StatefulWidget {
  const Cover({super.key, required this.shelf, required this.publication, this.width = 56});
  final Shelf shelf;
  final String publication;
  final double width;
  static final _kept = <String, Uint8List>{};
  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  String get _key => widget.publication;

  @override
  void initState() {
    super.initState();
    if (Cover._kept[_key] == null) _get();
  }

  Future<void> _get() async {
    try {
      Cover._kept[_key] = await widget.shelf.cover(await widget.shelf.open(_key));
      if (Cover._kept.length > 60) Cover._kept.remove(Cover._kept.keys.first);
      if (mounted) setState(() {});
    } catch (_) {} // its name stands in for it
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), bytes = Cover._kept[_key], w = widget.width;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: w,
        height: w * 1.32,
        color: look.much,
        alignment: Alignment.center,
        child: bytes == null ? Icon(Icons.auto_stories_rounded, color: look.accent, size: w * .4) : Image.memory(bytes, width: w, height: w * 1.32, fit: BoxFit.cover, cacheWidth: (w * MediaQuery.devicePixelRatioOf(context)).round(), gaplessPlayback: true, excludeFromSemantics: true),
      ),
    );
  }
}

/// This week's meeting parts, found on jw.org and kept.
class ThisWeek extends StatefulWidget {
  const ThisWeek({super.key, required this.ark});
  final Ark ark;
  @override
  State<ThisWeek> createState() => _ThisWeekState();
}

class _ThisWeekState extends State<ThisWeek> {
  List<({String name, String publication, int document})>? _all;

  @override
  void initState() {
    super.initState();
    widget.ark.shelf.week(DateTime.now()).then((w) => mounted ? setState(() => _all = w) : null, onError: (_) => mounted ? setState(() => _all = const []) : null);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), all = _all, now = DateTime.now(), monday = now.subtract(Duration(days: now.weekday - 1)), sunday = monday.add(const Duration(days: 6));
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [const Heading('This week', flush: true), Text('${dayMonth(monday)} to ${dayMonth(sunday)}', style: TextStyle(fontSize: 13, color: look.quiet))])),
        if (all == null)
          Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 14), child: Text('Looking on jw.org…', style: TextStyle(fontSize: 14, color: look.quiet)))
        else if (all.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 14), child: Text('Shows the workbook and Watchtower study when there\'s a connection.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)))
        else
          for (final w in all) Line(icon: w.publication.startsWith('mwb') ? Icons.co_present_rounded : Icons.auto_stories_rounded, title: w.name, end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => Go.of(context).document(w.publication, w.document)),
      ]),
    );
  }
}

const _short = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String dayMonth(DateTime d) => '${d.day} ${_short[d.month - 1]}';

/// Publications: this week, magazines, books, and those that hold notes.
class LibraryPage extends StatelessWidget {
  const LibraryPage({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final now = DateTime.now(), held = {for (final p in ark.study.publications) p.key: p};
          String month(String symbol, int back) {
            final d = DateTime(now.year, now.month - back);
            return '$symbol|${d.year}${'${d.month}'.padLeft(2, '0')}00';
          }

          final books = [for (final (s, _) in shelfBooks) '$s|0', 'es${now.year % 100}|0'];
          final rows = [
            ('Watchtower, study edition', [for (var b = 0; b < 14; b++) month('w', b)]),
            ('Life and Ministry Workbook', [for (var b = -1; b < 13; b++) if (DateTime(now.year, now.month - b).month.isOdd) month('mwb', b)]),
          ];
          final shown = {...books, for (final r in rows) ...r.$2}, other = [for (final p in ark.study.publications) if (!shown.contains(p.key)) p.key];
          return Scaffold(
            appBar: AppBar(title: const Text('Library')),
            body: ListView(padding: const EdgeInsets.only(bottom: 28), children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: ThisWeek(ark: ark)))),
              for (final (name, all) in rows) ...[
                Heading(name),
                SizedBox(
                  height: 168 + MediaQuery.textScalerOf(context).scale(40),
                  child: ListView.builder(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: all.length, itemBuilder: (context, i) => SizedBox(width: 128, child: _Book(ark: ark, publication: all[i], name: _issue(all[i]), held: held[all[i]]))),
                ),
              ],
              const Heading('Books and brochures'),
              _grid(context, books, held),
              if (other.isNotEmpty) const Heading('Also in your notes'),
              if (other.isNotEmpty) _grid(context, other, held),
            ]),
          );
        },
      );

  static String _issue(String key) => publicationName(key).split(', ').last;

  Widget _grid(BuildContext context, List<String> keys, Map<String, ({String key, int notes, int marks})> held) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, mainAxisExtent: 176 + MediaQuery.textScalerOf(context).scale(56)),
          itemCount: keys.length,
          itemBuilder: (context, i) => _Book(ark: ark, publication: keys[i], name: shelfBooks.where((b) => '${b.$1}|0' == keys[i]).firstOrNull?.$2 ?? publicationName(keys[i]), held: held[keys[i]]),
        ),
      );
}

class _Book extends StatelessWidget {
  const _Book({required this.ark, required this.publication, required this.name, this.held});
  final Ark ark;
  final String publication, name;
  final ({String key, int notes, int marks})? held;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return InkWell(
      borderRadius: look.tileShape,
      onTap: () => Go.of(context).publication(publication),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cover(shelf: ark.shelf, publication: publication, width: 108),
          const SizedBox(height: 7),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
          if (held != null) Flexible(child: Text(holds(held!.notes, held!.marks), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, height: 1.4, color: look.quiet))),
        ]),
      ),
    );
  }
}

/// What's in one publication.
class VolumePage extends StatefulWidget {
  const VolumePage({super.key, required this.ark, required this.publication});
  final Ark ark;
  final String publication;
  @override
  State<VolumePage> createState() => _VolumePageState();
}

class _VolumePageState extends State<VolumePage> {
  Volume? _volume;
  String? _wrong;

  @override
  void initState() {
    super.initState();
    _get();
  }

  Future<void> _get() async {
    try {
      final v = await widget.ark.shelf.open(widget.publication);
      if (mounted) setState(() => _volume = v);
    } catch (e) {
      if (mounted) setState(() => _wrong = e is ShelfError ? e.message : 'This couldn\'t be opened.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ark,
        builder: (context, _) {
          final look = Look.of(context), study = widget.ark.study, v = _volume, name = publicationName(widget.publication);
          final known = <int, String>{
            for (final t in [...study.titles.keys, for (final n in study.notes) ?n.at?.key, ...study.elsewhere.keys].map(Place.parse))
              if (t.publication == widget.publication && t.document != null) t.document!: study.titles[t.key] ?? 'A part of it',
          };
          final all = v != null ? [for (final c in v.contents) (c.document, c.title)] : [for (final k in known.entries) (k.key, k.value)];
          return Scaffold(
            appBar: AppBar(title: Text(name)),
            body: Narrow(width: 860, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                child: Row(children: [
                  Cover(shelf: widget.ark.shelf, publication: widget.publication, width: 96),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(v?.name ?? name, style: TextStyle(fontFamily: serif, fontSize: 24, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
                      const SizedBox(height: 6),
                      Text(_wrong ?? (v == null ? 'Opening…' : 'Opens page by page, and stays here once read.'), style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Panel(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(children: [
                    if (all.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(v == null && _wrong == null ? 'Opening…' : 'Nothing to show yet.', style: TextStyle(color: look.quiet))),
                    for (final (id, title) in all)
                      () {
                        final notes = study.onDocument(id).length, marks = study.inDocuments[id]?.length ?? 0;
                        return Line(title: title, under: notes + marks == 0 ? null : holds(notes, marks), onTap: () => Go.of(context).document(widget.publication, id));
                      }(),
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}

/// One article, read here, with its highlights and notes.
class ArticlePage extends StatefulWidget {
  const ArticlePage({super.key, required this.ark, required this.publication, required this.document, this.paragraph});
  final Ark ark;
  final String publication;
  final int document;
  final int? paragraph;
  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends State<ArticlePage> {
  Volume? _volume;
  Article? _article;
  String? _wrong;

  @override
  void initState() {
    super.initState();
    _get();
  }

  Future<void> _get() async {
    setState(() => _wrong = null);
    try {
      final shelf = widget.ark.shelf, v = await shelf.open(widget.publication), a = await shelf.article(v, widget.document);
      if (!mounted) return;
      setState(() {
        _volume = v;
        _article = a;
      });
      widget.ark.reads(_at, _title);
      unawaited(shelf.tidy());
    } catch (e) {
      if (mounted) setState(() => _wrong = e is ShelfError ? e.message : 'This couldn\'t be opened.');
    }
  }

  /// JW Library's own name for this place where it's known, so notes join.
  Place get _at {
    final study = widget.ark.study;
    for (final k in [for (final n in study.notes) ?n.at?.key, ...study.elsewhere.keys, ...study.titles.keys]) {
      final p = Place.parse(k);
      if (p.document == widget.document) return p;
    }
    final [symbol, issue] = widget.publication.split('|');
    return Place(symbol: symbol, issue: int.parse(issue), language: 0, document: widget.document);
  }

  String get _title => _volume?.contents.where((c) => c.document == widget.document).firstOrNull?.title ?? _article?.title ?? widget.ark.study.titles[_at.key] ?? publicationName(widget.publication);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ark,
        builder: (context, _) {
          final ark = widget.ark, study = ark.study, a = _article, at = _at, title = _title;
          final notes = study.onDocument(widget.document), marks = study.inDocuments[widget.document] ?? const <Mark>[];
          final pids = {for (final b in a?.blocks ?? const <Block>[]) ?b.pid};
          Put put(int? pid) => Put(at, block: pid == null ? null : [1, pid], title: title);
          var hidden = 0;
          final v = _volume;
          return Scaffold(
            appBar: AppBar(title: Text(title), actions: [
              IconButton(tooltip: 'Open in JW Library', icon: const Icon(Icons.open_in_new_rounded), onPressed: () => ark.native.document(widget.document)),
              const SizedBox(width: 10),
            ]),
            body: a == null && _wrong == null
                ? const Empty('Opening…')
                : Passages(
                    key: ValueKey(a == null),
                    ark: ark,
                    target: widget.paragraph,
                    asides: a?.asides ?? const {},
                    onPage: (p) => Go.of(context).page(p),
                    top: [
                      if (_wrong != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 0, 14),
                          child: Panel(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_wrong!, style: const TextStyle(fontSize: 15, height: 1.45)),
                              const SizedBox(height: 12),
                              Wrap(spacing: 8, runSpacing: 8, children: [FilledButton(onPressed: () => ark.native.document(widget.document), child: const Text('Open in JW Library')), OutlinedButton(onPressed: _get, child: const Text('Try again'))]),
                            ]),
                          ),
                        ),
                    ],
                    all: [
                      Passage(
                        id: 0,
                        addLabel: 'Note on this article',
                        put: put(null),
                        // With the text here, notes on a part it doesn't have still show.
                        notes: [for (final n in notes) if (n.paragraph == null || (a != null && !pids.contains(n.paragraph))) n],
                      ),
                      if (a == null)
                        for (final pid in {for (final n in notes) ?n.paragraph, for (final m in marks) m.verse}.toList()..sort())
                          Passage(id: pid, name: 'Paragraph $pid', bars: 40, put: put(pid), marks: marks.where((m) => m.verse == pid).toList(), notes: notes.where((n) => n.paragraph == pid).toList())
                      else
                        for (final b in a.blocks)
                          Passage(
                            id: b.pid ?? --hidden,
                            block: b,
                            number: b.number,
                            name: b.number == null ? 'This part' : 'Paragraph ${b.number}',
                            put: b.pid == null ? null : put(b.pid),
                            marks: marks.where((m) => m.verse == b.pid).toList(),
                            notes: b.pid == null ? const [] : notes.where((n) => n.paragraph == b.pid).toList(),
                            picture: b.picture == null || v == null ? null : _Picture(shelf: ark.shelf, volume: v, src: b.picture!, about: b.about),
                          ),
                    ],
                  ),
          );
        },
      );
}

class _Picture extends StatefulWidget {
  const _Picture({required this.shelf, required this.volume, required this.src, required this.about});
  final Shelf shelf;
  final Volume volume;
  final String src, about;
  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    widget.shelf.picture(widget.volume, widget.src).then((b) => mounted ? setState(() => _bytes = b) : null, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => _bytes == null
      ? const SizedBox.shrink()
      : Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 420), child: ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(_bytes!, semanticLabel: widget.about, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink()))),
        );
}
