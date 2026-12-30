import 'package:flutter/material.dart';

import 'ark.dart';
import 'go.dart' as go;
import 'look.dart';
import 'parts.dart';
import 'reading.dart';
import 'study.dart';
import 'writing.dart';

enum Kind { all, pages, notes, bible }

/// Pages and JW Library's notes in one list, newest first; on a wide window
/// what's chosen opens beside it.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.ark});
  final Ark ark;
  @override
  State<NotesPage> createState() => NotesPageState();
}

class NotesPageState extends State<NotesPage> {
  final _words = TextEditingController(), _focus = FocusNode();
  var _kind = Kind.all;
  int? _colour;
  String? _tag;
  ({String kind, String id, Note? note, Leaf? page})? _open;

  Ark get ark => widget.ark;

  @override
  void dispose() {
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get searching => _words.text.isNotEmpty;

  void search() => WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  void clear() => setState(_words.clear);

  void open({Note? note, Leaf? page, bool isNote = true}) {
    final wide = _wide;
    final it = (kind: isNote ? 'note' : 'page', id: note?.id ?? page?.id ?? Ark.newId(), note: note, page: page);
    if (wide) return setState(() => _open = it);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => isNote ? NotePage(ark: ark, id: it.id, note: note) : PageEditor(ark: ark, page: page)));
  }

  bool _wide = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _wide = box.maxWidth >= 820;
        return ListenableBuilder(
          listenable: ark,
          builder: (context, _) {
            final o = _open;
            if (!_wide) return _list(context);
            return Row(children: [
              SizedBox(width: (box.maxWidth * .34).clamp(330, 440), child: _list(context)),
              Expanded(
                child: o == null
                    ? const Scaffold(body: Empty('Pick a note or page, or start a new one.', icon: Icons.edit_note_rounded))
                    : o.kind == 'note'
                        ? NotePage(key: ValueKey(o.id), ark: ark, id: o.id, note: o.note, onDone: () => setState(() => _open = null))
                        : PageEditor(key: ValueKey(o.id), ark: ark, page: o.page, onDone: () => setState(() => _open = null)),
              ),
            ]);
          },
        );
      });

  Widget _list(BuildContext context) {
    final look = Look.of(context), study = ark.study, words = _words.text;
    final want = words.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final pages = [
      if ((_kind == Kind.all || _kind == Kind.pages) && _colour == null)
        for (final p in study.pages)
          if ((_tag == null || p.tags.contains(_tag)) && want.every('${p.title} ${p.plain} ${p.section} ${p.tags.join(' ')}'.toLowerCase().contains)) p,
    ];
    final notes = _kind == Kind.all || _kind == Kind.notes ? study.find(words, colour: _colour, tag: _tag) : const <Note>[];
    final verses = _kind == Kind.bible && ark.bible != null ? ark.bible!.find(words) : const <({int book, int chapter, int verse, String text})>[];
    final all = <(DateTime, Object)>[for (final p in pages) (p.changed, p), for (final n in notes) (n.changed, n)]..sort((a, b) => b.$1.compareTo(a.$1));
    // The tags used most; the rest are a word away in the search.
    final tags = {?_tag, ...study.tags.where((t) => words.trim().isNotEmpty && t.toLowerCase().contains(words.trim().toLowerCase())), ...study.tags}.take(6);
    final now = DateTime.now(), bible = _kind == Kind.bible, count = bible ? verses.length : all.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Notes'), actions: [
        IconButton(tooltip: 'New note', icon: const Icon(Icons.note_add_outlined), onPressed: () => open()),
        Padding(padding: const EdgeInsets.only(left: 4, right: 14), child: MediaQuery.textScalerOf(context).scale(10) > 13
              ? IconButton.filled(tooltip: 'New page', icon: const Icon(Icons.edit_rounded), onPressed: () => open(isNote: false))
              : FilledButton.icon(onPressed: () => open(isNote: false), icon: const Icon(Icons.edit_rounded, size: 18), label: const Text('New page'))),
      ]),
      body: CustomScrollView(slivers: [
        SliverList.list(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: SearchPill(hint: 'Search notes, pages and the Bible', controller: _words, focus: _focus, onChanged: (_) => setState(() {}))),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (k, name) in [(Kind.all, 'All'), (Kind.pages, 'Pages'), (Kind.notes, 'JW notes'), if (ark.bible != null) (Kind.bible, 'Bible')]) Pill(name, on: _kind == k, onTap: () => setState(() => _kind = k)),
            ]),
          ),
          if (!bible && (tags.isNotEmpty || study.colours.isNotEmpty))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final t in tags) Pill(t, icon: _tag == t ? Icons.check_rounded : null, on: _tag == t, onTap: () => setState(() => _tag = _tag == t ? null : t)),
                if (_kind != Kind.pages && study.colours.isNotEmpty) Dots(only: study.colours, chosen: _colour, size: 20, onPick: (c) => setState(() => _colour = _colour == c ? null : c)),
              ]),
            ),
          const SizedBox(height: 10),
          if (count == 0)
            Padding(
              padding: const EdgeInsets.all(30),
              child: Text(
                bible ? (words.trim().isEmpty ? 'Type words to find verses.' : 'No verses match.') : study.notes.isEmpty && study.pages.isEmpty ? 'Nothing here yet. Pages are for longer notes: talks, projects, studies. They stay in Ark.' : 'Nothing matches.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet),
              ),
            ),
        ]),
        SliverList.builder(
          itemCount: count,
          itemBuilder: (context, i) {
            if (bible) {
              final v = verses[i];
              return _card(look, '${books[v.book - 1].name} ${v.chapter}${v.verse == 0 ? '' : ':${v.verse}'}', null, () => go.Go.of(context).verse(v.book, v.chapter, v.verse), Text(v.text.replaceAll('\n', ' '), style: TextStyle(fontFamily: serif, fontSize: 17, height: 1.4, color: look.ink)));
            }
            final day = dayName(all[i].$1, now), first = i == 0 || dayName(all[i - 1].$1, now) != day, item = all[i].$2;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (first) Padding(padding: EdgeInsets.fromLTRB(20, i == 0 ? 2 : 14, 20, 6), child: Semantics(header: true, child: Text(day, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.quiet)))),
              switch (item) {
                final Note n => _card(look, n.place, n.colour, () => open(note: n), NoteText(note: n, lines: 2, size: 16, from: false), on: _wide && _open?.id == n.id),
                final Leaf p => _card(look, p.section.isEmpty ? 'Page' : p.section, null, () => open(page: p, isNote: false), PageText(p), icon: Icons.description_outlined, on: _wide && _open?.id == p.id),
                _ => const SizedBox.shrink(),
              },
            ]);
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ]),
    );
  }

  Widget _card(Look look, String where, int? colour, VoidCallback tap, Widget words, {IconData? icon, bool on = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          colour: on ? look.some : null,
          onTap: tap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 16, color: look.accent)),
              if ((colour ?? 0) > 0) Container(width: 11, height: 11, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: look.dot(colour!), shape: BoxShape.circle)),
              Expanded(child: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent))),
            ]),
            const SizedBox(height: 3),
            words,
          ]),
        ),
      );
}

