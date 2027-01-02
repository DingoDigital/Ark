import 'dart:math';
import 'dart:async';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart' show PlatformException;

import 'answer.dart';
import 'ark.dart';
import 'awake.dart';
import 'backups.dart';
import 'bookmarks.dart';
import 'cover.dart';
import 'follow.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'options.dart';
import 'motion.dart' show pop;
import 'parts.dart';
import 'pasted.dart';
import 'prepare.dart';
import 'passages.dart';
import 'reader/article.dart';
import 'reader/own.dart';
import 'reader/shelf.dart';
import 'search.dart' show Index;
import 'study.dart';
import 'twin.dart';

/// A week's meeting parts, found on jw.org and kept: this week's first, and
/// any other by the arrows.
class ThisWeek extends StatefulWidget {
  const ThisWeek({super.key, required this.ark, this.main = false, this.beside = false});
  final Ark ark;

  /// The head of the Library, not one card among others.
  final bool main;

  /// Room for the two meetings next to each other.
  final bool beside;
  @override
  State<ThisWeek> createState() => _ThisWeekState();
}

class _ThisWeekState extends State<ThisWeek> {
  int _by = 0;
  List<Meeting>? _all;
  DateTime get _monday {
    final m = Shelf.mondayOf(DateTime.now());
    return DateTime(m.year, m.month, m.day + 7 * _by);
  }

  // The week it's of, and when it was looked for. Ark can stay open for days,
  // and the connection may come back.
  DateTime? _of, _asked;
  late final _life = AppLifecycleListener(onResume: _again);

  @override
  void initState() {
    super.initState();
    _life;
    _get();
  }

  @override
  void didUpdateWidget(ThisWeek old) {
    super.didUpdateWidget(old);
    _again();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  void _again() {
    if (_of != _monday) {
      _all = null;
    } else if (_all?.isNotEmpty != false || DateTime.now().difference(_asked!).inSeconds < 60) {
      return;
    }
    _get();
  }

  Future<void> _get() async {
    final of = _of = _monday;
    _asked = DateTime.now();
    final all = await widget.ark.shelf.week(of).onError((_, _) => const []);
    if (mounted && of == _of) setState(() => _all = all);
  }

  void _go(int by) {
    setState(() {
      _by = by;
      _all = null;
    });
    _get();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), all = _all, monday = _monday, sunday = DateTime(monday.year, monday.month, monday.day + 6), main = widget.main;
    final name = switch (_by) { 0 => 'This week', 1 => 'Next week', -1 => 'Last week', _ => '${dayMonth(monday)} to ${dayMonth(sunday)}' };
    return Panel(
      colour: main ? look.some : null,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(header: true, child: Text(name, style: TextStyle(fontSize: main ? 20 : 15, fontWeight: FontWeight.w800, color: look.ink))),
                if (_by.abs() < 2) Text('${dayMonth(monday)} to ${dayMonth(sunday)}', style: TextStyle(fontSize: 13, color: look.quiet)),
              ]),
            ),
          ),
          if (_by != 0) TextButton(onPressed: () => _go(0), child: const Text('Today')),
          IconButton(tooltip: 'Show the week before', icon: const Icon(Icons.chevron_left_rounded), onPressed: () => _go(_by - 1)),
          IconButton(tooltip: 'Show the next week', icon: const Icon(Icons.chevron_right_rounded), onPressed: () => _go(_by + 1)),
        ]),
        const SizedBox(height: 4),
        Builder(builder: (context) {
          final beside = widget.beside && MediaQuery.textScalerOf(context).scale(10) <= 14, cover = main ? 74.0 : 54.0;
          Widget quiet(String t) => ConstrainedBox(constraints: BoxConstraints(minHeight: cover * 1.32 + 20), child: Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(t, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)))));
          if (all == null) return quiet('Looking on jw.org…');
          if (all.isEmpty) return quiet(_by == 0 ? 'Shows the workbook and Watchtower study when there\'s a connection.' : 'Nothing for this week here yet.');
          final cards = [for (final m in all) _meeting(context, look, m, cover)], go = Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.fromLTRB(8, 2, 8, 0), child: TextButton.icon(onPressed: () => openPrepare(context, widget.ark, monday), icon: const Icon(Icons.checklist_rounded, size: 19), label: const Text('Prepare'))));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (beside) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final c in cards) Expanded(child: c)]) else ...cards,
            go,
          ]);
        }),
      ]),
    );
  }

  Widget _meeting(BuildContext context, Look look, Meeting m, double cover) {
    final study = widget.ark.study, notes = study.onDocument(m.document).length, marks = study.inDocuments[m.document]?.length ?? 0;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Go.of(context).document(m.publication, m.document),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(children: [
          Cover(shelf: widget.ark.shelf, publication: m.publication, width: cover),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent)),
              Text(m.workbook ? 'Our Christian Life and Ministry' : m.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
              if (Prep(widget.ark).said(m.document) case final said when said.isNotEmpty || notes + marks > 0) Padding(padding: const EdgeInsets.only(top: 3), child: Text([if (said.isNotEmpty) said, if (notes + marks > 0) holds(notes, marks)].join(', '), style: TextStyle(fontSize: 13, color: look.quiet))),
            ]),
          ),
        ]),
      ),
    );
  }
}

