import 'dart:io';

import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'backups.dart';
import 'book_map.dart';
import 'chapter.dart';
import 'go.dart';
import 'library.dart';
import 'look.dart';
import 'motion.dart';
import 'notes.dart';
import 'parts.dart';
import 'questions.dart';
import 'settings.dart';
import 'rainbow.dart';
import 'scripture.dart';
import 'study.dart';
import 'verse_box.dart';
import 'writing.dart' show PageEditor;

/// Home, Bible, Library, Notes and Settings. Each keeps its own open pages.
class Home extends StatefulWidget {
  const Home({super.key, required this.ark, this.opened});
  final Ark ark;
  final File? opened;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with SingleTickerProviderStateMixin {
  /// The tab that opens fades in.
  late final _come = AnimationController(vsync: this, duration: const Duration(milliseconds: 210), value: 1);

  @override
  void dispose() {
    _come.dispose();
    super.dispose();
  }

  Tab _tab = Tab.home;
  final _seen = {Tab.home};
  final _navs = {for (final t in Tab.values) t: GlobalKey<NavigatorState>()};
  final _deep = <Tab, bool>{};
  final _notes = GlobalKey<NotesPageState>(), _body = GlobalKey(), _bible = GlobalKey<BibleTabState>();

  Ark get ark => widget.ark;

  @override
  void initState() {
    super.initState();
    ark.native.listen(_incoming);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _incoming();
      final f = widget.opened;
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (mounted) await takeBackup(context, ark, bytes);
    });
  }

  /// A backup shared to Ark, or opened with it.
  Future<void> _incoming() async {
    try {
      final bytes = await ark.native.incoming();
      if (bytes != null && mounted) await takeBackup(context, ark, bytes);
    } catch (_) {
      if (mounted) say(context, 'The shared file couldn\'t be read. Try sharing it again.');
    }
  }

  void _push(Widget page) => _navs[_tab]!.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));

  void _go(Tab t, {bool search = false}) {
    // The tab that's open again: back to its start.
    if (t == _tab && !search) _navs[t]!.currentState?.popUntil((r) => r.isFirst);
    if (t != _tab && !still(context)) _come.forward(from: 0);
    setState(() {
      _tab = t;
      _seen.add(t);
    });
    if (search) WidgetsBinding.instance.addPostFrameCallback((_) => _notes.currentState?.search());
  }

  void _verse(int book, int chapter, [int? verse]) {
    final at = Spot(book, chapter, verse: verse);
    // Beside the books on a wide window; from elsewhere on top, so back returns.
    if (_tab == Tab.bible && (_bible.currentState?.show(at) ?? false)) return _navs[Tab.bible]!.currentState!.popUntil((r) => r.isFirst);
    _push(ChapterPage(ark: ark, start: at));
  }

  void _page(Leaf? p) => _push(PageEditor(ark: ark, page: p));

  Cite? _cite;
  Offset _moved = Offset.zero;

  /// Over whatever is open, in the corner until it's dragged somewhere.
  Widget _box(Cite c) => LayoutBuilder(builder: (context, box) {
        final width = (box.maxWidth - 24).clamp(200.0, 430.0), most = box.maxHeight * .42, room = Offset(box.maxWidth - width - 24, box.maxHeight * .55);
        final by = Offset(_moved.dx.clamp(room.dx > 0 ? -room.dx : 0.0, 0.0), _moved.dy.clamp(-room.dy, 0.0));
        return Stack(children: [
          Positioned(
            right: 12 - by.dx,
            bottom: 12 - by.dy,
            child: VerseBox(
              key: ValueKey(c),
              ark: ark,
              cite: c,
              width: width,
              most: most,
              onOpen: () {
                setState(() => _cite = null);
                _verse(c.book, c.chapter, c.first);
              },
              onClose: () => setState(() => _cite = null),
              onDrag: (d) => setState(() => _moved = by + d),
            ),
          ),
        ]);
      });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), wide = box.maxWidth >= 720, low = box.maxHeight < 620, questions = ark.questions.length;
        const tabs = [(Icons.home_outlined, Icons.home_rounded, 'Home'), (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Bible'), (Icons.auto_stories_outlined, Icons.auto_stories_rounded, 'Library'), (Icons.sticky_note_2_outlined, Icons.sticky_note_2_rounded, 'Notes'), (Icons.tune_rounded, Icons.tune_rounded, 'Settings')];
        Widget icon(IconData i, int t, Color c) => Badge(isLabelVisible: t == 4 && questions > 0, backgroundColor: look.fill, textColor: Colors.white, label: Text('$questions'), child: Icon(i, size: wide ? 29 : 25, color: c));
        final body = Go(
          key: _body,
          ark: ark,
          cite: (c) => setState(() => _cite = c),
          verse: _verse,
          document: (p, d, {paragraph}) => _push(ArticlePage(ark: ark, publication: p, document: d, paragraph: paragraph)),
          publication: (p) => _push(VolumePage(ark: ark, publication: p)),
          page: _page,
          note: (n) => _push(NotePage(ark: ark, id: n.id, note: n)),
          newNote: () => _push(NotePage(ark: ark, id: Ark.newId())),
          tab: _go,
          child: FadeTransition(opacity: _come.drive(CurveTween(curve: Curves.easeOut)), child: IndexedStack(index: _tab.index, children: [
            for (final t in Tab.values)
              !_seen.contains(t)
                  ? const SizedBox.shrink()
                  : NotificationListener<NavigationNotification>(
                      onNotification: (n) {
                        if (_deep[t] != n.canHandlePop) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _deep[t] = n.canHandlePop) : null);
                        return true;
                      },
                      child: HeroMode(
                        enabled: false,
                        child: Navigator(
                          key: _navs[t],
                          onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => switch (t) {
                            Tab.home => Dashboard(ark: ark),
                            Tab.bible => BibleTab(key: _bible, ark: ark),
                            Tab.library => LibraryPage(ark: ark),
                            Tab.notes => NotesPage(key: _notes, ark: ark),
                            Tab.settings => SettingsPage(ark: ark),
                          }),
                        ),
                      ),
                    ),
          ])),
        );
        final typing = MediaQuery.viewInsetsOf(context).bottom > 0, one = MediaQuery.textScalerOf(context).scale(10) > 15;
        return PopScope(
          canPop: _tab == Tab.home && !(_deep[_tab] ?? false),
          onPopInvokedWithResult: (popped, _) {
            if (popped) return;
            final nav = _navs[_tab]!.currentState!;
            if (nav.canPop()) {
              nav.pop();
            } else if (_tab == Tab.notes && (_notes.currentState?.searching ?? false)) {
              _notes.currentState!.clear();
            } else {
              _go(Tab.home);
            }
          },
          child: Scaffold(
            body: Row(children: [
              if (wide)
                Material(
                  color: look.rail,
                  child: Align(
                  alignment: Alignment.topCenter,
                  widthFactor: 1,
                  child: SafeArea(
                    right: false,
                    child: SizedBox(
                      width: 116,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(vertical: low ? 4 : 14),
                        child: Column(children: [
                          if (!low) const Padding(padding: EdgeInsets.only(top: 6, bottom: 18), child: Rainbow(size: 58)),
                          for (final (i, (off, on, name)) in tabs.indexed)
                            Semantics(
                              button: true,
                              selected: _tab.index == i,
                              label: name,
                              excludeSemantics: true,
                              onTap: () => _go(Tab.values[i]),
                              child: InkWell(
                                key: ValueKey('tab $name'),
                                onTap: () => _go(Tab.values[i]),
                                borderRadius: look.tileShape,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: low ? 3 : 10, horizontal: 6),
                                  child: Column(children: [
                                    AnimatedContainer(duration: const Duration(milliseconds: 160), width: 84, height: low ? 38 : 50, alignment: Alignment.center, decoration: BoxDecoration(color: _tab.index == i ? look.railOn : look.railOn.withValues(alpha: 0), borderRadius: BorderRadius.circular(25)), child: AnimatedScale(scale: _tab.index == i ? 1.08 : 1, duration: Duration(milliseconds: still(context) ? 0 : 260), curve: Curves.easeOutBack, child: icon(_tab.index == i ? on : off, i, _tab.index == i ? look.railOnInk : look.railInk))),
                                    SizedBox(height: low ? 0 : 5),
                                    if (!low || !one) FittedBox(child: Text(name, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: _tab.index == i ? (look.rail == look.page ? look.ink : Colors.white) : look.railInk))),
                                  ]),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                  ),
                ),
              if (wide && look.rail == look.page && look.edged) Container(width: 1, color: look.line),
              Expanded(child: Stack(children: [Positioned.fill(child: body), Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: still(context) ? 0 : 200),
                    reverseDuration: Duration(milliseconds: still(context) ? 0 : 130),
                    switchInCurve: Curves.easeOutCubic,
                    layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [for (final b in before) IgnorePointer(child: b), ?now]),
                    transitionBuilder: (child, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(a), alignment: Alignment.bottomRight, child: child)),
                    child: switch (_cite) { null => null, final c => KeyedSubtree(key: ValueKey(c), child: _box(c)) },
                  ),
                )])),
            ]),
            bottomNavigationBar: wide || typing
                ? null
                : NavigationBar(
                    height: 66,
                    backgroundColor: look.card,
                    indicatorColor: look.railOn,
                    elevation: 0,
                    labelBehavior: one ? NavigationDestinationLabelBehavior.alwaysHide : null,
                    selectedIndex: _tab.index,
                    onDestinationSelected: (i) => _go(Tab.values[i]),
                    labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: look.ink)),
                    destinations: [for (final (i, (off, on, name)) in tabs.indexed) NavigationDestination(icon: icon(off, i, look.quiet), selectedIcon: icon(on, i, look.dark || look.railOnInk != Colors.white ? look.railOnInk : Colors.white), label: name)],
                  ),
          ),
        );
      });
}

