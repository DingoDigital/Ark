import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'along.dart';
import 'ark.dart';
import 'find_page.dart' show Among, FindPage, spotsOf;
import 'bubble.dart' show noteName;
import 'catching.dart' show inbox;
import 'options.dart';
import 'search.dart' show Aim, Hit, spotName;
import 'go.dart' as go;
import 'follow.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'questions.dart' show Bin;
import 'reader/bible.dart' show Verse;
import 'reading.dart';
import 'rich.dart';
import 'shut.dart';
import 'study.dart';
import 'twin.dart';
import 'welcome.dart' show confirmOwner;
import 'writing.dart';

enum Kind { all, pages, notes }

/// Studies, sticky notes and JW Library's notes, newest first. Studies live in
/// folders. On a wide window what's chosen opens beside the list, and on a
/// wider one the folders stand at the side too.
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
  var _tags = <String>{};

  /// The folder that's open, and whether the deleted ones are.
  String? _folder;

  /// Into it, after it's opened if it's locked.
  Future<void> _enter(String f, {VoidCallback? then}) async {
    if (!await openShut(context, ark, f) || !mounted) return;
    _show(Kind.pages, folder: f);
    then?.call();
  }
  bool _bin = false;
  ({String kind, String id, Note? note, Leaf? page})? _open;

  Ark get ark => widget.ark;

  @override
  void dispose() {
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Whether a step back has something to undo here.
  bool get deeper => _open != null && !_wide || _words.text.isNotEmpty || _folder != null || _bin;

  /// Everything with one tag.
  void only(String tag) => setState(() {
        _words.clear();
        _kind = Kind.all;
        _folder = null;
        _colour = null;
        _bin = false;
        _tags = {tag};
      });

  void inFolder(String folder) => _enter(folder, then: () => setState(() {
        _words.clear();
        _tags = {};
      }));

  void search() => WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  void clear() => setState(() {
        final f = _folder;
        if (_open != null && !_wide) {
          _open = null;
        } else if (_words.text.isNotEmpty) {
          _words.clear();
        } else if (_bin) {
          _bin = false;
        } else {
          _folder = f != null && f.contains('/') ? f.split('/').first : null;
        }
      });

  void _show(Kind k, {String? folder, bool bin = false}) => setState(() {
        _kind = k;
        _folder = folder;
        _bin = bin;
        if (k == Kind.pages) _colour = null;
      });

  void open({Note? note, Leaf? page, bool isNote = true}) {
    if (page?.sticky ?? false) return go.Go.of(context).sticky(page);
    if (go.Go.of(context).front?.call(note?.id ?? page?.id) ?? false) return;
    final it = (kind: isNote ? 'note' : 'page', id: note?.id ?? page?.id ?? Ark.newId(), note: note, page: page);
    if (_wide) return setState(() => _open = it);
    final to = go.Go.of(context);
    isNote ? (note == null ? to.newNote() : to.note(note)) : to.page(page, folder: _folder ?? '');
  }

  /// What's open beside the list, with the window to itself. Back from there,
  /// it's beside the list again as it is by then.
  Future<void> _whole(String id, Widget page, {required bool isNote}) async {
    final to = go.Go.of(context).whole;
    if (to == null) return;
    setState(() => _open = null);
    await to(page);
    final note = isNote ? ark.study.notes.where((n) => n.id == id).firstOrNull : null, leaf = isNote ? null : ark.study.page(id);
    if (mounted && _open == null && (note != null || leaf != null)) setState(() => _open = (kind: isNote ? 'note' : 'page', id: id, note: note, page: leaf));
  }

  // The same one for as long as it's open, beside the list or by itself.
  (String, GlobalKey)? _keyed;
  GlobalKey _key(String id) => (_keyed?.$1 == id ? _keyed! : _keyed = (id, GlobalKey())).$2;

  /// What's open beside the list.
  Widget _pane(({String kind, String id, Note? note, Leaf? page}) o) => o.kind == 'note'
      ? NotePage(key: _key(o.id), ark: ark, id: o.id, note: o.note, onDone: () => setState(() => _open = null), onWhole: (page) => _whole(o.id, page, isNote: true))
      : PageEditor(key: _key(o.id), ark: ark, page: o.page, id: o.id, folder: _folder ?? '', onDone: () => setState(() => _open = null), onWhole: (now, id, cursor) => _whole(id, PageEditor(ark: ark, page: now, id: id, folder: _folder ?? '', cursor: cursor), isNote: false));

  bool _wide = false, _side = false;
  String? _was;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _wide = box.maxWidth >= 820;
        _side = box.maxWidth >= 1060;
        return Follow(
          to: ark,
          builder: (context, _) {
            final o = _open;
            if (_folder != null && (!ark.folders.contains(_folder) || ark.shutOver(_folder!) != null)) _folder = null;
            // Left: it closes.
            if (_was != _folder) {
              _was = _folder;
              scheduleMicrotask(() => mounted && _was == _folder ? ark.closeFolders(but: _folder ?? '') : null);
            }
            // Turned upright while one is open: it's still open, by itself. It's
            // the very same editor, so not a letter or the cursor is lost.
            if (!_wide) return o == null ? _list(context) : _pane(o);
            return Row(children: [
              if (_side) SizedBox(width: 226, child: _sidebar(context)),
              SizedBox(width: (box.maxWidth * (_side ? .3 : .38)).clamp(320, 420), child: _list(context)),
              Expanded(
                child: o == null
                    ? const Scaffold(body: Empty('Pick a note or study, or start a new one.', icon: Icons.edit_note_rounded))
                    : _pane(o),
              ),
            ]);
          },
        );
      });

  int _in(String folder) => ark.study.every.where((p) => p.section == folder || p.section.startsWith('$folder/')).length;

  Future<void> _newFolder([String under = '']) async {
    final name = await askWords(context, under.isEmpty ? 'New folder' : 'New folder in $under', hint: under.isEmpty ? 'Talks' : 'Public talks', yes: 'Make it');
    if (name == null) return;
    final path = Ark.tidyFolder('${under.isEmpty ? '' : '$under/'}${name.replaceAll('/', ' ')}');
    await ark.addFolder(path);
    if (mounted) _show(_kind == Kind.pages ? Kind.pages : Kind.all, folder: path);
  }

  Future<void> _lock(String f, bool on) async {
    // Only on once it's certain it can be opened again.
    if (!await confirmOwner(on ? 'Lock ${folderName(f)} with this' : 'Stop locking ${folderName(f)}')) {
      if (mounted) say(context, 'Nothing changed. This device needs a PIN, fingerprint or face set up first.');
      return;
    }
    // He's in it with this, so it isn't asked again at once.
    if (mounted && on) setState(() => _folder = f);
    await ark.lockFolder(f, on);
    if (mounted) say(context, on ? 'Locked, on all your devices. What\'s in it only shows in here, and it closes when you leave.' : 'It opens like any other folder again.');
  }

  /// A closed one inside [f] is opened first: what's in it would be moved.
  Future<bool> _openAll(String f) async {
    for (final g in [...ark.folders.where((g) => g == f || g.startsWith('$f/'))]) {
      if (!mounted || !await openShut(context, ark, g)) return false;
    }
    return mounted;
  }

  Future<void> _rename(String f) async {
    if (!await _openAll(f) || !mounted) return;
    final up = f.contains('/') ? '${f.split('/').first}/' : '', name = await askWords(context, 'Rename folder', had: f.split('/').last, yes: 'Rename');
    if (name == null) return;
    final to = Ark.tidyFolder('$up${name.replaceAll('/', ' ')}');
    if (to == f) return;
    await ark.renameFolder(f, to);
    if (mounted) setState(() => _folder = to);
  }

  Future<void> _drop(String f) async {
    if (!await _openAll(f) || !mounted) return;
    final locked = ark.folders.any((g) => (g == f || g.startsWith('$f/')) && ark.lockedFolder(g));
    final up = f.contains('/') ? f.split('/').first : null, n = _in(f);
    if (n > 0 && !await ask(context, 'Delete the folder "${f.split('/').last}"?', '${n == 1 ? 'What\'s in it stays, and goes' : 'The $n things in it stay, and go'} ${up == null ? 'to All' : 'to $up'}.${locked ? ' It\'s no longer locked there.' : ''}', yes: 'Delete folder')) return;
    await ark.dropFolder(f);
    if (mounted) setState(() => _folder = up);
  }

  Widget _sidebar(BuildContext context) {
    final look = Look.of(context), study = ark.study;
    Widget row(IconData icon, String name, int? n, bool on, VoidCallback tap, {double left = 0}) => Padding(
          padding: EdgeInsets.only(left: left, bottom: 2),
          child: Semantics(
            selected: on,
            child: Material(
              color: on ? look.some : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Row(children: [
                    Icon(icon, size: 19, color: look.accent),
                    const SizedBox(width: 10),
                    Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink))),
                    if (n != null && n > 0) Text('$n', style: TextStyle(fontSize: 13, color: look.quiet)),
                  ]),
                ),
              ),
            ),
          ),
        );
    final plain = _folder == null && !_bin, folders = ark.folders;
    return Scaffold(
      body: SafeArea(
        right: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(10, 14, 4, 20), children: [
          row(Icons.all_inbox_rounded, 'All', study.notes.length + study.pages.length, plain && _kind == Kind.all, () => _show(Kind.all)),
          row(Icons.sticky_note_2_outlined, 'JW notes', study.notes.length, plain && _kind == Kind.notes, () => _show(Kind.notes)),
          row(Icons.history_edu_rounded, 'Studies', study.pages.length, plain && _kind == Kind.pages, () => _show(Kind.pages)),
          Padding(padding: const EdgeInsets.fromLTRB(10, 18, 0, 4), child: Row(children: [Expanded(child: Text('Folders', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.quiet))), IconButton(tooltip: 'New folder', visualDensity: VisualDensity.compact, icon: const Icon(Icons.create_new_folder_outlined, size: 20), onPressed: _newFolder)])),
          for (final f in folders) Held(title: () => folderName(f), all: () => _folderOptions(f, open: true), child: row(ark.shutOver(f) != null ? Icons.lock_outline_rounded : f == _folder ? Icons.folder_open_rounded : Icons.folder_outlined, f.split('/').last, ark.shutOver(f) != null ? null : _in(f), f == _folder, () => _enter(f), left: f.contains('/') ? 18 : 0)),
          if (folders.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('Keep studies together, such as Talks.', style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet))),
          const SizedBox(height: 16),
          row(Icons.delete_outline_rounded, 'Recently deleted', ark.bin.length, _bin, () => _show(Kind.all, bin: true)),
        ]),
      ),
    );
  }

  List<Object?> _folderOptions(String f, {bool open = false}) => ark.shutOver(f) != null ? [Opt(Icons.lock_open_rounded, 'Open', () => _enter(f))] : [
        if (open) Opt(Icons.folder_open_rounded, 'Open', () => _enter(f)),
        if (open) Opt(Icons.history_edu_rounded, 'New study in it', () {
          _show(Kind.pages, folder: f);
          this.open(isNote: false);
        }),
        if (!f.contains('/')) Opt(Icons.create_new_folder_outlined, 'New folder in it', () => _newFolder(f)),
        Opt(Icons.title_rounded, 'Rename', () => _rename(f)),
        if (f != inbox && (ark.lockedFolder(f) || ark.lockOver(f) == null)) ark.lockedFolder(f) ? Opt(Icons.lock_open_rounded, 'Stop locking it', () => _lock(f, false)) : Opt(Icons.lock_outline_rounded, 'Lock this folder', () => _lock(f, true)),
        null,
        Opt(Icons.delete_outline_rounded, 'Delete folder', () => _drop(f), grave: true),
      ];

  /// What's open beside the list was changed from the list: it's opened again
  /// as it is now, or closed if it's gone. What was being written is kept first.
  void _again(String id, {required bool isNote}) {
    if (_open?.id != id) return;
    setState(() => _open = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final n = isNote ? ark.study.notes.where((n) => n.id == id).firstOrNull : null, p = isNote ? null : ark.study.page(id);
      if (mounted && _open == null && (n != null || p != null)) setState(() => _open = (kind: isNote ? 'note' : 'page', id: id, note: n, page: p));
    });
  }

  Widget _heldNote(Note n, Widget child) => Held(title: () => noteName(n), all: () => noteOptions(context, ark, n, open: () => open(note: n), changed: () => _again(n.id, isNote: true)), child: child);
  Widget _heldLeaf(Leaf p, Widget child) => Held(title: () => p.name, all: () => leafOptions(context, ark, p, open: () => open(page: p, isNote: false), changed: () => _again(p.id, isNote: false)), child: child);

  /// A folder as a box you can open, with what's in it.
  Widget _box(Look look, String f, double width) => SizedBox(
        width: width,
        child: Held(title: () => folderName(f), all: () => _folderOptions(f, open: true), child: Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          onTap: () => _enter(f),
          child: Row(children: [
            Sign(ark.lockOver(f) == null ? Icons.folder_rounded : Icons.lock_rounded, tone: 3, size: 34),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f.split('/').last, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink)),
                Text(ark.shutOver(f) != null ? 'Locked' : '${_in(f)} inside', style: TextStyle(fontSize: 13, color: look.quiet)),
              ]),
            ),
          ]),
        )),
      );

  Widget _boxes(Look look, List<String> all) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: LayoutBuilder(builder: (context, box) {
          final each = MediaQuery.textScalerOf(context).scale(10) > 14 || box.maxWidth < 300 ? 1 : (box.maxWidth / 190).floor().clamp(2, 4), w = (box.maxWidth - 8 * (each - 1)) / each;
          return Wrap(spacing: 8, runSpacing: 8, children: [for (final f in all) _box(look, f, w - .01)]);
        }),
      );

  Future<void> _allTags() async {
    final got = await pop<Set<String>>(context: context, builder: (dialog) => _AllTags(all: ark.study.tags, had: _tags, onManage: () {
      Navigator.pop(dialog);
      go.Go.of(context).tags();
    }));
    if (got != null && mounted) setState(() => _tags = got);
  }

  Widget _list(BuildContext context) {
    final look = Look.of(context), study = ark.study, words = _words.text, folder = _folder;
    if (_bin) {
      return Scaffold(
        appBar: AppBar(automaticallyImplyLeading: false, leading: _side ? null : IconButton(tooltip: 'Back to notes', icon: const Icon(Icons.arrow_back_rounded), onPressed: clear), title: const Text('Recently deleted')),
        body: Bin(ark: ark),
      );
    }
    final now = DateTime.now(), asked = words.trim().isNotEmpty, everywhere = _kind == Kind.all && folder == null && _tags.isEmpty && _colour == null;
    if (asked && !study.searchable) study.prepare().then((_) => mounted ? setState(() {}) : null).ignore();
    if (asked && everywhere && ark.bible != null && !ark.bible!.searchable) ark.bible!.prepare().then((_) => mounted ? setState(() {}) : null).ignore();
    // A locked one isn't in the search: it's looked through here, letter by letter.
    final hidden = folder != null && ark.lockOver(folder) != null, typedIn = words.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final pages = [
      if ((_kind == Kind.all || _kind == Kind.pages) && _colour == null)
        for (final p in hidden ? study.kept : study.pages)
          // What's in another study shows there, and here only when it's looked for.
          if ((words.isNotEmpty || _tags.isNotEmpty || study.above(p) == null) && _tags.every(p.tags.contains) && (folder == null || p.section == folder || (asked && p.section.startsWith('$folder/')))) p,
    ];
    if (hidden && asked) pages.removeWhere((p) => !typedIn.every('${p.title}\n${laidIn(p)}'.toLowerCase().contains));
    final notes = folder == null && (_kind == Kind.all || _kind == Kind.notes) ? study.notes.where((n) => (_colour == null || n.colour == _colour) && _tags.every(n.tags.contains)).toList() : const <Note>[];
    final cited = everywhere && asked ? spotsOf(ark, words.trim()) : const <Aim>[];
    final verses = ark.bible != null && everywhere && words.trim().length > 2 && cited.isEmpty ? ark.bible!.search(words) : const <Hit<Verse>>[];
    // Looked for: the nearest first. Else by day.
    final here = asked ? <Object>{...pages, ...notes} : const <Object>{};
    final all = <(DateTime, Object)>[
      if (asked && !hidden) for (final h in study.find(words, where: here.contains)) (now, h.item)
      else ...[for (final p in pages) (p.changed, p), for (final n in notes) (n.changed, n)]..sort((a, b) => b.$1.compareTo(a.$1)),
    ];
    final typed = words.trim().toLowerCase();
    // The tags used most; all of them are behind the last chip.
    final tags = {..._tags, ...study.tags.where((t) => typed.isNotEmpty && t.toLowerCase().contains(typed)), ...study.tags}.take(4);
    final count = all.length, large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final inside = [for (final f in ark.folders) if (folder == null ? !f.contains('/') : f.startsWith('$folder/')) f];
    final boxes = typed.isEmpty && _tags.isEmpty && _colour == null && (folder != null ? inside.isNotEmpty : !_side && (_kind == Kind.all || _kind == Kind.pages));
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: folder == null ? null : IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => setState(() => _folder = folder.contains('/') ? folder.split('/').first : null)),
        title: folder == null ? const Big('Notes') : Text(folder.split('/').last),
        actions: [Tops([
          if (folder != null)
            OptButton(tooltip: 'Folder', all: () => _folderOptions(folder)),
          IconButton(tooltip: 'New sticky note', icon: const Icon(Icons.push_pin_outlined, size: 21), onPressed: () => go.Go.of(context).sticky(null, folder: folder ?? '')),
          if (folder == null) IconButton(tooltip: 'New note', icon: const Icon(Icons.note_add_outlined), onPressed: () => open()),
        ]),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: large || folder != null || _wide || MediaQuery.sizeOf(context).width < 360
                ? IconButton.filled(tooltip: 'New study', icon: const Icon(Icons.history_edu_rounded), color: Theme.of(context).colorScheme.onPrimary, onPressed: () => open(isNote: false))
                : FilledButton.icon(onPressed: () => open(isNote: false), icon: const Icon(Icons.history_edu_rounded, size: 19), label: const Text('New study')),
          ),
        ],
      ),
      body: CustomScrollView(slivers: [
        SliverList.list(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: SearchPill(hint: folder != null ? 'Search in this folder' : ark.bible == null ? 'Search notes and studies' : 'Search notes, studies and the Bible', controller: _words, focus: _focus, onChanged: (_) => setState(() {}))),
          if (folder == null && !_side)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Segments<Kind>(
                all: [(Kind.all, 'All', Icons.all_inbox_rounded), (Kind.pages, 'Studies', Icons.history_edu_rounded), (Kind.notes, 'JW notes', Icons.sticky_note_2_outlined)],
                chosen: _kind,
                onPick: _show,
              ),
            ),
          if (boxes) _boxes(look, inside),
          if (boxes && folder == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
              child: Wrap(children: [
                TextButton.icon(onPressed: _newFolder, icon: const Icon(Icons.create_new_folder_outlined, size: 19), label: const Text('New folder')),
                if (ark.bin.isNotEmpty) TextButton.icon(onPressed: () => _show(_kind, bin: true), icon: const Icon(Icons.delete_outline_rounded, size: 19), label: const Text('Recently deleted')),
              ]),
            ),
          if (tags.isNotEmpty || study.colours.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                for (final t in tags) Tag(t, on: _tags.contains(t), onTap: () => setState(() => _tags = _tags.contains(t) ? ({..._tags}..remove(t)) : {..._tags, t})),
                if (study.tags.isNotEmpty) Semantics(button: true, child: InkWell(borderRadius: BorderRadius.circular(10), onTap: study.tags.length > tags.length ? _allTags : Go.of(context).tags, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), child: Text(study.tags.length > tags.length ? 'All tags' : 'Change tags', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: look.accent))))),
                if (folder == null && _kind != Kind.pages && study.colours.isNotEmpty) Dots(only: study.colours, chosen: _colour, size: 20, onPick: (c) => setState(() => _colour = _colour == c ? null : c)),
              ]),
            ),
          const SizedBox(height: 10),
          for (final c in cited) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Panel(padding: const EdgeInsets.symmetric(vertical: 4), colour: look.some, child: Line(icon: Icons.menu_book_rounded, title: 'Open ${spotName(c)}', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => go.Go.of(context).verse(c.book, c.chapter, c.verse)))),
          if (verses.isNotEmpty) _inBible(look, verses),
          if (count == 0 && cited.isEmpty && verses.isEmpty)
            Padding(
              padding: const EdgeInsets.all(30),
              child: Column(children: [const Porthole(), const SizedBox(height: 14), Text(
                typed.isNotEmpty || _tags.isNotEmpty || _colour != null
                    ? asked && !study.searchable ? 'Looking…' : 'Nothing matches.'
                    : folder != null
                        ? 'Nothing in this folder yet. New studies and sticky notes made here go in it.'
                        : 'Nothing here yet. Studies are for longer writing: talks, projects, research, with pictures and tables. They stay in Ark.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet),
              )]),
            ),
        ]),
        SliverList.builder(
          itemCount: count,
          itemBuilder: (context, i) {
            final day = dayName(all[i].$1, now), first = i == 0 || dayName(all[i - 1].$1, now) != day, item = all[i].$2;
            // What came on the same day lies in one card. A sticky note is a
            // slip of its own.
            bool joins(int a, int b) => a >= 0 && b < count && !_slip(all[a].$2) && !_slip(all[b].$2) && dayName(all[a].$1, now) == dayName(all[b].$1, now);
            final top = !joins(i - 1, i), low = !joins(i, i + 1);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (first && !asked) Padding(padding: EdgeInsets.fromLTRB(22, i == 0 ? 2 : 16, 20, 7), child: Semantics(header: true, child: Text(day, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink)))),
              switch (item) {
                final Note n => _heldNote(n, _card(look, n.place, n.colour, () => open(note: n), NoteText(note: n, lines: 2, size: 16, face: ark.noteFace, from: false), on: _wide && _open?.id == n.id, top: top, low: low)),
                final Leaf p when p.sticky => _heldLeaf(p, _card(look, p.section.isEmpty || folder != null ? 'Sticky note' : folderName(p.section), 0, () => open(page: p, isNote: false), StickyText(ark: ark, page: p), icon: Icons.push_pin_outlined, back: Color.alphaBlend(look.paper(p.colour), look.card))),
                final Leaf p => _heldLeaf(p, _card(look, study.above(p) != null ? 'In ${study.above(p)!.name}' : p.section.isEmpty || folder != null ? 'Study' : folderName(p.section), null, () => open(page: p, isNote: false), PageText(p, holds: study.within(p.id).length), icon: Icons.history_edu_rounded, on: _wide && _open?.id == p.id, top: top, low: low)),
                _ => const SizedBox.shrink(),
              },
            ]);
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ]),
    );
  }

  /// The first verses that have the words, above the notes that do.
  Widget _inBible(Look look, List<Hit<Verse>> all) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.menu_book_rounded, size: 16, color: look.accent),
              const SizedBox(width: 7),
              Expanded(child: Text('In the Bible', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent))),
              if (all.length > 3) TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FindPage(ark: ark, words: _words.text, only: const {Among.bible}))), child: const Text('Show all')),
            ]),
            for (final v in all.take(3).map((h) => h.item))
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => go.Go.of(context).verse(v.book, v.chapter, v.verse),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 5, 8, 5),
                  child: Text.rich(TextSpan(children: [TextSpan(text: '${ark.bible!.name(v.book)} ${v.chapter}${v.verse == 0 ? '' : ':${v.verse}'}  ', style: TextStyle(fontFamily: round, fontSize: 14, fontWeight: FontWeight.w800, color: look.ink)), TextSpan(text: v.text.replaceAll('\n', ' '))]), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.35, color: look.ink)),
                ),
              ),
          ]),
        ),
      );

  static bool _slip(Object item) => item is Leaf && item.sticky;

  Widget _card(Look look, String where, int? colour, VoidCallback tap, Widget words, {IconData? icon, bool on = false, Color? back, bool top = true, bool low = true}) {
    final r = Radius.circular(look.shape.$1), shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.vertical(top: top ? r : Radius.zero, bottom: low ? r : Radius.zero));
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, low ? 8 : 0),
      child: Material(
        color: back ?? look.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: tap,
          child: Stack(children: [
            if (on) Positioned.fill(child: Container(margin: const EdgeInsets.all(5), decoration: BoxDecoration(color: look.some, borderRadius: BorderRadius.circular(max(8, look.shape.$1 - 5))))),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 13),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  if (icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 16, color: back == null ? look.accent : look.ink.withValues(alpha: .6))),
                  if ((colour ?? 0) > 0) Container(width: 11, height: 11, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: look.dot(colour!), shape: BoxShape.circle)),
                  Expanded(child: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: back == null ? look.accent : look.ink.withValues(alpha: .75)))),
                ]),
                const SizedBox(height: 3),
                words,
              ]),
            ),
            if (!low) const Positioned(left: 0, right: 0, bottom: 0, child: Hair(indent: 18, end: 18)),
          ]),
        ),
      ),
    );
  }
}