const _short = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String dayMonth(DateTime d) => '${d.day} ${_short[d.month - 1]}';

enum _Order {
  newest('Newest first'),
  name('By name'),
  most('Most notes first');

  const _Order(this.label);
  final String label;
}

/// Publications, by what they are: this week's first, then a row for each
/// kind. A kind on its own, a search or "With my notes" is a grid.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.ark});
  final Ark ark;
  @override
  State<LibraryPage> createState() => LibraryPageState();
}

class LibraryPageState extends State<LibraryPage> {
  final _words = TextEditingController();
  var _order = _Order.newest;
  Sort? _kind;
  /// Only what holds something of his, or was added by him. Kept for next time.
  late bool _mine = widget.ark.choice('library used', false);
  void _only(bool on) {
    setState(() => _mine = on);
    ark.choose('library used', on);
  }
  Set<String> _now = const {};
  Ark get ark => widget.ark;

  bool get deeper => _kind != null || _words.text.isNotEmpty;
  void clear() => setState(() {
        _kind = null;
        _words.clear();
      });

  @override
  void initState() {
    super.initState();
    ark.askNames().ignore();
    // The start of each row, before it's scrolled to.
    Covers.on(ark.shelf).ahead([
      ...ark.study.used.where(hasName).take(40),
      for (final s in _order1) ..._sorted(_offered.where((k) => sortOf(k) == s), const {}, _Order.newest).take(10),
    ]);
    ark.shelf.week(DateTime.now()).then((w) => mounted ? setState(() => _now = {for (final m in w) m.publication}) : null, onError: (_) {});
  }

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  /// Everything that can be read here, and whatever else holds a note.
  late final List<String> _offered = [for (final p in publications.values) if (p.text) ...issuesOf(p.symbol, DateTime.now())];
  static const _order1 = [Sort.own, Sort.watchtower, Sort.workbook, Sort.book, Sort.brochure, Sort.daily, Sort.awake, Sort.tract, Sort.yearbook, Sort.programme, Sort.series, Sort.bible, Sort.other];

  static int _year(String key) {
    final issue = int.parse(key.split('|').last), known = publications[key.split('|').first];
    return issue > 0 ? issue : (known?.year ?? 0) * 10000;
  }

  Index<String>? _names;
  var _namesOf = -1;

  /// Those among [all] that [words] mean: a name, a date, a short sign.
  Iterable<String> _called(Set<String> all, String words) {
    final now = Object.hashAll(all);
    if (_names == null || _namesOf != now) {
      _namesOf = now;
      _names = Index(all.toList(), (k) => [(publicationName(k), 1), ('${k.split('|').first} ${sortOf(k).label}', .6)]);
    }
    return _names!.find(words, most: 300).map((h) => h.item);
  }