class PageText extends StatelessWidget {
  const PageText(this.page, {super.key});
  final Leaf page;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(page.title.isEmpty ? 'No title' : page.title, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: look.ink)),
      if (page.plain.isNotEmpty) Text(page.plain.replaceAll('\n', '  '), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.4, color: look.quiet)),
      if (page.tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(page.tags.join(', '), style: TextStyle(fontSize: 13, color: look.quiet))),
    ]);
  }
}

/// One JW Library note on its own page or pane.
class NotePage extends StatefulWidget {
  const NotePage({super.key, required this.ark, required this.id, this.note, this.onDone});
  final Ark ark;
  final String id;
  final Note? note;
  final VoidCallback? onDone;
  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  late int _colour = widget.note?.colour ?? 0;

  @override
  Widget build(BuildContext context) {
    final n = widget.note, at = n?.at, onDone = widget.onDone, ark = widget.ark, back = Look.of(context).wash(_colour);
    return Scaffold(
      backgroundColor: back,
      appBar: AppBar(backgroundColor: back, automaticallyImplyLeading: onDone == null, title: const Text('Note'), actions: [
        if (n?.chapter != null) TextButton.icon(onPressed: () => go.Go.of(context).verse(n!.book!, n.chapter!, n.verse), icon: const Icon(Icons.menu_book_rounded, size: 19), label: Text(MediaQuery.textScalerOf(context).scale(10) > 13 ? 'Bible' : 'Open in the Bible')),
        if (n?.book == null && at?.document != null) TextButton.icon(onPressed: () => go.Go.of(context).document(at!.publication, at.document!, paragraph: n!.paragraph), icon: const Icon(Icons.auto_stories_rounded, size: 19), label: Text(MediaQuery.textScalerOf(context).scale(10) > 13 ? 'Article' : 'Open the article')),
        const SizedBox(width: 10),
      ]),
      body: ListView(padding: EdgeInsets.fromLTRB(12, 4, 12, 24 + MediaQuery.paddingOf(context).bottom), children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: ark.sheet),
            child: NoteForm(ark: ark, id: widget.id, note: n, onColour: (c) => setState(() => _colour = c), put: n == null ? const Put(null) : null, big: true, onDone: onDone ?? () => Navigator.of(context).pop()),
          ),
        ),
      ]),
    );
  }
}
