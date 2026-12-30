import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'audio.dart' show clock, megabytes;
import 'bookmarks.dart';
import 'follow.dart';
import 'go.dart';
import 'jw/backup.dart';
import 'jw/place.dart';
import 'look.dart';
import 'parts.dart';
import 'study.dart';

/// Everything Ark holds, counted, and what no other screen shows: playlists,
/// favourites, every typed answer and every bookmark.
class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key, required this.ark});
  final Ark ark;
  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

enum _Part { playlists, answers, bookmarks, favourites, highlights, files }

class _BrowsePageState extends State<BrowsePage> {
  Extras? _more;

  /// The playlists of all devices together, and what they were made from.
  List<({String name, List<PlaylistItem> items})>? _lists;
  int _listsOf = -1;
  String? _from, _read, _wrong;
  var _part = _Part.playlists;
  final _open = <String>{};
  Ark get ark => widget.ark;

  /// The last backup of the device that was picked, once it changes.
  void _load() {
    // Also counts pictures that came in.
    final turn = Object.hashAll([for (final k in const ['list', 'listed', 'media']) for (final r in ark.records.of(k)) (r.id, r.turn), ark.filesIn]);
    if (_listsOf != turn) {
      _listsOf = turn;
      ark.playlists().then((l) => mounted && _listsOf == turn ? setState(() => _lists = l) : null).ignore();
    }
    final all = ark.sources, s = all.where((s) => s.id == _from).firstOrNull ?? all.firstOrNull;
    if (s == null || _read == s.raw) return;
    _read = s.raw;
    ark.extras(s).then((e) => mounted && _read == s.raw ? setState(() => (_more = e, _wrong = null)) : null, onError: (_) => mounted ? setState(() => _wrong = 'That backup couldn\'t be read.') : null);
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          _load();
          final look = Look.of(context), study = ark.study, sources = ark.sources, more = _more;
          final counts = {_Part.playlists: _lists?.length ?? 0, _Part.answers: _answers(study), _Part.bookmarks: study.bookmarks.length, _Part.favourites: more?.favourites.length ?? 0, _Part.highlights: _marks(study).length, _Part.files: more?.files.length ?? 0};
          return Scaffold(
            appBar: AppBar(title: const Text('Browse')),
            body: Narrow(width: 860, children: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 14), child: _stats(context, look, study, more)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (p, name, icon) in const [(_Part.playlists, 'Playlists', Icons.playlist_play_rounded), (_Part.answers, 'Typed answers', Icons.edit_outlined), (_Part.bookmarks, 'Bookmarks', Icons.bookmark_outline_rounded), (_Part.favourites, 'Favourites', Icons.star_outline_rounded), (_Part.highlights, 'Highlights', Icons.border_color_outlined), (_Part.files, 'Files', Icons.image_outlined)])
                    Pill(counts[p]! > 0 ? '$name ${counts[p]}' : name, icon: icon, on: _part == p, onTap: () => setState(() => _part = p)),
                ]),
              ),
              if (sources.length > 1 && !_own)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Segments<String>(all: [for (final s in sources) (s.id, s.name, null)], chosen: _from ?? sources.first.id, onPick: (id) => setState(() => _from = id)),
                ),
              const SizedBox(height: 14),
              ..._shown(context, look, study, more, sources.isEmpty),
            ]),
          );
        },
      );

  Widget _stats(BuildContext context, Look look, Study study, Extras? more) {
    final tab = Go.of(context).tab, marks = _marks(study), of = <int, int>{};
    for (final m in marks) {
      of[m.$2] = (of[m.$2] ?? 0) + 1;
    }
    final pages = study.pages.where((p) => !p.sticky).length, sticky = study.pages.length - pages;
    final books = {for (final n in study.notes) ?n.book, for (final m in study.marks) m.book}.length;
    void part(_Part p) => setState(() => _part = p);
    final all = <(int, String, String, VoidCallback)>[
      (study.notes.length, 'note', 'notes', () => tab(Tab.notes)),
      (marks.length, 'highlight', 'highlights', () => part(_Part.highlights)),
      (pages, 'study', 'studies', () => tab(Tab.notes)),
      (sticky, 'sticky note', 'sticky notes', () => tab(Tab.notes)),
      (study.tags.length, 'tag', 'tags', () => Go.of(context).tags()),
      (study.bookmarks.length, 'bookmark', 'bookmarks', () => part(_Part.bookmarks)),
      (_lists?.length ?? 0, 'playlist', 'playlists', () => part(_Part.playlists)),
      (_answers(study), 'typed answer', 'typed answers', () => part(_Part.answers)),
      (ark.clips.length, 'recording', 'recordings', () => tab(Tab.audio)),
      (books, 'Bible book used', 'Bible books used', () => tab(Tab.bible)),
      (study.publications.length, 'publication used', 'publications used', () => tab(Tab.library)),
    ];
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(10) / 10, each = (box.maxWidth / (148 * scale)).floor().clamp(1, 4), w = box.maxWidth / each - .01;
          return Wrap(children: [
            for (final (n, one, many, tap) in all)
              SizedBox(
                width: w,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: tap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('$n', style: TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, color: n == 0 ? look.quiet : look.ink)),
                      Text(n == 1 ? one : many, style: TextStyle(fontSize: 14, color: look.quiet)),
                    ]),
                  ),
                ),
              ),
          ]);
        }),
        if (marks.isNotEmpty) ...[
          const SizedBox(height: 10),
          // The highlights by colour, each as long as its share.
          Semantics(
            label: 'Highlights by colour: ${[for (var c = 1; c <= 6; c++) if ((of[c] ?? 0) > 0) '${of[c]} ${colourNames[c - 1]}'].join(', ')}',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(height: 12, child: Row(spacing: 2, crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var c = 1; c <= 6; c++) if ((of[c] ?? 0) > 0) Expanded(flex: of[c]!, child: Tooltip(message: '${colourNames[c - 1]}: ${of[c]}', child: ColoredBox(color: look.dot(c))))])),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  /// What Ark takes in itself, whatever device it's from.
  bool get _own => const {_Part.playlists, _Part.answers, _Part.bookmarks, _Part.highlights}.contains(_part);
  static int _answers(Study study) => study.answers.values.fold(0, (n, all) => n + all.length);

  /// Each highlight once, however many verses it runs over: place and colour.
  List<(String, int, Place)> _marks(Study study) => [for (final r in ark.records.of('mark')) if ((r['words'] as List?)?.isNotEmpty ?? true) if (r['place'] case final String k) (r.id, r['colour'] as int? ?? 0, Place.parse(k))];

  List<Widget> _shown(BuildContext context, Look look, Study study, Extras? more, bool none) {
    Widget quiet(String t) => Padding(padding: const EdgeInsets.fromLTRB(30, 20, 30, 20), child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)));
    Widget panel(List<Widget> all) => Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Panel(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: all)));
    final own = _own;
    if (!own && none) return [quiet('This comes from JW Library\'s own backup. Bring one in on this device, in Settings, JW Library.')];
    if (!own && _wrong != null) return [quiet(_wrong!)];
    if (!own && more == null) return [quiet('Opening…')];
    switch (_part) {
      case _Part.playlists:
        final lists = _lists;
        if (lists == null) return [quiet('Opening…')];
        if (lists.isEmpty) return [quiet('No playlists yet. They come with a backup from JW Library.')];
        return [
          for (final p in lists)
            panel([
              Line(
                icon: Icons.playlist_play_rounded,
                title: p.name,
                under: p.items.length == 1 ? '1 item' : '${p.items.length} items',
                end: Icon(_open.contains(p.name) || lists.length == 1 ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: look.quiet),
                onTap: () => setState(() => _open.remove(p.name) ? null : _open.add(p.name)),
              ),
              if (_open.contains(p.name) || lists.length == 1) for (final i in p.items) _item(context, look, i),
            ]),
        ];
      case _Part.answers:
        if (study.answers.isEmpty) return [quiet('Nothing typed into publications yet.')];
        return [
          for (final all in study.answers.values)
            panel([
              Line(
                title: study.titles[all.first.at.key] ?? publicationName(all.first.at.publication),
                under: publicationName(all.first.at.publication),
                end: Icon(Icons.chevron_right_rounded, color: look.quiet),
                onTap: () => Go.of(context).document(all.first.at.publication, all.first.at.document!),
              ),
              for (final a in all)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
                  child: DecoratedBox(decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(12)), child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: SelectableText(a.text, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.4, color: look.ink)))),
                ),
            ]),
        ];
      case _Part.bookmarks:
        if (study.bookmarks.isEmpty) return [quiet('No bookmarks yet. The ribbon over a chapter or an article makes one.')];
        final by = <String, List<Bookmark>>{};
        for (final b in study.bookmarks) {
          (by[b.at.publication] ??= []).add(b);
        }
        return [
          for (final e in by.entries) ...[
            Heading(publicationName(e.key)),
            panel([
              for (final b in e.value)
                BookmarkLine(ark: ark, mark: b),
            ]),
          ],
        ];
      case _Part.favourites:
        if (more!.favourites.isEmpty) return [quiet('No favourites in this JW Library.')];
        return [
          panel([
            for (final (at, title) in more.favourites)
              Line(icon: Icons.star_rounded, title: title.isNotEmpty ? title : at.isBible ? putName(Put(at)) : publicationName(at.publication), under: title.isNotEmpty && at.symbol != null ? publicationName(at.publication) : null, onTap: at.symbol == null ? null : () => at.isBible ? Go.of(context).verse(at.book!, at.chapter ?? 1) : at.document == null ? Go.of(context).publication(at.publication) : Go.of(context).document(at.publication, at.document!)),
          ]),
        ];
      case _Part.highlights:
        final by = <(bool, int, String), int>{};
        for (final (_, _, at) in _marks(study)) {
          final k = at.isBible ? (true, at.book!, '') : (false, 0, at.publication);
          by[k] = (by[k] ?? 0) + 1;
        }
        if (by.isEmpty) return [quiet('No highlights yet.')];
        final all = by.entries.toList()..sort((a, b) => b.value.compareTo(a.value)), most = all.first.value;
        return [
          panel([
            for (final MapEntry(key: (bible, book, publication), value: n) in all.take(60))
              InkWell(
                onTap: () => bible ? Go.of(context).verse(book, study.opensAt(book)) : Go.of(context).publication(publication),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text(bible ? books[book - 1].name : publicationName(publication), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink))), Text('$n', style: TextStyle(fontSize: 14, color: look.quiet))]),
                    const SizedBox(height: 5),
                    FractionallySizedBox(widthFactor: n / most, child: Container(height: 5, decoration: BoxDecoration(color: look.fill, borderRadius: BorderRadius.circular(3)))),
                  ]),
                ),
              ),
          ]),
        ];
      case _Part.files:
        if (more!.files.isEmpty) return [quiet('No pictures or files in this backup.')];
        return [panel([for (final f in more.files) Line(icon: f.type.startsWith('image') ? Icons.image_outlined : f.type.startsWith('audio') ? Icons.audiotrack_rounded : f.type.startsWith('video') ? Icons.movie_outlined : Icons.insert_drive_file_outlined, title: f.name, under: megabytes(f.size))])];
    }
  }

  Widget _item(BuildContext context, Look look, PlaylistItem i) => InkWell(
        onTap: i.at?.symbol == null ? null : () => i.at!.isBible ? Go.of(context).verse(i.at!.book!, i.at!.chapter ?? 1) : i.at!.document == null ? Go.of(context).publication(i.at!.publication) : Go.of(context).document(i.at!.publication, i.at!.document!),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 74,
                height: 46,
                color: look.some,
                child: i.picture == null ? Icon(i.type.startsWith('audio') ? Icons.audiotrack_rounded : i.type.startsWith('image') ? Icons.image_outlined : Icons.play_arrow_rounded, color: look.accent) : Image.memory(i.picture!, fit: BoxFit.cover, cacheWidth: 222, excludeFromSemantics: true, errorBuilder: (_, _, _) => Icon(Icons.play_arrow_rounded, color: look.accent)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: look.ink)),
                if (i.length != null) Text(clock(i.length!), style: TextStyle(fontSize: 13, color: look.quiet)),
                if (i.trouble != null) Text(i.trouble!, style: TextStyle(fontSize: 13, color: look.quiet)),
              ]),
            ),
          ]),
        ),
      );
}