  List<String> _sorted(Iterable<String> keys, Map<String, ({String key, int notes, int marks})> held, [_Order? order]) {
    int many(String k) => (held[k]?.notes ?? 0) * 1000 + (held[k]?.marks ?? 0);
    int byName(String a, String b) => publicationName(a).toLowerCase().compareTo(publicationName(b).toLowerCase());
    int byYear(String a, String b) => _year(b) != _year(a) ? _year(b).compareTo(_year(a)) : byName(a, b);
    return keys.toList()
      ..sort((a, b) => switch (order ?? _order) {
            _Order.newest => byYear(a, b),
            _Order.name => _year(a) > 0 && a.split('|').first == b.split('|').first ? byYear(a, b) : byName(a, b),
            _Order.most => many(a) != many(b) ? many(b).compareTo(many(a)) : byYear(a, b),
          });
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), held = {for (final p in ark.study.publications) if (hasName(p.key)) p.key: p}, words = _words.text.trim(), used = {for (final k in ark.study.used) if (hasName(k)) k};
          final own = [for (final f in ark.own) f.key], every = {...own, if (!_mine) ..._offered, ...used}, kinds = [for (final s in _order1) if (every.any((k) => sortOf(k) == s)) s];
          final wide = MediaQuery.sizeOf(context).width >= 720;
          final Widget? back = _kind == null ? null : IconButton(tooltip: 'All publications', icon: const Icon(Icons.arrow_back_rounded), onPressed: clear);
          return Scaffold(
            appBar: AppBar(leading: back, title: deeper ? Text(_kind?.label ?? 'Library') : const Big('Library'), actions: [Tops([
              addFileButton(context, ark),
              if (deeper)
                OptButton(tooltip: 'Sort', icon: Icons.sort_rounded, all: () => [for (final o in _Order.values) Opt(null, o.label, () => setState(() => _order = o), on: o == _order)]),
            ])]),
            // The covers a screen further on are fetched before they're scrolled to.
            body: CustomScrollView(key: PageStorageKey('$_kind'), scrollCacheExtent: ScrollCacheExtent.pixels(MediaQuery.sizeOf(context).height), slivers: [
              SliverList.list(children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: SearchPill(hint: 'Find a publication', controller: _words, onChanged: (_) => setState(() {}))),
                if (!deeper) Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 12), child: ThisWeek(ark: ark, main: true, beside: MediaQuery.sizeOf(context).width >= 760)),
                _pills(kinds, used.isNotEmpty),
              ]),
              if (!deeper) ...[
                if (held.isNotEmpty && !_mine) ..._row(context, look, 'With my notes', _sorted(held.keys, held, _Order.most), held, () => _only(true)),
                if (own.isNotEmpty) ..._row(context, look, Sort.own.label, _sorted(own, held, _Order.name), held, () => setState(() => _kind = Sort.own)),
                for (final s in kinds)
                  if (s != Sort.own) ..._row(context, look, s.label, _sorted((_mine ? used : _offered).where((k) => sortOf(k) == s), held, _Order.newest), held, () => setState(() => _kind = s)),
              ] else
                ..._found(context, look, [
                  for (final k in words.isEmpty ? every : _called(every, words))
                    if (_kind == null || sortOf(k) == _kind) k,
                ], held, kinds),
              if (_mine && words.isNotEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: Align(alignment: Alignment.centerLeft, child: Pill('Also look in all the others', icon: Icons.manage_search_rounded, onTap: () => _only(false))))),
              SliverToBoxAdapter(child: SizedBox(height: wide ? 32 : 24)),
            ]),
          );
        },
      );

  Widget _pills(List<Sort> kinds, bool mine) {
    final all = [
      if (mine || _mine) Pill('Ones I use', icon: Icons.sticky_note_2_outlined, on: _mine, onTap: () => _only(!_mine)),
      for (final s in kinds) Pill(s.label, on: _kind == s, onTap: () => setState(() => _kind = _kind == s ? null : s)),
    ];
    return ScrollConfiguration(
      behavior: const Dragged(),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: Row(children: [for (final p in all) Padding(padding: const EdgeInsets.only(right: 6), child: p)])),
    );
  }

  List<Widget> _row(BuildContext context, Look look, String name, List<String> keys, Map<String, ({String key, int notes, int marks})> held, VoidCallback all) {
    final issues = keys.isNotEmpty && keys.every((k) => k.split('|').first == keys.first.split('|').first);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 10, 0),
          child: Row(children: [
            Expanded(child: Semantics(header: true, child: Text(name, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: look.ink)))),
            if (keys.length > 3) TextButton(onPressed: all, child: Text('See all ${keys.length}')),
          ]),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: _tall(context),
          child: ScrollConfiguration(
            behavior: const Dragged(),
            child: ListView.builder(scrollDirection: Axis.horizontal, scrollCacheExtent: const ScrollCacheExtent.pixels(400), padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: keys.length.clamp(0, 24), itemBuilder: (context, i) => SizedBox(width: 128, child: _Book(ark: ark, publication: keys[i], name: issues ? _issue(keys[i]) : _named(keys[i]), held: held[keys[i]], now: _now.contains(keys[i])))),
          ),
        ),
      ),
    ];
  }

  static double _tall(BuildContext context) => 172 + MediaQuery.textScalerOf(context).scale(58);
  static String _issue(String key) => key.endsWith('|0') ? publicationName(key) : publicationName(key).split(', ').last;

  /// In a grid, under a heading for each kind when there's more than one.
  List<Widget> _found(BuildContext context, Look look, List<String> keys, Map<String, ({String key, int notes, int marks})> held, List<Sort> kinds) {
    if (keys.isEmpty) return [SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(30), child: Text('Nothing matches.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))))];
    final flat = _kind != null || _order == _Order.most;
    return [
      for (final s in flat ? [null] : kinds)
        if (_sorted(keys.where((k) => s == null || sortOf(k) == s), held) case final some when some.isNotEmpty) ...[
          if (s != null) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 2), child: Semantics(header: true, child: Text(s.label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: look.ink))))),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 150, mainAxisExtent: _tall(context)),
              itemCount: some.length,
              itemBuilder: (context, i) => _Book(ark: ark, publication: some[i], name: s != null || _kind != null ? _named(some[i]) : publicationName(some[i]), held: held[some[i]], now: _now.contains(some[i])),
            ),
          ),
        ],
    ];
  }

  /// "January 2026" is enough among Watchtowers.
  static String _named(String key) => const {'w', 'mwb', 'g'}.contains(key.split('|').first) ? _issue(key) : key.startsWith('wp|') && !key.endsWith('|0') ? '${_issue(key)}, public' : publicationName(key);
}

