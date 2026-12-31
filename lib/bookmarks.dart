import 'package:flutter/material.dart';

import 'ark.dart';
import 'follow.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'study.dart';
import 'writing.dart' show TypeAhead, placesFor;

/// JW Library's own bookmarks: ten places in every publication, and in a
/// Bible. What's changed here goes along into the file for JW Library.

/// How a bookmark is called when it has no name.
String bookmarkName(Bookmark b) => b.title.isNotEmpty ? b.title : putName(Put(b.at, block: b.verse == null ? null : [2, b.verse!]));

void openBookmark(BuildContext context, Bookmark b) {
  final go = Go.of(context), at = b.at;
  if (at.isBible) return go.verse(at.book!, at.chapter ?? 1, b.verse);
  at.document == null ? go.publication(at.publication) : go.document(at.publication, at.document!, paragraph: b.paragraph);
}

/// One bookmark in a list, with what can be done to it behind the dots.
class BookmarkLine extends StatelessWidget {
  const BookmarkLine({super.key, required this.ark, required this.mark, this.onTap, this.here});
  final Ark ark;
  final Bookmark mark;
  final VoidCallback? onTap;

  /// The place that's open, if this bookmark can be moved to it.
  final Put? here;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    List<Object?> all() => [
          if (here != null) Opt(Icons.pin_drop_outlined, 'Move it to ${putName(here!)}', () => _move(context, here!)),
          Opt(Icons.edit_outlined, 'Rename', () async {
              final name = await askWords(context, 'Name of the bookmark', had: bookmarkName(mark), yes: 'Save');
              if (name != null) await ark.setBookmark(mark.id, {'title': name});
            }),
          Opt(Icons.drive_file_move_outlined, 'Move somewhere else', () async {
              final to = await pop<Put>(context: context, builder: (_) => _Where(ark: ark, from: mark));
              if (to != null && context.mounted) await _move(context, to);
            }),
          Opt(Icons.delete_outline_rounded, 'Delete', () async {
              final messenger = ScaffoldMessenger.of(context), a = ark, id = mark.id;
              await a.dropBookmark(id);
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: const Text('Bookmark deleted.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => a.setBookmark(id, const {}))));
            }, grave: true),
        ];
    return Held(title: () => bookmarkName(mark), all: all, child: Line(
      icon: Icons.bookmark_rounded,
      title: bookmarkName(mark),
      under: [if (mark.title.isNotEmpty && mark.title != putName(Put(mark.at, block: mark.verse == null ? null : [2, mark.verse!])) && mark.at.isBible) putName(Put(mark.at, block: mark.verse == null ? null : [2, mark.verse!])), if (mark.snippet.isNotEmpty) mark.snippet].join('\n'),
      onTap: onTap ?? () => openBookmark(context, mark),
      end: OptButton(tooltip: 'Change ${bookmarkName(mark)}', icon: Icons.more_vert_rounded, colour: look.quiet, all: all),
    ));
  }

  Future<void> _move(BuildContext context, Put to) async {
    final messenger = ScaffoldMessenger.of(context), was = {'place': mark.at.key, 'title': mark.title, 'snippet': mark.snippet, 'block': mark.block}, a = ark, id = mark.id;
    // A name of one's own stays; one that only said the place says the new one.
    final own = mark.title.isNotEmpty && mark.title != putName(Put(mark.at)) && mark.title != putName(Put(mark.at, block: mark.block)) && mark.title != (a.study.titles[mark.at.key] ?? '');
    await a.setBookmark(id, {...a.bookmarkAt(to), if (own) 'title': mark.title});
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Moved to ${putName(to)}.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => a.setBookmark(id, was))));
  }
}

/// Another place in the same publication.
class _Where extends StatelessWidget {
  const _Where({required this.ark, required this.from});
  final Ark ark;
  final Bookmark from;
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Move the bookmark'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TypeAhead(
              hint: from.at.isBible ? 'A chapter or verse' : 'An article',
              autofocus: true,
              icon: Icons.place_outlined,
              offers: (t) => [
                for (final (name, p) in placesFor(ark, t))
                  if (p is Put && p.place != null && (from.at.isBible ? p.place!.isBible : p.place!.publication == from.at.publication)) (name, p),
              ],
              onPick: (_, p) => Navigator.pop(context, p! as Put),
            ),
            const SizedBox(height: 12),
            Text(from.at.isBible ? 'Such as Romans 12 or Romans 12:2.' : 'Articles of ${publicationName(from.at.publication)} that Ark has met.', style: TextStyle(fontSize: 14, color: Look.of(context).quiet)),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
      );
}