/// Every tag, to pick one or several.
class _AllTags extends StatefulWidget {
  const _AllTags({required this.all, required this.had, required this.onManage});
  final VoidCallback onManage;
  final List<String> all;
  final Set<String> had;
  @override
  State<_AllTags> createState() => _AllTagsState();
}

class _AllTagsState extends State<_AllTags> {
  final _words = TextEditingController();
  late final _on = {...widget.had};

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), q = _words.text.trim().toLowerCase();
    final some = widget.all.where((t) => t.toLowerCase().contains(q)).toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return AlertDialog(
      title: const Text('All tags'),
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      content: SizedBox(
        width: 460,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SearchPill(inset: true, hint: 'Find a tag', controller: _words, onChanged: (_) => setState(() {})),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in some) Tag(t, on: _on.contains(t), onTap: () => setState(() => _on.remove(t) ? null : _on.add(t))),
                if (some.isEmpty) Text('No tag has that in it.', style: TextStyle(color: look.quiet)),
              ]),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: widget.onManage, child: const Text('Change tags')),
        if (_on.isNotEmpty) TextButton(onPressed: () => setState(_on.clear), child: const Text('Clear')),
        FilledButton(onPressed: () => Navigator.pop(context, _on), child: Text(_on.isEmpty ? 'Show everything' : _on.length == 1 ? 'Show 1 tag' : 'Show with all ${_on.length}')),
      ],
    );
  }
}