Widget addFileButton(BuildContext context, Ark ark) => MediaQuery.sizeOf(context).width >= 720
    ? TextButton.icon(onPressed: () => addFile(context, ark), icon: const Icon(Icons.upload_file_rounded, size: 20), label: const Text('Add a file'))
    : IconButton(tooltip: 'Add a file', icon: const Icon(Icons.upload_file_rounded), onPressed: () => addFile(context, ark));

/// Adds a file of one's own, and opens it.
Future<void> addFile(BuildContext context, Ark ark) async {
  if (!await ask(context, 'Add a file of your own', 'For what jw.org doesn\'t offer. Ark opens PDF, .jwpub, EPUB, Word (.docx), text and .html files.\n\nThe file is encrypted and stays on this device: it\'s never sent anywhere, and never cleared to make room. Add it on each device you want to read it on. Your highlights and notes go to your other devices as always.', yes: 'Choose a file') || !context.mounted) return;
  await openOwn(context, ark, ark.native.pickBook);
}

final ownKinds = RegExp(r'\.(pdf|jwpub|epub|docx|txt|html?)$', caseSensitive: false);

/// [name] with the ending that fits what's in the file, for one that came with
/// none or another: phones hand on a .jwpub as .bin or .zip.
String rightName(String name, Uint8List bytes) {
  if (ownKinds.hasMatch(name) || name.toLowerCase().endsWith('.jwlibrary') || bytes.length < 4) return name;
  final dot = name.lastIndexOf('.'), stem = dot < 1 ? name : name.substring(0, dot);
  if (bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46) return '$stem.pdf';
  if (bytes[0] != 0x50 || bytes[1] != 0x4b) return name;
  try {
    final names = {for (final f in ZipDecoder().decodeBytes(bytes)) f.name};
    if (names.contains('manifest.json')) return '$stem.${names.contains('contents') ? 'jwpub' : 'jwlibrary'}';
    if (names.contains('META-INF/container.xml') || names.any((n) => n.startsWith('OEBPS/'))) return '$stem.epub';
    if (names.contains('word/document.xml')) return '$stem.docx';
  } catch (_) {
    // Not a whole file. What reads it says so.
  }
  return name;
}