/// The books, and beside them on a wide window the chapter.
class BibleTab extends StatefulWidget {
  const BibleTab({super.key, required this.ark});
  final Ark ark;
  @override
  State<BibleTab> createState() => BibleTabState();
}

class BibleTabState extends State<BibleTab> {
  Spot? _at;
  bool _wide = false;

  /// Shows [at] beside the books. False on a narrow window.
  bool show(Spot at) {
    if (_wide) setState(() => _at = at);
    return _wide;
  }

  Spot _first() {
    final ark = widget.ark, r = ark.reading.where((r) => r.at.isBible && r.at.chapter != null).firstOrNull;
    if (r != null) return Spot(r.at.book!, r.at.chapter!);
    final n = ark.study.notes.where((n) => n.chapter != null).firstOrNull;
    return n == null ? const Spot(1, 1) : Spot(n.book!, n.chapter!, verse: n.verse);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _wide = box.maxWidth >= 800;
        return ListenableBuilder(
          listenable: widget.ark,
          builder: (context, _) {
            final ark = widget.ark, study = ark.study, at = _wide ? _at ??= _first() : _at;
            final marks = study.bookmarks.where((b) => b.at.isBible && b.at.chapter != null).toList();
            final books = Scaffold(
              appBar: AppBar(title: const Text('Bible'), actions: [IconButton(tooltip: 'Search', icon: const Icon(Icons.search_rounded), onPressed: () => Go.of(context).tab(Tab.notes, search: true)), const SizedBox(width: 10)]),
              body: BookMap(study: study, selected: _wide ? at?.book : null, onOpen: (b) => Go.of(context).verse(b, study.opensAt(b)), below: [
                if (marks.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 22), child: Heading('Bookmarks', flush: true)),
                if (marks.isNotEmpty)
                  Panel(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [for (final b in marks) Line(icon: Icons.bookmark_rounded, title: b.title, under: b.snippet, onTap: () => Go.of(context).verse(b.at.book!, b.at.chapter!, b.verse))]),
                  ),
              ]),
            );
            if (!_wide) return books;
            return Row(children: [
              SizedBox(width: (box.maxWidth * .3).clamp(300, 400), child: books),
              Expanded(child: ChapterPage(key: ValueKey(at), ark: ark, start: at!)),
            ]);
          },
        );
      });
}