/// A sticky note in a list. Its points are ticked off right here.
class StickyText extends StatelessWidget {
  const StickyText({super.key, required this.ark, required this.page});
  final Ark ark;
  final Leaf page;

  void _tick(int i) => tick(ark, page, i);

  static void tick(Ark ark, Leaf page, int i) {
    final rich = page.rich, l = rich.lines[i];
    rich.lines[i] = RichLine(l.pieces, {...l.block, 'list': ticked(l.block['list'])});
    ark.savePage(page.id, text: rich.text, rich: rich.kept);
  }

  /// Which one of its numbered list a line is.
  static int _nth(List<RichLine> lines, int i) {
    var n = 1;
    while (i >= n && lines[i - n].block['list'] == 'ordered') {
      n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), lines = page.rich.lines, words = TextStyle(fontFamily: serif, fontSize: 16, height: 1.35, color: look.ink);
    final some = [for (final (i, l) in lines.indexed) if (l.words.trim().isNotEmpty) (i, l)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (page.title.isNotEmpty) Text(page.title, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: look.ink)),
      for (final (i, l) in some.take(6))
        if (l.block['list'] case final list when list == 'checked' || list == 'unchecked')
          Semantics(
            checked: list == 'checked',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => Tick.by(() => _tick(i), (page.id, i)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(right: 9, top: 1), child: Tick(list == 'checked', id: (page.id, i), size: 20, colour: look.accent, empty: look.ink.withValues(alpha: .6))),
                  Expanded(child: Cited(l.words, style: list == 'checked' ? words.copyWith(decoration: TextDecoration.lineThrough, color: look.ink.withValues(alpha: .6)) : words)),
                ]),
              ),
            ),
          )
        else if (l.block['list'] case final list when list == 'bullet' || list == 'ordered')
          Padding(
            padding: EdgeInsets.fromLTRB(16.0 * ((l.block['indent'] as int?) ?? 0), 2, 0, 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 29, child: list == 'bullet' ? Center(heightFactor: 1, child: Bullet((l.block['indent'] as int?) ?? 0, words.copyWith(color: look.accent, fontWeight: FontWeight.w700))) : Text(l.sign(_nth(lines, i)).trim(), textAlign: TextAlign.center, style: words.copyWith(color: look.accent, fontWeight: FontWeight.w700))),
              Expanded(child: Cited(l.words, most: 2, style: words)),
            ]),
          )
        else
          Cited(l.words, most: 2, style: words),
      if (some.length > 6) Text('${some.length - 6} more', style: TextStyle(fontSize: 13, color: look.ink.withValues(alpha: .7))),
    ]);
  }
}