/// A file that was shared to Ark or opened with it: a publication goes to the
/// library, anything else is looked at as a backup.
Future<void> takeFile(BuildContext context, Ark ark, String name, Uint8List bytes) {
  final called = rightName(name, bytes);
  return ownKinds.hasMatch(called) ? openOwn(context, ark, () async => (called, bytes)) : takeBackup(context, ark, bytes);
}

Future<void> openOwn(BuildContext context, Ark ark, Future<(String, Uint8List)?> Function() get) async {
  String? key, wrong;
  try {
    final got = await get();
    if (got == null) return;
    key = await ark.addOwn(rightName(got.$1, got.$2), got.$2);
    Covers.on(ark.shelf).forget(key);
  } on ShelfError catch (e) {
    wrong = e.message;
  } on PlatformException catch (e) {
    wrong = e.message;
  } catch (_) {
    wrong = 'That file couldn\'t be added.';
  }
  if (!context.mounted) return;
  key == null ? say(context, wrong ?? 'That file couldn\'t be added.') : Go.of(context).publication(key);
}

/// Adds one after the other, so only one is ever in memory, and says how it went.
Future<void> addMany(BuildContext context, Ark ark, List<Future<(String, Uint8List)> Function()> all) async {
  final adding = Adding(ark);
  for (final get in all) {
    try {
      final (name, bytes) = await get();
      await adding.add(name, bytes);
    } catch (_) {
      adding.missed('It couldn\'t be read.');
    }
  }
  if (context.mounted) adding.done(context);
}

/// Many files for the library, and how it went.
class Adding {
  Adding(this.ark);
  final Ark ark;
  final _not = <String>[];
  var _wrong = '', _added = 0;

  Future<void> add(String name, Uint8List bytes) async {
    try {
      Covers.on(ark.shelf).forget(await ark.addOwn(rightName(name, bytes), bytes));
      _added++;
    } catch (e) {
      missed(e is ShelfError ? e.message : 'It couldn\'t be added.', name);
    }
  }

  void missed(String why, [String name = '']) {
    _not.add(name);
    _wrong = why;
  }

  void done(BuildContext context) {
    final n = _added, not = _not, wrong = _wrong;
    if (n > 0) Go.of(context).tab(Tab.library);
    say(context, ['$n ${n == 1 ? 'file' : 'files'} added to the Library.', if (not.length == 1) '${not.single.isEmpty ? 'One' : '"${not.single}"'} wasn\'t: $wrong', if (not.length > 1) '${not.length} weren\'t. The last of them: $wrong'].join(' '));
  }
}

Future<void> dropFile(BuildContext context, Ark ark, OwnFile f) async {
  if (!await ask(context, 'Remove "${f.name}" from this device?', 'The file goes; your highlights and notes stay, and show again if you add it again.', yes: 'Remove')) return;
  Covers.on(ark.shelf).forget(f.key);
  await ark.dropOwn(f);
}

/// Rows that can also be dragged with a mouse.
class Dragged extends MaterialScrollBehavior {
  const Dragged();
  @override
  Set<PointerDeviceKind> get dragDevices => PointerDeviceKind.values.toSet();
}

class _Book extends StatelessWidget {
  const _Book({required this.ark, required this.publication, required this.name, this.held, this.now = false});
  final Ark ark;
  final String publication, name;
  final ({String key, int notes, int marks})? held;