/// The front page: what's used most, and where things were left.
class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final look = Look.of(context), go = Go.of(context), study = ark.study, hour = DateTime.now().hour;
          final hello = hour < 5 || hour >= 18 ? 'Good evening' : hour < 12 ? 'Good morning' : 'Good afternoon';
          final reading = ark.reading, questions = ark.questions.length;
          return Scaffold(
            body: SafeArea(
              bottom: false,
              child: LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 760, big = MediaQuery.textScalerOf(context).scale(10) > 14, side = wide ? 28.0 : 16.0;
                const gap = SizedBox(width: 14, height: 14);
                final title = Text(hello, style: TextStyle(fontSize: wide ? 30 : 26, fontWeight: FontWeight.w800, color: look.ink));
                final search = SearchPill(hint: 'Search notes, pages and the Bible', onTap: () => go.tab(Tab.notes, search: true));
                final tiles = [
                  _tile(look, Icons.menu_book_rounded, 'Bible', () => go.tab(Tab.bible), main: true),
                  _tile(look, Icons.auto_stories_rounded, 'Publications', () => go.tab(Tab.library)),
                  _tile(look, Icons.add_rounded, 'New note', go.newNote),
                  _tile(look, Icons.edit_rounded, 'New page', () => go.page(null)),
                ];
                Widget pair(Widget a, Widget b, {int left = 1, int right = 1}) => wide ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: left, child: a), gap, Expanded(flex: right, child: b)]) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, gap, b]);
                return ListView(padding: EdgeInsets.fromLTRB(side, wide ? 26 : 16, side, 28), children: [
                  if (wide) Row(children: [Expanded(child: title), SizedBox(width: 380, child: search)]) else ...[title, const SizedBox(height: 12), search],
                  const SizedBox(height: 18),
                  if (wide && !big)
                    Row(children: [for (final (i, t) in tiles.indexed) ...[if (i > 0) gap, Expanded(child: t)]])
                  else if (big)
                    for (final t in tiles) Padding(padding: const EdgeInsets.only(bottom: 10), child: t)
                  else ...[
                    Row(children: [Expanded(child: tiles[0]), gap, Expanded(child: tiles[1])]),
                    gap,
                    Row(children: [Expanded(child: tiles[2]), gap, Expanded(child: tiles[3])]),
                  ],
                  gap,
                  if (questions > 0) ...[
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      colour: look.some,
                      child: Line(icon: Icons.help_outline_rounded, title: questions == 1 ? '1 question for you' : '$questions questions for you', under: 'Changed on two devices', end: Icon(Icons.chevron_right_rounded, color: look.accent), onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Questions(ark: ark)))),
                    ),
                    gap,
                  ],
                  if (study.notes.isEmpty && study.marks.isEmpty && ark.sources.isEmpty) ...[
                    Panel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Bring in your JW Library notes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
                        const SizedBox(height: 6),
                        Text(howToBring, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)),
                        const SizedBox(height: 14),
                        FilledButton.icon(onPressed: () => pickBackup(context, ark), icon: const Icon(Icons.download_rounded, size: 20), label: const Text('Choose a backup')),
                      ]),
                    ),
                    gap,
                  ],
                  pair(_reading(context, look, reading), ThisWeek(ark: ark)),
                  gap,
                  pair(_recent(context, look), _pages(context, look), left: 4, right: 3),
                ]);
              }),
            ),
          );
        },
      );

  Widget _tile(Look look, IconData icon, String name, VoidCallback tap, {bool main = false}) => Material(
        color: main ? look.fill : look.some,
        borderRadius: look.tileShape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Stack(children: [
            // The rainbow rises out of the main tile's corner.
            if (main) const Positioned(right: -46, bottom: 0, child: Rainbow(size: 124, faint: true)),
            Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: Row(children: [
              Icon(icon, size: 24, color: main ? Colors.white : look.accent),
              const SizedBox(width: 12),
              Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: main ? Colors.white : look.ink))),
            ]),
          )]),
        ),
      );

  void _open(BuildContext context, Read r) => r.at.isBible ? Go.of(context).verse(r.at.book!, r.at.chapter!) : Go.of(context).document(r.at.publication, r.at.document!);

  Widget _reading(BuildContext context, Look look, List<Read> all) {
    final first = all.firstOrNull, study = ark.study;
    var notes = 0, marks = 0;
    if (first != null) {
      if (first.at.isBible) {
        notes = study.notes.where((n) => n.book == first.at.book && n.chapter == first.at.chapter).length;
        marks = study.marks.where((m) => m.book == first.at.book && m.chapter == first.at.chapter).length;
      } else {
        notes = study.onDocument(first.at.document!).length;
        marks = study.inDocuments[first.at.document!]?.length ?? 0;
      }
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Heading('Continue reading', flush: true)),
        if (first == null)
          Line(icon: Icons.menu_book_rounded, title: 'Open the Bible', under: 'What you read shows up here', onTap: () => Go.of(context).tab(Tab.bible))
        else
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _open(context, first),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(first.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 23, height: 1.3, fontWeight: FontWeight.w700, color: look.ink)),
                Text(holds(notes, marks), style: TextStyle(fontSize: 14, height: 1.5, color: look.quiet)),
              ]),
            ),
          ),
        if (all.length > 1) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final r in all.skip(1).take(3)) Pill(r.title, onTap: () => _open(context, r))])),
      ]),
    );
  }

  Widget _recent(BuildContext context, Look look) {
    final notes = ark.study.notes.take(4).toList();
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Heading('Recent notes', flush: true)),
        if (notes.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: Text('Your newest notes show up here.', style: TextStyle(fontSize: 14, color: look.quiet))),
        for (final n in notes)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Go.of(context).note(n),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 3, right: 12), decoration: BoxDecoration(color: look.dot(n.colour), shape: BoxShape.circle)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(n.place, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent)),
                    if (n.title.isNotEmpty) Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.35, fontWeight: FontWeight.w700, color: look.ink)),
                    if (n.text.isNotEmpty) Text(n.text.replaceAll('\n', '  '), maxLines: n.title.isEmpty ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.35, color: look.quiet)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _pages(BuildContext context, Look look) {
    final pages = ark.study.pages.take(4).toList(), now = DateTime.now();
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Heading('Pages', flush: true)),
        if (pages.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: Text('For longer notes: talks, projects, studies. They stay in Ark.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet))),
        for (final p in pages)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Go.of(context).page(p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(p.title.isEmpty ? 'No title' : p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.35, fontWeight: FontWeight.w700, color: look.ink)),
                Text([if (p.section.isNotEmpty) p.section, dayName(p.changed, now)].join(', '), style: TextStyle(fontSize: 13, color: look.quiet)),
              ]),
            ),
          ),
      ]),
    );
  }
}