class PageText extends StatelessWidget {
  const PageText(this.page, {super.key, this.holds = 0});
  final Leaf page;

  /// How many scrolls are in it.
  final int holds;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(page.title.isEmpty ? 'No title' : page.title, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: look.ink)),
      if (page.plain.isNotEmpty) Text(glance(page.plain), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.4, color: look.quiet)),
      if (holds > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text(holds == 1 ? '1 study in it' : '$holds studies in it', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent))),
      if (page.tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(page.tags.map((t) => '#$t').join('  '), style: TextStyle(fontSize: 13, color: look.quiet))),
    ]);
  }
}

/// One JW Library note on its own page or pane. Its place is on top, the words
/// under it, and whether they're kept at the foot, where they're written.
class NotePage extends StatefulWidget {
  const NotePage({super.key, required this.ark, required this.id, this.note, this.onDone, this.put, this.quote = '', this.cursor, this.onWhole, this.onLeave});
  final Ark ark;
  final String id;
  final Note? note;

  /// Beside a list: closes it there.
  final VoidCallback? onDone;

  /// And gives it the window to itself.
  final ValueChanged<Widget>? onWhole;

  /// Come from between the verses, to go on writing with more room: where a
  /// new one goes, the words it's about, and where the cursor was.
  final Put? put;
  final String quote;
  final TextSelection? cursor;