  /// Studied this week.
  final bool now;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), small = TextStyle(fontSize: 12, height: 1.4, color: look.quiet);
    return Held(title: () => publicationName(publication), all: () => pubOptions(context, publication), child: InkWell(
      borderRadius: look.tileShape,
      onTap: () => Go.of(context).publication(publication),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            foregroundDecoration: now ? BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: look.accent, width: 3.5)) : null,
            child: Cover(shelf: ark.shelf, publication: publication, width: 108),
          ),
          const SizedBox(height: 7),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
          if (now) Flexible(child: Text('This week', maxLines: 1, style: small.copyWith(fontWeight: FontWeight.w800, color: look.accent))) else if (held != null) Flexible(child: Text(holds(held!.notes, held!.marks), maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
        ]),
      ),
    ));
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
  Widget build(BuildContext context) => Follow(
        to: widget.ark,
        builder: (context, _) {
          final look = Look.of(context), study = widget.ark.study, v = _volume, name = publicationName(widget.publication);
          final all = v != null
              ? [for (final c in v.contents) (c.document, c.title)]
              : {
                  for (final t in [...study.titles.keys, for (final n in study.notes) ?n.at?.key, ...study.elsewhere.keys].map(Place.parse))
                    if (t.publication == widget.publication && t.document != null) t.document!: (t.document!, study.titles[t.key] ?? 'A part of it'),
                }.values.toList();
          return Scaffold(
            appBar: AppBar(title: Text(name)),
            body: NarrowRows(width: 860, above: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                child: Row(children: [
                  Cover(shelf: widget.ark.shelf, publication: widget.publication, width: 96),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(v?.name ?? name, style: TextStyle(fontFamily: serif, fontSize: 24, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
                      const SizedBox(height: 6),
                      Text(_wrong ?? (v == null ? 'Opening…' : v.own ? 'Your own file. It stays on this device.' : 'Opens page by page, and stays here once read.'), style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
                    ]),
                  ),
                ]),
              ),
              if (all.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Panel(child: Text(v == null && _wrong == null ? 'Opening…' : 'Nothing to show yet.', style: TextStyle(color: look.quiet)))),
            ], count: all.length, row: (i) {
              final (id, title) = all[i];
              final notes = study.onDocument(id).length, marks = study.inDocuments[id]?.length ?? 0;
              return Line(title: title, under: notes + marks == 0 ? null : holds(notes, marks), onTap: () => Go.of(context).document(widget.publication, id));
            }),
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

class _ArticlePageState extends State<ArticlePage> with KeepsAwake {
  @override
  Awake get awake => widget.ark.awake;
  Volume? _volume;
  Article? _article;
  String? _wrong;
  late String _publication = widget.publication;
  late int _document = widget.document;
  Meeting? _meeting;
  bool _busy = true;
  final _zoom = ValueNotifier(1.0);

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _get();
  }

  /// Another part of it, or another week. What's here stays until it's come.
  void _to(String publication, int document) {
    if (publication == _publication && document == _document) return;
    _publication = publication;
    _document = document;
    _get();
  }

  Future<void> _get() async {
    final want = _document;
    setState(() {
      _wrong = null;
      _busy = true;
    });
    try {
      final shelf = widget.ark.shelf, v = await shelf.open(_publication), a = await shelf.article(v, want);
      final weeks = await shelf.weeks(v).onError((_, _) => const []);
      if (!mounted || want != _document) return;
      setState(() {
        _volume = v;
        _article = a;
        _meeting = weeks.where((m) => m.document == want).firstOrNull;
        _busy = false;
      });
      widget.ark.reads(_at, _title);
      if (v.language == 0) widget.ark.learnFrom(_publication, want, [for (final b in a.blocks) b.text]).ignore();
      unawaited(shelf.tidy());
    } catch (e) {
      if (!mounted || want != _document) return;
      setState(() {
        _wrong = e is ShelfError ? e.message : 'This couldn\'t be opened.';
        _busy = false;
        if (_volume?.key != _publication) _volume = null;
        _article = _meeting = null;
      });
    }
  }

  /// The week before or after, over one without a study such as the Memorial's;
  /// in anything else the part before or after.
  Future<void> _step(int way) async {
    final m = _meeting, v = _volume;
    if (_busy) return;
    if (m == null) {
      final all = v?.contents ?? const [], i = all.indexWhere((c) => c.document == _document) + way;
      if (i >= 0 && i < all.length) _to(_publication, all[i].document);
      return;
    }
    setState(() => _busy = true);
    Meeting? to;
    for (var n = 1; n <= 3 && to == null; n++) {
      to = await widget.ark.shelf.meeting(m.publication.split('|').first, DateTime(m.monday.year, m.monday.month, m.monday.day + 7 * n * way)).onError((_, _) => null);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    to == null ? say(context, way > 0 ? 'The next week isn\'t out yet, or there\'s no connection.' : 'The week before isn\'t there, or there\'s no connection.') : _to(to.publication, to.document);
  }

  /// An outline that came as a file: its words in a study, to go on with.
  Future<void> _toStudy() async {
    final ark = widget.ark, v = _volume, go = Go.of(context), several = (v?.contents.length ?? 0) > 1;
    if (v == null) return;
    final all = await pop<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Make a study of it'),
        content: const Text('Its words go into a new study, with their headings and lists, for you to go on with. Like every study that goes to your other devices. The file itself stays here.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          if (several) TextButton(onPressed: () => Navigator.pop(context, false), child: Text(v.pdf == null ? 'Only this part' : 'Only this page')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(several ? 'All of it' : 'Make it')),
        ],
      ),
    );
    if (all == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final blocks = <Block>[];
      for (final c in v.contents) {
        if (!all && c.document != _document) continue;
        blocks.addAll((await ark.shelf.article(v, c.document)).blocks);
      }
      final rich = studyOf(blocks), id = Ark.newId();
      if (rich.text.trim().isEmpty) {
        if (mounted) say(context, 'There are no words in it that Ark can read: it may be a scan.');
        return;
      }
      // A whole book isn't an outline.
      if (rich.text.length > 400000) {
        if (mounted) say(context, 'That\'s too long for one study. Take one part of it.');
        return;
      }
      // Its name stays here with the file: the title is what stands on top in it.
      final top = rich.lines.first.block['header'] != null && rich.lines.length > 1 ? rich.lines.removeAt(0).words.trim() : '';
      await ark.savePage(id, title: top, text: rich.text, rich: rich.kept, section: '');
      go.page(ark.study.page(id), id: id);
    } on ShelfError catch (e) {
      if (mounted) say(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _can(int way) {
    if (_meeting != null) return true;
    final all = _volume?.contents ?? const [], i = all.indexWhere((c) => c.document == _document);
    return i >= 0 && i + way >= 0 && i + way < all.length;
  }

  /// JW Library's own name for this place where it's known, so notes join.
  Place get _at {
    final study = widget.ark.study;
    // Going through every note is only needed when they've changed.
    if (_atFor case (final s, final d, final p, final at) when identical(s, study) && d == _document && p == _publication) return at;
    final at = _find(study);
    _atFor = (study, _document, _publication, at);
    return at;
  }

  (Study, int, String, Place)? _atFor;
  final _fold = ValueNotifier(0.0);
  Place _find(Study study) => study.article(_publication, _document, _volume?.language ?? 0);

  String get _title => _volume?.contents.where((c) => c.document == _document).firstOrNull?.title ?? _article?.title ?? widget.ark.study.titles[_at.key] ?? publicationName(_publication);

  static String _week(DateTime monday) {
    final now = Shelf.mondayOf(DateTime.now()), sunday = DateTime(monday.year, monday.month, monday.day + 6);
    return '${monday == now ? 'This week, ' : ''}${dayMonth(monday)} to ${dayMonth(sunday)}';
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: widget.ark,
        builder: (context, _) {
          final ark = widget.ark, study = ark.study, a = _article, at = _at, title = _title;
          final notes = study.onDocument(_document), marks = study.inDocuments[_document] ?? const <Mark>[];
          final pids = {for (final b in a?.blocks ?? const <Block>[]) ?b.pid};
          Put put(int? pid) => Put(at, block: pid == null ? null : [1, pid], title: title);
          var hidden = 0;
          final v = _volume, plan = a?.plan, pdf = v?.pdf, looks = plan != null && pdf != null && (pids.isEmpty || ark.pdfAsPage), jw = ark.inJw(_publication);
          final leaf = plan == null ? 0 : v!.contents.indexWhere((c) => c.document == _document);
          return Headed(
            fold: _fold,
            // With room for a letter or two it's left out: it stands on the page.
            bar: AppBar(titleSpacing: 0, title: LayoutBuilder(builder: (context, box) => box.maxWidth < 96 ? const SizedBox.shrink() : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_meeting == null && MediaQuery.sizeOf(context).width < 480) Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, height: 1.2)) else Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (_meeting != null) Text(_week(_meeting!.monday), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Look.of(context).quiet)),
            ])), bottom: _busy && a != null ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3)) : null, actions: [Tops([
              if (_can(-1) || _can(1)) ...[
                IconButton(tooltip: _meeting == null ? 'Part before' : 'Week before', icon: const Icon(Icons.chevron_left_rounded), onPressed: _can(-1) ? () => _step(-1) : null),
                IconButton(tooltip: _meeting == null ? 'Next part' : 'Next week', icon: const Icon(Icons.chevron_right_rounded), onPressed: _can(1) ? () => _step(1) : null),
              ],
              const BesideButton(Half.writes),
              NotesButton(ark: ark),
              if (!isOwnPlace(at.publication)) BookmarkButton(ark: ark, here: Put(at, title: title)),
              if (jw) IconButton(tooltip: 'Open in JW Library', icon: const Icon(Icons.open_in_new_rounded), onPressed: () => ark.native.document(_document)),
              if (isOwnPlace(at.publication) && (pids.isNotEmpty || (v?.contents.length ?? 0) > 1)) IconButton(tooltip: 'Make a study of it', icon: const Icon(Icons.history_edu_rounded), onPressed: _toStudy),
              const SizedBox(width: 10),
            ])]),
            body: a == null && _wrong == null
                ? const Empty('Opening…')
                : Passages(
                    key: ValueKey((a == null, _document, looks)),
                    ark: ark,
                    fold: _fold,
                    target: _document == widget.document ? widget.paragraph : null,
                    asides: a?.asides ?? const {},
                    refs: a?.refs ?? const {},
                    live: looks ? (plan: plan, draw: (w) => pdf.picture(leaf, w), zoom: _zoom) : null,
                    top: [
                      if (plan != null) _PdfBar(looks: looks, words: pids.isNotEmpty, zoom: _zoom, onLooks: (v) => ark.choose('pdf page', v)),
                      if (_wrong != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 0, 14),
                          child: Panel(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_wrong!, style: const TextStyle(fontSize: 15, height: 1.45)),
                              const SizedBox(height: 12),
                              Wrap(spacing: 8, runSpacing: 8, children: [if (jw) FilledButton(onPressed: () => ark.native.document(_document), child: const Text('Open in JW Library')), OutlinedButton(onPressed: _get, child: const Text('Try again'))]),
                            ]),
                          ),
                        ),
                    ],
                    bottom: [
                      if (plan != null && _can(1)) Padding(padding: const EdgeInsets.fromLTRB(10, 14, 0, 0), child: Align(alignment: Alignment.centerLeft, child: Pill('Next page', icon: Icons.arrow_forward_rounded, onTap: () => _step(1)))),
                    ],
                    all: [
                      Passage(
                        id: 0,
                        addLabel: plan == null ? 'Note on this article' : 'Note on this page',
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
                            onOpen: b.pid == null || !jw ? null : () => ark.native.document(_document),
                            notes: b.pid == null ? const [] : notes.where((n) => n.paragraph == b.pid).toList(),
                            picture: b.kind == BlockKind.answer ? AnswerBox(key: ValueKey(b.box), ark: ark, at: at, box: b.box, title: title) : b.picture == null || v == null ? null : _Picture(shelf: ark.shelf, volume: v, src: b.picture!, about: b.about),
                          ),
                    ],
                  ),
          );
        },
      );
}

/// Over a page of a PDF: as it looks or only its words, and how close.
class _PdfBar extends StatelessWidget {
  const _PdfBar({required this.looks, required this.words, required this.zoom, required this.onLooks});
  final bool looks, words;
  final ValueNotifier<double> zoom;
  final ValueChanged<bool> onLooks;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 0, 10),
        child: Row(children: [
          if (words)
            SizedBox(width: 170, child: Segments<bool>(all: const [(true, 'Page', null), (false, 'Text', null)], chosen: looks, onPick: onLooks))
          else
            Expanded(child: Text('This page has no words Ark can read, so notes go on the whole page.', style: TextStyle(fontSize: 14, color: Look.of(context).quiet))),
          if (words) const Spacer(),
          if (looks)
            ValueListenableBuilder(
              valueListenable: zoom,
              builder: (_, z, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Smaller', icon: const Icon(Icons.zoom_out_rounded), onPressed: z <= 1 ? null : () => zoom.value = max(1, z / 1.3)),
                IconButton(tooltip: 'Bigger', icon: const Icon(Icons.zoom_in_rounded), onPressed: z >= 5 ? null : () => zoom.value = min(5, z * 1.3)),
              ]),
            ),
        ]),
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