/// The bookmark button over a chapter or an article.
class BookmarkButton extends StatelessWidget {
  const BookmarkButton({super.key, required this.ark, required this.here, this.verses = 0});
  final Ark ark;
  final Put here;

  /// How many verses there are to choose from, in a chapter.
  final int verses;

  @override
  Widget build(BuildContext context) {
    final on = ark.study.bookmarks.any((b) => _same(b.at, here.place!));
    return IconButton(tooltip: 'Bookmarks', icon: Swap(from: .5, child: Icon(on ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, key: ValueKey(on))), onPressed: () => lift<void>(context: context, width: 560, builder: (_) => Go.pass(context, _Ten(ark: ark, here: here, verses: verses))));
  }
}

/// The bookmark on this very verse or paragraph.
Bookmark? markedAt(Ark ark, Put p) => ark.study.bookmarks.where((b) => _same(b.at, p.place!) && b.block != null && b.block![1] == p.block?[1]).firstOrNull;

/// Bookmarks one verse or paragraph, or takes that off again. When all ten are
/// used, they're shown, to move one here.
Future<void> bookmarkHere(BuildContext context, Ark ark, Put p) async {
  final had = markedAt(ark, p);
  if (had != null) {
    await ark.dropBookmark(had.id);
    if (context.mounted) say(context, 'Bookmark taken off.', action: 'Undo', onAction: () => ark.setBookmark(had.id, const {}));
    return;
  }
  final used = {for (final b in ark.study.bookmarks) b.id}, free = [for (var i = 0; i < 10; i++) '${Ark.filed(p.place!).key} $i'].where((s) => !used.contains(s)).firstOrNull;
  if (free == null) return lift<void>(context: context, width: 560, builder: (_) => Go.pass(context, _Ten(ark: ark, here: p, verses: 0)));
  await ark.setBookmark(free, ark.bookmarkAt(p));
  if (context.mounted) say(context, '${putName(p)} is bookmarked.', action: 'Undo', onAction: () => ark.dropBookmark(free));
}

bool _same(Place a, Place b) => a.isBible ? a.book == b.book && a.chapter == b.chapter : a.document == b.document && a.document != null;

class _Ten extends StatefulWidget {
  const _Ten({required this.ark, required this.here, required this.verses});
  final Ark ark;
  final Put here;
  final int verses;
  @override
  State<_Ten> createState() => _TenState();
}

class _TenState extends State<_Ten> {
  int? _verse;
  Put get _here => _verse == null ? widget.here : Put(widget.here.place, block: [2, _verse!], title: widget.here.title);

  @override
  Widget build(BuildContext context) => Follow(
        to: widget.ark,
        builder: (context, _) {
          final ark = widget.ark, look = Look.of(context), publication = Ark.filed(widget.here.place!), all = {for (final b in ark.study.bookmarks) b.id: b};
          final slots = [for (var i = 0; i < 10; i++) '${publication.key} $i'], free = slots.where((s) => all[s] == null).firstOrNull;
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(0, 18, 0, 14 + MediaQuery.viewInsetsOf(context).bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text('Bookmarks', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: look.ink))),
                Padding(padding: const EdgeInsets.fromLTRB(18, 2, 18, 12), child: Text('${publicationName(publication.publication)}: ${slots.where((s) => all[s] != null).length} of 10 used', style: TextStyle(fontSize: 14, color: look.quiet))),
                if (widget.verses > 0)
                  SizedBox(
                    height: 40,
                    child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                      for (var v = 0; v <= widget.verses; v++) Padding(padding: const EdgeInsets.only(right: 6), child: Center(child: Pill(v == 0 ? 'Whole chapter' : '$v', on: (_verse ?? 0) == v, onTap: () => setState(() => _verse = v == 0 ? null : v)))),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: FilledButton.icon(
                    icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                    label: Text(free == null ? 'All ten are used' : 'Bookmark ${putName(_here)}', overflow: TextOverflow.ellipsis),
                    onPressed: free == null ? null : () => ark.setBookmark(free, ark.bookmarkAt(_here)),
                  ),
                ),
                if (free == null) Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 8), child: Text('Move one here with its dots, or delete one.', style: TextStyle(fontSize: 14, color: look.quiet))),
                for (final s in slots)
                  if (all[s] case final b?)
                    BookmarkLine(ark: ark, mark: b, here: _here, onTap: () {
                      Navigator.pop(context);
                      openBookmark(context, b);
                    }),
              ]),
            ),
          );
        },
      );
}