  /// Told as it goes. Back: where the cursor was, to go on between the verses.
  /// Null when it was closed.
  final void Function(({TextSelection cursor, Future<void> saved})? back)? onLeave;
  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  late int _colour = widget.note?.colour ?? firstColour(widget.ark, widget.put);
  late final Sheet _sheet = NoteForm.sheetFor(widget.ark, widget.note, reading: widget.note != null && widget.cursor == null, put: widget.note == null ? widget.put : null);
  final _form = GlobalKey<NoteFormState>();
  NoteFormState? get _it => _form.currentState;
  void _close() {
    if (widget.onDone != null) return widget.onDone!();
    if (widget.onLeave != null) return _shut();
    Navigator.of(context).maybePop();
  }

  bool _left = false;
  void _leave({bool back = false}) {
    if (_left || widget.onLeave == null) return;
    _left = true;
    final it = _it;
    widget.onLeave!(!back || it == null || it.moved ? null : (cursor: _sheet.control.selection, saved: it.keep()));
  }

  /// Goes along in a small window.
  Future<void> _along() async {
    final it = _it, go = Go.of(context);
    if (it == null) return;
    final to = Along(widget.id, isNote: true, cursor: _sheet.reading.value ? null : _sheet.control.selection, put: it.putNow, quote: widget.quote);
    await it.keep();
    if (!mounted || it.saved.value == 'Not saved') return;
    _close();
    go.along?.call(to);
  }

  void _shut() {
    _leave();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _page(context, box.maxWidth));

  Widget _page(BuildContext context, double wide) {
    final n = widget.note, pane = widget.onDone != null, ark = widget.ark, back = Look.of(context).wash(_colour);
    // A phone on its side: one row for everything, the rest is for the words.
    final low = !pane && MediaQuery.sizeOf(context).height < 480, below = toolsUnder(context, ark) && !low;
    _sheet.under = below ? Tools.height : low ? 0 : 40;
    // Where it's narrow the place comes first: some buttons go in the menu.
    final closes = pane || widget.cursor != null, full = closes && widget.onWhole != null, slim = wide < (full ? 420 : 350), tight = wide < (full ? 470 : 400);
    final tools = Tools(sheet: _sheet, inside: true, most: ark.sheet, ark: below || low ? ark : null), more = More([
      if (slim) (Icons.palette_outlined, 'Colour', () => showOptions(context, Offset(MediaQuery.sizeOf(context).width, 60), [OptColours(_colour, (c) => _it?.paint(c), none: _it?.plain ?? n?.mark == null)]).ignore()),
      if (slim && widget.onWhole != null) (Icons.open_in_full_rounded, 'The whole screen', () => _it?.whole()),
      if (tight && !Afloat.on(context)) (AlongButton.icon, AlongButton.name, _along),
      (Icons.drive_file_move_outlined, 'Move to another place', () => _it?.move()),
      (Icons.history_rounded, 'Earlier versions', () => _it?.versions()),
      (Icons.delete_outline_rounded, 'Delete note', () => _it?.delete()),
    ]);
    final turn = ValueListenableBuilder(valueListenable: _sheet.reading, builder: (context, reading, _) => ReadOrWrite(reading: reading, onChanged: (r) => _it?.read(r)));
    // Tapped, it says what can be done with the place.
    final place = ValueListenableBuilder(
      valueListenable: _sheet.where,
      builder: (context, where, _) => Builder(builder: (context) => Tooltip(message: 'Where it belongs', child: Pill(where, less: brief(where), icon: Icons.place_outlined, onTap: () {
        if (!(_it?.placed ?? n?.at != null)) {
          _it?.move();
          return;
        }
        final b = context.findRenderObject()! as RenderBox;
        showOptions(context, b.localToGlobal(b.size.bottomLeft(const Offset(0, 4))), [
          Opt(Icons.open_in_browser_rounded, 'Open this place', () => _it?.openPlace()),
          Opt(Icons.drive_file_move_outlined, 'Move the note elsewhere', () => _it?.move()),
        ]).ignore();
      }))),
    );
    final page = Scaffold(
      backgroundColor: back,
      appBar: low || Afloat.snug(context) ? null : AppBar(backgroundColor: back, automaticallyImplyLeading: !pane && (widget.cursor == null || widget.onLeave != null), titleSpacing: pane || widget.cursor != null && widget.onLeave == null ? 16 : 0, title: Align(alignment: Alignment.centerLeft, child: place), actions: [
        turn,
        Tops([
          if (!slim) PaletteButton(chosen: _colour, none: _it?.plain ?? n?.mark == null, onPick: (c) => _it?.paint(c)),
          if (!slim && widget.onWhole != null) IconButton(tooltip: 'The whole screen', icon: const Icon(Icons.open_in_full_rounded, size: 21), onPressed: () => _it?.whole()),
          const BesideButton(Half.reads),
          if (!tight) AlongButton(_along),
          more,
          if (pane || widget.cursor != null) IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: _close),
        ]),
      ]),
      body: SafeArea(
        top: low,
        child: Column(children: [
          if (low) Row(children: [if (widget.onLeave != null) const BackButton() else const SizedBox(width: 6), Expanded(child: WhileWriting(sheet: _sheet, child: tools)), turn, PaletteButton(chosen: _colour, none: _it?.plain ?? n?.mark == null, onPick: (c) => _it?.paint(c)), more, IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: _close), const SizedBox(width: 6)]),
          Expanded(
            child: LayoutBuilder(builder: (context, box) => CustomScrollView(slivers: [
              if (!below && !low) RibbonTop(sheet: _sheet, child: tools),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, airBelow),
                sliver: SliverToBoxAdapter(child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: ark.sheet),
                  child: NoteForm(key: _form, ark: ark, id: widget.id, note: n, sheet: _sheet, onColour: (c) => setState(() => _colour = c), put: n == null ? widget.put ?? const Put(null) : null, quote: widget.quote, cursor: widget.cursor, low: low, big: true, onDone: widget.onDone ?? _shut, onWhole: (now, put, cursor) => widget.onWhole?.call(NotePage(ark: ark, id: widget.id, note: now, put: put, quote: widget.quote, cursor: _sheet.reading.value ? null : cursor))),
                ),
              )),
              ),
            ])),
          ),
          if (below) ToolsBelow(sheet: _sheet, child: tools) else if (!low) Foot(sheet: _sheet, ark: ark),
        ]),
      ),
    );
    return PopScope(onPopInvokedWithResult: (gone, _) => gone ? _leave(back: true) : null, child: _colour == 0 ? page : On(colour: back, child: page));
  }
}
