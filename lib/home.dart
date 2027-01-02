import 'dart:async';
import 'dart:io';
import 'dart:math' show max;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';

import 'along.dart';
import 'ark.dart';
import 'asked.dart';
import 'bible_looks.dart';
import 'bookmarks.dart';
import 'audio.dart';
import 'backing.dart';
import 'backups.dart';
import 'find_page.dart';
import 'book_map.dart';
import 'browse.dart';
import 'catching.dart';
import 'chapter.dart';
import 'cover.dart';
import 'daily_page.dart';
import 'desktop.dart';
import 'follow.dart';
import 'shut.dart';
import 'window.dart';
import 'flight.dart';
import 'go.dart';
import 'jw/place.dart' show hasName;
import 'library.dart';
import 'look.dart';
import 'motion.dart';
import 'notes.dart';
import 'olive.dart';
import 'bubble.dart' show noteName;
import 'options.dart';
import 'parts.dart';
import 'prepare.dart';
import 'talk.dart' show TalkWaiting;
import 'questions.dart';
import 'reader/quote.dart';
import 'rich.dart' show glance;
import 'settings.dart';
import 'recording.dart';
import 'scripture.dart';
import 'safe.dart';
import 'steady.dart';
import 'twin.dart';
import 'study.dart';
import 'tags.dart';
import 'update.dart';
import 'verse_box.dart';
import 'writing.dart' show PageEditor, folderName, openSticky;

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

  /// What's done once a day, for an Ark that stays open.
  late final _covers = Timer(const Duration(seconds: 5), () => Covers.on(ark.shelf).ahead(ark.study.used.where(hasName).take(40)));
  late final _hourly = Timer.periodic(const Duration(hours: 1), (_) {
    ark.copies.daily().ignore();
    ark.updates.daily().ignore();
    ark.learnMeetings().ignore();
  });

  Timer? _minutely;
  void _watch() => _minutely ??= ark.folderOfJw.possible ? Timer.periodic(const Duration(minutes: 1), (_) => ark.folderOfJw.due().ignore()) : null;
  late final _front = AppLifecycleListener(onHide: () {
    _minutely?.cancel();
    _minutely = null;
  }, onResume: () {
    _watch();
    ark.folderOfJw.due(front: true).ignore();
    ark.updates.back().ignore();
    ark.learnMeetings().ignore();
  });

  bool _key(KeyEvent e) {
    final p = pressed(e);
    // A question over everything has the keys to itself.
    if (p == null || ark.locked || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    switch (p.$1) {
      case Press.search:
        _go(Tab.notes, search: true);
      case Press.note:
        _edit(NotePage(ark: ark, id: Ark.newId()));
      case Press.scroll:
        _page(null);
      case Press.back:
        // Out of what's being typed first, then off the page.
        final f = FocusManager.instance.primaryFocus;
        if (e.logicalKey == LogicalKeyboardKey.escape && f?.context?.findAncestorStateOfType<EditableTextState>() != null) {
          f!.unfocus();
        } else {
          _back();
        }
      case Press.tab:
        _go(Tab.values[p.$2]);
      case Press.settings:
        _go(Tab.settings);
      case Press.larger || Press.smaller || Press.plain:
        final to = p.$1 == Press.plain ? 1.0 : (ark.appSize + (p.$1 == Press.larger ? .1 : -.1)).clamp(.8, 1.5);
        ark.choose('app size', (to * 10).round() / 10);
      case Press.sync:
        ark.syncNow();
      case Press.help:
        showKeys(context);
      case Press.quick: // the window itself has that one
    }
    return true;
  }

  KeyEventResult _late(KeyEvent e) => _key(e) ? KeyEventResult.handled : KeyEventResult.ignored;

  /// Alt with a number or an arrow means Ark even while writing: the line
  /// being written would take it for itself.
  KeyEventResult _early(KeyEvent e) => HardwareKeyboard.instance.isAltPressed ? _late(e) : KeyEventResult.ignored;

  /// Whose page Android's swipe may pull away.
  late final _backing = Backing((n) {
    if (n == Navigator.of(context)) return true;
    if (_boxed || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    return n == (_halved && _inSecond ? _secondNav : _navs[_tab]!).currentState;
  });

  void _back() {
    if (Backing.shut()) return;
    if (_boxed) return _close(_boxes.lastWhere((b) => !_going.contains(b.place)).place);
    if (_halved || _tab != Tab.home || (_deep[_tab] ?? false)) Navigator.of(context).maybePop();
  }

  /// Files dropped anywhere on the window, one after the other.
  Future<void> _dropped(DropDoneDetails d) async {
    if (ark.locked || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    // Many at once are all added, without a page opening for each.
    final own = [for (final f in d.files) if (ownKinds.hasMatch(f.name.toLowerCase())) f];
    if (own.length > 1) await addMany(_body.currentContext!, ark, [for (final f in own) () async => (f.name, await f.readAsBytes())]);
    for (final f in d.files) {
      if (!mounted) return;
      if (own.length > 1 && own.contains(f)) continue;
      final name = f.name.toLowerCase();
      if (name.endsWith('.jwlibrary')) {
        final bytes = await f.readAsBytes();
        if (mounted) await takeBackup(context, ark, bytes);
      } else if (ownKinds.hasMatch(name)) {
        await openOwn(_body.currentContext!, ark, () async => (f.name, await f.readAsBytes()));
      } else if (name.endsWith('.arkcopy')) {
        say(context, 'That\'s a backup of Ark. It\'s opened on a new or empty device, when Ark starts.');
      } else if (!RegExp(r'\.(png|jpe?g|webp|gif|bmp|heic)$').hasMatch(name)) {
        say(context, 'Ark can\'t open "${f.name}".');
      }
    }
  }

  @override
  void dispose() {
    FocusManager.instance
      ..removeEarlyKeyEventHandler(_early)
      ..removeLateKeyEventHandler(_late);
    _backing.dispose();
    ark.reminder.end();
    _wanted.removeListener(_want);
    _secondAt.dispose();
    _minutely?.cancel();
    _front.dispose();
    _hourly.cancel();
    _covers.cancel();
    _come.dispose();
    super.dispose();
  }

  Tab _tab = Tab.home;
  final _seen = {Tab.home};
  final _navs = {for (final t in Tab.values) t: GlobalKey<NavigatorState>()};
  final _deep = <Tab, bool>{};
  final _notes = GlobalKey<NotesPageState>(), _library = GlobalKey<LibraryPageState>(), _body = GlobalKey(), _bible = GlobalKey<BibleTabState>(), _settings = GlobalKey<SettingsPageState>();

  Ark get ark => widget.ark;

  @override
  void initState() {
    super.initState();
    _backing;
    _hourly;
    _watch();
    _front;
    FocusManager.instance
      ..addEarlyKeyEventHandler(_early)
      ..addLateKeyEventHandler(_late);
    ark.folderOfJw.due().ignore();
    // The covers of what he uses, once the start is over: then they're there when the Library is opened.
    _covers;
    ark.native.listen(_incoming, installed: (how) => mounted ? say(context, Updates.answered(how)) : null, reminded: _reminded, quick: () => ark.catching.open(Caught(small: WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed)));
    _quick();
    _wanted = Listenable.merge([ark, ark.catching])..addListener(_want);
    ark.reminder.begin();
    ark.learnMeetings().ignore();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _incoming();
      if (ark.reminder.at != null && await ark.native.wasReminded().onError((_, _) => false)) _reminded();
      final f = widget.opened;
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (mounted) await takeBackup(context, ark, bytes);
    });
  }

  /// Ctrl+Alt+A in every program, unless he turned that off.
  void _quick() {
    if (Platform.isWindows) Window.mine.quick(ark.choice('quick key', true));
  }

  late final Listenable _wanted;

  /// What was chosen where the icon is held, once Ark isn't locked.
  void _want() {
    final w = ark.catching.want;
    if (w == null || ark.locked || !mounted) return;
    ark.catching.want = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (w == 'study') return _page(null);
      if (ark.player.playing) await ark.player.hold();
      final wrong = ark.tape.going ? null : await ark.tape.start();
      if (mounted) wrong == null ? _wide(RecorderPage(ark: ark)).ignore() : say(context, wrong);
    });
  }

  /// A reminder was tapped: to the reading, unless that's open already.
  void _reminded() {
    if (!mounted) return;
    Window.mine.front();
    _go(Tab.home);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = _navs[Tab.home]?.currentState;
      if (nav == null) return;
      nav.popUntil((r) => r.isFirst);
      openDaily(nav.context, ark);
    });
  }

  /// A backup or a publication shared to Ark, or opened with it.
  Future<void> _incoming() async {
    _asked = true;
    if (_taking) return; // the one that's at it goes round again
    _taking = true;
    try {
      while (_asked && mounted) {
        _asked = false;
        await ark.catching.look();
        await _takeAll();
      }
    } finally {
      _taking = false;
    }
  }

  bool _taking = false, _asked = false;
  Future<void> _takeAll() async {
    try {
      // Several can be shared at once. One for the library opens; many are all
      // added, one after the other, and one that can't be read stops no other.
      (String, Uint8List)? only;
      final pictures = <Uint8List>[];
      Adding? many;
      String? wrong;
      for (var tries = 0; tries < 1000 && mounted; tries++) {
        final (String, Uint8List)? f;
        try {
          f = await ark.native.incoming();
        } on PlatformException catch (e) {
          wrong = e.message;
          many?.missed(wrong ?? 'It couldn\'t be read.');
          continue;
        }
        if (f == null || !mounted) break;
        final name = rightName(f.$1, f.$2);
        if (isPicture(f.$2)) {
          pictures.add(f.$2);
        } else if (!ownKinds.hasMatch(name)) {
          await takeFile(_body.currentContext!, ark, f.$1, f.$2);
        } else if (only == null && many == null) {
          only = (name, f.$2);
        } else {
          if (many == null) {
            many = Adding(ark);
            if (wrong != null) many.missed(wrong);
            await many.add(only!.$1, only.$2);
            only = null;
          }
          await many.add(name, f.$2);
        }
      }
      if (pictures.isNotEmpty || ark.catching.coming) ark.catching.came(pictures);
      if (!mounted) return;
      if (many != null) return many.done(_body.currentContext!);
      if (only case final f?) await takeFile(_body.currentContext!, ark, f.$1, f.$2);
      if (wrong != null && mounted) say(context, wrong);
    } catch (_) {
      if (mounted) say(context, 'The shared file couldn\'t be read. Try sharing it again.');
    }
  }

  /// What was opened on each tab, the last on top. A [Lone] one there has the
  /// window to itself. Worked out from what's there, so Ark's bar can't stay
  /// away after it, in whatever order pages go.
  final _went = <Tab, List<PageRoute<void>>>{};
  bool get _alone => (_went[_tab] ?? const []).lastOrNull is Lone;
  Future<void> _wide(Widget page) => _goes(page, alone: true);

  /// Anything else, also from a page that's alone, has Ark's bar again.
  void _push(Widget page) => _goes(page);
  Future<void> _goes(Widget page, {bool alone = false}) async {
    final here = _went[_tab] ??= [], nav = _navs[_tab]!.currentState!, from = Grow.from;
    Grow.from = null;
    final PageRoute<void> to = !alone ? MaterialPageRoute<void>(builder: (_) => page) : from != null ? Grow(page, from, nav.context) : LonePage(builder: (_) => page);
    final was = _alone;
    here.add(to);
    if (_alone != was) setState(() {});
    // Only once it's all gone: the page under it hasn't moved meanwhile.
    to.completed.then((_) {
      final was = _alone;
      here.remove(to);
      if (mounted && _alone != was) setState(() {});
    }).ignore();
    await nav.push(to);
  }

  // Two halves (twin.dart): the second has pages of its own.
  Half? _second;
  bool _halved = false, _inSecond = false;
  GlobalKey<NavigatorState> _secondNav = GlobalKey();
  final _secondAt = ValueNotifier(0);
  final _besideNotes = GlobalKey<NotesPageState>();
  NotesPageState? get _notesNow => (_toSecond(Half.writes) ? _besideNotes : _notes).currentState;
  Widget? _pane;

  /// While there are two, reading goes to the left and writing to the right,
  /// from wherever it's opened.
  bool _toSecond(Half h) => _halved && _second == h;
  Future<void> _besides(Widget page) => _secondNav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
  void _read(Widget page) => _toSecond(Half.reads) ? _besides(page) : _push(page);

  void _halve(Half h) {
    if (_tab == Tab.bible && h == Half.writes) _bible.currentState?.stay();
    setState(() {
      _second = h;
      _secondNav = GlobalKey();
      _secondAt.value = 0;
      _inSecond = true;
      _pane = SecondHalf(
        nav: _secondNav,
        at: _secondAt,
        onClose: _unhalve,
        start: (i) => h == Half.writes ? NotesPage(key: _besideNotes, ark: ark) : i == 0 ? BibleTab(ark: ark) : LibraryPage(ark: ark),
      );
    });
  }

  void _unhalve() => setState(() {
        _second = null;
        _pane = null;
        _inSecond = false;
      });

  /// Something to write: on a phone it has all of the screen.
  void _edit(Widget page) => _toSecond(Half.writes) ? _besides(page) : MediaQuery.sizeOf(context).shortestSide < 600 ? _wide(page) : _push(page);

  /// The tab of what's in the second half, if there is one.
  Tab? get _secondTab => !_halved ? null : _second == Half.writes ? Tab.notes : _secondAt.value == 0 ? Tab.bible : Tab.library;

  void _go(Tab t, {bool search = false}) {
    // With two halves, the one that's for this has it: the other stays as it is.
    if (_toSecond(Half.writes) && t == Tab.notes || _toSecond(Half.reads) && (t == Tab.bible || t == Tab.library)) {
      _secondNav.currentState?.popUntil((r) => r.isFirst);
      setState(() {
        _secondAt.value = t == Tab.library ? 1 : 0;
        _inSecond = true;
      });
      if (search) WidgetsBinding.instance.addPostFrameCallback((_) => _notesNow?.search());
      return;
    }
    // The tab that's open again: back to its start.
    if (t == _tab && !search) _navs[t]!.currentState?.popUntil((r) => r.isFirst);
    // Settings always opens on its own first page, not where it was left.
    if (t == Tab.settings && t != _tab) {
      _navs[t]!.currentState?.popUntil((r) => r.isFirst);
      _settings.currentState?.home();
    }
    if (t != _tab && !still(context)) _come.forward(from: 0);
    // A locked folder closes when its tab is left.
    if (t != _tab) ark.closeFolders(but: ark.study.page(_along?.id)?.section ?? '');
    setState(() {
      _tab = t;
      _seen.add(t);
    });
    if (search) WidgetsBinding.instance.addPostFrameCallback((_) => _notesNow?.search());
  }

  /// What doesn't fit in the bar of a phone.
  Future<void> _more() async {
    final to = await lift<Tab>(
      context: context,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (t, i, name, under, tone) in const [(Tab.audio, Icons.mic_rounded, 'Audio', 'Record, and keep sound files', 0), (Tab.browse, Icons.dataset_rounded, 'Browse', 'Counts, playlists, typed answers, bookmarks', 4), (Tab.settings, Icons.tune_rounded, 'Settings', 'JW Library, devices, look, security', 2)])
              Line(icon: t == Tab.settings && ark.updates.newer != null ? Icons.system_update_rounded : i, tone: tone, title: name, under: t == Tab.settings && ark.updates.newer != null ? 'A newer Ark is out' : under, onTap: () => Navigator.pop(context, t)),
          ]),
        ),
      ),
    );
    if (to != null && mounted) _go(to);
  }

  void _verse(int book, int chapter, [int? verse]) {
    final at = Spot(book, chapter, verse: verse);
    if (_toSecond(Half.reads)) return _besides(ChapterPage(ark: ark, start: at)).ignore();
    // Beside the books on a wide window; from elsewhere on top, so back returns.
    if (_tab == Tab.bible && (_bible.currentState?.show(at) ?? false)) return _navs[Tab.bible]!.currentState!.popUntil((r) => r.isFirst);
    final page = ChapterPage(ark: ark, start: at);
    BibleLook.of(ark) == BibleLook.full && !_halved ? _wide(page) : _push(page);
  }

  /// What's taken along, over every page.
  Along? _along;
  GlobalKey<AlongBoxState> _alongBox = GlobalKey();
  void _take(Along? a) => setState(() {
        _along = a;
        _alongBox = GlobalKey();
      });

  /// Whether that's [id]: then it only comes to the front.
  bool _isAlong(String? id) {
    if (id == null || _along?.id != id) return false;
    _alongBox.currentState?.show();
    return true;
  }

  void _page(Leaf? p, {String folder = '', String? id, String under = ''}) {
    // In a locked folder: it's opened first, never begun anew over what's there.
    if (ark.records['page/${p?.id ?? id}'] case final r? when ark.hides(r)) {
      openShut(_navs[_tab]!.currentContext!, ark, '${r['section']}').then((open) => open && mounted ? _page(ark.study.page(r.id), folder: folder, id: id, under: under) : null).ignore();
      return;
    }
    _itsPage(p, folder: folder, id: id, under: under);
  }

  void _itsPage(Leaf? p, {String folder = '', String? id, String under = ''}) => _isAlong(p?.id) ? null : p?.sticky ?? false ? _sticky(p) : _edit(PageEditor(ark: ark, page: p, folder: folder, id: id, under: under));
  void _sticky(Leaf? p, {String folder = '', String? id, VoidCallback? onKept}) => openSticky(_navs[_tab]!.currentContext!, ark, page: p, folder: folder, id: id, onKept: onKept);

  /// The floating boxes, the one in front last. [what] is a [Cite] or a [PubCite].
  List<({Object what, BoxPlace place})> _boxes = [];
  final _going = <BoxPlace>{};
  bool get _boxed => _boxes.any((b) => !_going.contains(b.place));

  /// From the page it takes the place of what's open; from within a box
  /// ([on]) it comes on top of that one.
  void _open(Object what, [BoxPlace? on]) {
    setState(() {
        final open = [for (final b in _boxes) if (!_going.contains(b.place)) b], had = open.where((b) => b.what == what).firstOrNull;
        if (on == null) _going.addAll([for (final b in open) if (b != had) b.place]);
        if (had != null) {
          _boxes = [..._boxes.where((b) => b != had), had];
        } else {
          _boxes = [..._boxes, (what: what, place: on != null ? BoxPlace.on(on) : open.isEmpty ? BoxPlace() : BoxPlace.instead(open.first.place))];
        }
      });
    _onPodium();
  }

  void _onPodium() => ark.podium.close = _boxed ? () => _close(_boxes.lastWhere((b) => !_going.contains(b.place)).place) : null;
  void _forward(BoxPlace p) {
    if (_boxes.last.place == p || _going.contains(p)) return;
    setState(() => _boxes = [..._boxes.where((b) => b.place != p), _boxes.firstWhere((b) => b.place == p)]);
  }

  /// One box, or all of them.
  void _close([BoxPlace? p]) {
    setState(() => _going.addAll([for (final b in _boxes) if (p == null || b.place == p) b.place]));
    _onPodium();
  }

  // As large as it was chosen in Settings, or as a talk's letters need, and
  // never larger than the screen.
  double _boxWide(BoxConstraints box) => max(430.0 * ark.boxScale, (ark.podium.letters ?? 0) * 24).clamp(200.0, max(200.0, box.maxWidth - 24));
  double _boxTall(BoxConstraints box) => box.maxHeight * (ark.podium.letters == null ? .42 * ark.boxScale : max(.66, .42 * ark.boxScale)).clamp(.3, .78);

  /// Over whatever is open: in the middle, until it's dragged somewhere.
  Widget _box(Object c, BoxPlace place) => ListenableBuilder(
      listenable: ark.podium,
      builder: (context, _) {
        final box = _boxAt(c, place);
        return ark.podium.light == 0 ? box : Theme(data: Look.named(ark.palette, dark: ark.podium.light == 2, tint: ark.tint).theme, child: box);
      });
  Widget _boxAt(Object c, BoxPlace place) => LayoutBuilder(
        builder: (context, box) => CustomSingleChildLayout(
          delegate: BoxLayout(place),
          child: Listener(
            onPointerDown: (_) => _forward(place),
            child: RepaintBoundary(
              child: c is PubCite
                  ? PubBox(
                      ark: ark,
                      cite: c,
                      width: _boxWide(box),
                      most: _boxTall(box),
                      place: place,
                      onOpen: (p, d, at) {
                        _close();
                        _read(ArticlePage(ark: ark, publication: p, document: d, paragraph: at));
                      },
                      onClose: () => _close(place),
                    )
                  : VerseBox(
                      ark: ark,
                      cite: c as Cite,
                      width: _boxWide(box),
                      most: _boxTall(box),
                      place: place,
                      onOpen: () {
                        _close();
                        _verse(c.book, c.chapter, c.first);
                      },
                      onClose: () => _close(place),
                    ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final page = Listener(
      onPointerDown: (e) {
        lastDown = e.position;
        if (e.buttons == kBackMouseButton) _back();
      },
      child: _whole(),
    );
    return Platform.isWindows ? DropTarget(onDragDone: _dropped, child: page) : page;
  }

  // The very same one each time: given another, a navigator draws every page it
  // has anew, also those that are covered and those of the other tabs.
  final _pages = <Tab, Widget>{};
  Widget _pagesOf(Tab t) => NotificationListener<NavigationNotification>(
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
            Tab.library => LibraryPage(key: _library, ark: ark),
            Tab.notes => NotesPage(key: _notes, ark: ark),
            Tab.audio => AudioPage(ark: ark),
            Tab.browse => BrowsePage(ark: ark),
            Tab.settings => SettingsPage(key: _settings, ark: ark),
          }),
        ),
      ),
    );

  Widget _whole() => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), wide = box.maxWidth >= 720, low = box.maxHeight < 700, tight = box.maxHeight < 480;
        const tabs = [(Icons.home_outlined, Icons.home_rounded, 'Home'), (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Bible'), (Icons.auto_stories_outlined, Icons.auto_stories_rounded, 'Library'), (Icons.sticky_note_2_outlined, Icons.sticky_note_2_rounded, 'Notes'), (Icons.mic_none_rounded, Icons.mic_rounded, 'Audio'), (Icons.dataset_outlined, Icons.dataset_rounded, 'Browse'), (Icons.tune_rounded, Icons.tune_rounded, 'Settings')];
        Widget icon(IconData i, Color c) => Icon(i, size: wide ? 29 : 25, color: c);
        // An arrow where a newer Ark can be put in.
        Widget newer(Widget child) => ListenableBuilder(
              listenable: ark.updates,
              builder: (context, _) => ark.updates.newer == null ? child : Badge(padding: const EdgeInsets.all(1.5), largeSize: 17, backgroundColor: look.accent, label: Icon(Icons.arrow_upward_rounded, size: 14, color: look.dark ? look.card : Colors.white, semanticLabel: 'A newer Ark is out'), child: child),
            );
        // A dot where a recording is being made.
        Widget taping(Tab? t, Widget child) {
          if (t == Tab.settings) return newer(child);
          if (t != null && t != Tab.audio) return child;
          final dot = ListenableBuilder(listenable: ark.tape, builder: (context, _) => Badge(isLabelVisible: ark.tape.going, smallSize: 10, backgroundColor: const Color(0xFFD04A52), child: child));
          return t == null ? newer(dot) : dot;
        }
        final body = Go(
          key: _body,
          ark: ark,
          cite: _open,
          quote: _open,
          verse: _verse,
          document: (p, d, {paragraph}) => _read(ArticlePage(ark: ark, publication: p, document: d, paragraph: paragraph)),
          publication: (p) => _read(VolumePage(ark: ark, publication: p)),
          page: _page,
          sticky: _sticky,
          note: (n) => _isAlong(n.id) ? null : _edit(NotePage(ark: ark, id: n.id, note: n)),
          newNote: () => _edit(NotePage(ark: ark, id: Ark.newId())),
          tab: _go,
          whole: _wide,
          along: _take,
          front: _isAlong,
          folder: (f) {
            _go(Tab.notes);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _navs[Tab.notes]!.currentState?.popUntil((r) => r.isFirst);
              _notesNow?.inFolder(f);
            });
          },
          tags: () => _push(TagsPage(ark: ark, onOpen: (t) {
            _go(Tab.notes);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _navs[Tab.notes]!.currentState?.popUntil((r) => r.isFirst);
              _notesNow?.only(t);
            });
          })),
          child: Halves(ark: ark, second: _second, pane: _pane == null ? null : Listener(key: ObjectKey(_secondNav), behavior: HitTestBehavior.translucent, onPointerDown: (_) => _inSecond = true, child: _pane), main: Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => _inSecond = false, child: FadeTransition(opacity: _come.drive(CurveTween(curve: Curves.easeOut)), child: IndexedStack(index: _tab.index, children: [
            for (final t in Tab.values)
              !_seen.contains(t)
                  ? const SizedBox.shrink()
                  : TickerMode(enabled: _tab == t, child: Steady(hold: _tab != t, child: _pages[t] ??= _pagesOf(t))),
          ])))),
        );
        final alone = _alone, one = MediaQuery.textScalerOf(context).scale(10) > 15;
        final rail = (tight ? 92.0 : 116.0) + MediaQuery.paddingOf(context).left, bar = !wide ? 0.0 : rail + (look.rail == look.page && look.edged ? 1 : 0);
        Widget under() => MediaQuery(
                    // Not the room for the clock: that would push the icons down, away from the mark.
                    data: MediaQuery.of(context).copyWith(padding: MediaQuery.viewPaddingOf(context).copyWith(top: 0)),
                    child: Material(
                    color: look.card,
                    child: Stack(children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: one ? 17 : 5,
                        child: AnimatedAlign(
                          duration: takes(context, 300),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment(_tab.index.clamp(0, 4) / 2 - 1, 0),
                          child: FractionallySizedBox(widthFactor: .2, child: Center(child: Container(width: 60, height: 32, decoration: BoxDecoration(color: look.railOn, borderRadius: BorderRadius.circular(16))))),
                        ),
                      ),
                      NavigationBar(
                    height: 66,
                    backgroundColor: Colors.transparent,
                    indicatorColor: Colors.transparent,
                    elevation: 0,
                    labelBehavior: one ? NavigationDestinationLabelBehavior.alwaysHide : null,
                    selectedIndex: _tab.index.clamp(0, 4),
                    onDestinationSelected: (i) => i == 4 ? _more() : _go(Tab.values[i]),
                    labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: look.ink)),
                    destinations: [
                      for (final (i, (off, on, name)) in [...tabs.take(4), (Icons.more_horiz_rounded, Icons.more_horiz_rounded, 'More')].indexed)
                        NavigationDestination(icon: taping(i == 4 ? null : Tab.values[i], icon(off, look.quiet)), selectedIcon: taping(i == 4 ? null : Tab.values[i], icon(on, look.dark || look.railOnInk != Colors.white ? look.railOnInk : Colors.white)), label: name),
                    ],
                  ),
                    ]),
                  ));
        final roomy = box.maxWidth - (alone ? 0 : bar) >= Halves.room;
        _halved = roomy && _second != null;
        return Twins(roomy: roomy, second: _second, open: _halve, child: PopScope(
          canPop: _tab == Tab.home && !_boxed && !_halved && !(_deep[_tab] ?? false),
          onPopInvokedWithResult: (popped, _) {
            if (popped) return;
            if (Backing.shut()) return;
            if (_boxed) return _back();
            // The half that was touched last goes back, and then goes away.
            final nav = _navs[_tab]!.currentState!, second = _halved ? _secondNav.currentState : null;
            if (second != null && (_inSecond || (_tab == Tab.home && !nav.canPop()))) {
              second.canPop() ? second.maybePop() : _unhalve();
              return;
            }
            if (nav.canPop()) {
              // Asked, not told: a talk that runs wants to hear it first.
              nav.maybePop();
            } else if (_tab == Tab.bible && (_bible.currentState?.deeper ?? false)) {
              _bible.currentState!.clear();
            } else if (_tab == Tab.notes && (_notes.currentState?.deeper ?? false)) {
              _notes.currentState!.clear();
            } else if (_tab == Tab.library && (_library.currentState?.deeper ?? false)) {
              _library.currentState!.clear();
            } else if (_tab == Tab.settings && (_settings.currentState?.deeper ?? false)) {
              _settings.currentState!.clear();
            } else {
              _go(Tab.home);
            }
          },
          child: Scaffold(
            body: Stack(children: [
              if (wide) Positioned(left: 0, top: 0, bottom: 0, width: rail, child: _Aside(
                gone: alone,
                child: Material(
                  color: look.rail,
                  child: Align(
                  alignment: Alignment.topCenter,
                  widthFactor: 1,
                  child: SafeArea(
                    right: false,
                    child: SizedBox(
                      width: tight ? 92 : 116,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(vertical: low ? 4 : 14),
                        child: Stack(alignment: Alignment.topCenter, children: [
                          Positioned.fill(
                            child: AnimatedAlign(
                              duration: takes(context, 300),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment(0, _tab.index / (tabs.length - 1) * 2 - 1),
                              child: FractionallySizedBox(
                                heightFactor: 1 / tabs.length,
                                child: Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.only(top: low ? 3 : 10), child: Container(key: const ValueKey('tab pill'), width: tight ? 68 : 84, height: low ? 38 : 50, decoration: BoxDecoration(color: look.railOn, borderRadius: BorderRadius.circular(25))))),
                              ),
                            ),
                          ),
                          // And what the other half has, a little quieter.
                          if (_secondTab case final s? when s != _tab)
                            Positioned.fill(
                              child: Align(
                                alignment: Alignment(0, s.index / (tabs.length - 1) * 2 - 1),
                                child: FractionallySizedBox(heightFactor: 1 / tabs.length, child: Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.only(top: low ? 3 : 10), child: Container(key: const ValueKey('second pill'), width: tight ? 68 : 84, height: low ? 38 : 50, decoration: BoxDecoration(border: Border.all(color: look.railOn, width: 2), borderRadius: BorderRadius.circular(low ? 19 : 25)))))),
                              ),
                            ),
                          Column(children: [
                          for (final (i, (off, on, name)) in tabs.indexed)
                            Semantics(
                              button: true,
                              selected: _tab.index == i,
                              label: name,
                              excludeSemantics: true,
                              onTap: () => _go(Tab.values[i]),
                              child: _PillInk(
                                key: ValueKey('tab $name'),
                                onTap: () => _go(Tab.values[i]),
                                pill: Size(tight ? 68 : 84, low ? 38 : 50),
                                top: low ? 3 : 10,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: low ? 3 : 10, horizontal: 6),
                                  child: Column(children: [
                                    SizedBox(width: tight ? 68 : 84, height: low ? 38 : 50, child: Center(child: AnimatedScale(scale: _tab.index == i ? 1.08 : 1, duration: Duration(milliseconds: still(context) ? 0 : 260), curve: Curves.easeOutBack, child: taping(Tab.values[i], icon(_tab.index == i ? on : off, _tab.index == i ? look.railOnInk : look.railInk))))),
                                    SizedBox(height: low ? 0 : 5),
                                    if (!tight && (!low || !one)) SizedBox(height: MediaQuery.textScalerOf(context).scale(15.5) * 1.4, child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: _tab.index == i ? (look.rail == look.page ? look.ink : Colors.white) : look.railInk)))),
                                  ]),
                                ),
                              ),
                            ),
                          ]),
                        ]),
                      ),
                    ),
                  ),
                  ),
                ))),
              if (wide && look.rail == look.page && look.edged) Positioned(left: rail, top: 0, bottom: 0, width: 1, child: ColoredBox(color: look.line)),
              // It stays where it is until it's covered.
              if (!wide && alone) Positioned(left: 0, right: 0, bottom: 0, child: ExcludeFocus(child: ExcludeSemantics(child: IgnorePointer(child: under())))),
              Positioned(left: alone ? 0 : bar, top: 0, right: 0, bottom: 0, key: const ValueKey('pages'), child: Room(alone: alone, bar: EdgeInsets.only(left: bar), child: body)),
              if (_along case final a?)
                _Boxes(key: const ValueKey('along'), left: alone ? 0 : bar, children: [Positioned.fill(child: SafeArea(child: Go.pass(_body.currentContext!, AlongBox(
                  key: _alongBox,
                  ark: ark,
                  what: a,
                  onDone: () => _take(null),
                  onWhole: (page) {
                    _take(null);
                    _edit(page);
                  },
                ))))]),
              _Boxes(key: const ValueKey('boxes'), left: alone ? 0 : bar, children: [for (final b in _boxes)
                  Positioned.fill(
                    key: ObjectKey(b.place),
                    // Never under the buttons at the foot of a tablet.
                    child: SafeArea(child: BoxRise(
                      gone: _going.contains(b.place),
                      onGone: () => setState(() {
                        _boxes = [..._boxes.where((x) => x != b)];
                        _going.remove(b.place);
                      }),
                      child: Go.pass(_body.currentContext!, _box(b.what, b.place), open: (what) => _open(what, b.place)),
                    )),
                  ),
                ]),
              // A recording goes on whatever is done meanwhile: how it is, and a way back to it.
              _Boxes(key: const ValueKey('tape box'), left: alone ? 0 : bar, children: [Positioned.fill(child: SafeArea(child: TapeBox(
                ark: ark,
                away: _tab == Tab.audio && !(_deep[Tab.audio] ?? false),
                onFull: () => _wide(RecorderPage(ark: ark)),
                onKept: (id) => _push(RecordingPage(ark: ark, id: id)),
              )))]),
            ]),
            // The keyboard comes up over it: were it taken away, the page would
            // go down first and then up.
            bottomNavigationBar: wide || alone ? null : under(),
          ),
        ));
      });
}

/// Ark's own bar at the side. It never moves: a page that's alone comes over it.
class _Aside extends StatelessWidget {
  const _Aside({required this.gone, required this.child});
  final bool gone;
  final Widget child;
  @override
  Widget build(BuildContext context) => IgnorePointer(ignoring: gone, child: ExcludeFocus(excluding: gone, child: ExcludeSemantics(excluding: gone, child: child)));
}

/// The floating boxes, over the pages. They glide along when Ark's bar goes.
class _Boxes extends StatelessWidget {
  const _Boxes({super.key, required this.left, required this.children});
  final double left;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
        tween: Tween(end: left),
        duration: takes(context, 320),
        curve: Curves.easeInOutCubic,
        child: Stack(children: children),
        builder: (context, v, child) => Positioned(left: v, top: 0, right: 0, bottom: 0, child: child!),
      );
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

  /// The chapter beside the books, a new one for each that's opened: he may
  /// have leafed on since, and wants to go back to where it began.
  var _pane = GlobalKey();

  /// It was picked or leafed in: then it's still there when the tablet is
  /// turned upright, by itself.
  bool _reads = false;
  bool get deeper => _reads && !_wide;
  void clear() => setState(() => _reads = false);

  /// Its half of the window gets narrow: the chapter stays, not the books.
  void stay() => _reads = _reads || _wide;

  /// Shows [at] beside the books. False on a narrow window.
  bool show(Spot at) {
    if (_wide) {
      setState(() {
        _at = at;
        _pane = GlobalKey();
        _reads = true;
      });
    }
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
        return Follow(
          to: widget.ark,
          builder: (context, _) {
            final way = BibleLook.of(widget.ark);
            _wide = box.maxWidth >= 800 && way == BibleLook.straight;
            final ark = widget.ark, study = ark.study, at = _wide ? _at ??= _first() : _at;
            final marks = study.bookmarks.where((b) => b.at.isBible && b.at.chapter != null).toList();
            final books = Scaffold(
              appBar: AppBar(title: const Big('Bible'), actions: [if (!_wide) BibleButton(ark: ark), Tops([IconButton(tooltip: 'How it looks', icon: const Icon(Icons.dashboard_customize_outlined), onPressed: () => bibleLooks(context, ark)), IconButton(tooltip: 'Search', icon: const Icon(Icons.search_rounded), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FindPage(ark: ark, only: const {Among.bible}))))])]),
              body: BookMap(study: study, bible: ark.bible, selected: _wide ? at?.book : null, full: ark.choice('book names', false), colours: ark.choice('book colours', true), onOpen: (b) {
                final go = Go.of(context);
                if (way == BibleLook.straight || chaptersOf(b) < 2) return go.verse(b, study.opensAt(b));
                final page = ChaptersPage(ark: ark, book: b);
                way == BibleLook.full && go.whole != null ? go.whole!(page) : Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
              }, above: [_daily(context, ark)], below: [
                if (marks.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 22), child: Heading('Bookmarks', flush: true)),
                if (marks.isNotEmpty)
                  Panel(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [for (final b in marks) BookmarkLine(ark: ark, mark: b)]),
                  ),
              ]),
            );
            if (!_wide && (!_reads || at == null || way != BibleLook.straight)) return books;
            final chapter = ChapterPage(key: _pane, ark: ark, start: at!, onLeaf: () => _reads = true, onBack: _wide ? null : clear);
            if (!_wide) return chapter;
            return Row(children: [
              SizedBox(width: (box.maxWidth * .3).clamp(300, 400), child: books),
              Expanded(child: chapter),
            ]);
          },
        );
      });
}

Widget _daily(BuildContext context, Ark ark) {
  final d = ark.daily;
  return Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Line(
        icon: Icons.wb_sunny_rounded,
        tone: 3,
        title: 'Daily reading',
        under: d.plan == null ? 'Set a pace, and keep your place' : dailyHead(d, open: true),
        end: Icon(Icons.chevron_right_rounded, color: Look.of(context).quiet),
        onTap: () => openDaily(context, ark),
      ),
    ),
  );
}

/// The front page: what's used most, and where things were left.
class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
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
                final title = Whole(Text(hello, maxLines: 1, style: TextStyle(fontSize: wide ? 30 : 26, fontWeight: FontWeight.w800, color: look.ink)));
                final search = SearchPill(hint: 'Search everything', onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FindPage(ark: ark))));
                final tiles = [
                  _tile(look, Icons.menu_book_rounded, 'Bible', () => go.tab(Tab.bible), main: true),
                  _tile(look, Icons.auto_stories_rounded, 'Publications', () => go.tab(Tab.library), tone: 1),
                  _tile(look, Icons.edit_rounded, 'New note', go.newNote, tone: 3),
                  _tile(look, Icons.history_edu_rounded, 'New study', () => go.page(null), tone: 4),
                ];
                Widget pair(Widget a, Widget b, {int left = 1, int right = 1}) => wide ? IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(flex: left, child: a), gap, Expanded(flex: right, child: b)])) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, gap, b]);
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
                  TalkWaiting(ark: ark),
                  TodaysMeeting(ark: ark),
                  ListenableBuilder(listenable: ark.updates, builder: (context, _) => ark.updates.newer == null && ark.updates.behind == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 14), child: UpdateCard(updates: ark.updates))),
                  FolderCard(ark: ark),
                  SafeCard(ark: ark),
                  AskCard(ark: ark),
                  if (study.pages.where((p) => p.section == inbox).length case final n when n > 0) ...[
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Line(icon: Icons.inbox_rounded, tone: 1, title: inbox, under: n == 1 ? '1 thing to sort' : '$n things to sort', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => go.folder?.call(inbox)),
                    ),
                    gap,
                  ],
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
                  if (ark.daily.plan != null) ...[DailyCard(ark: ark), gap],
                  pair(_reading(context, look, reading), ThisWeek(ark: ark)),
                  gap,
                  pair(_recent(context, look), _pages(context, look), left: 4, right: 3),
                ]);
              }),
            ),
          );
        },
      );

  Widget _tile(Look look, IconData icon, String name, VoidCallback tap, {int tone = 0, bool main = false}) {
    final shape = Look.bend(look.shape.$3, look.edged && !main ? BorderSide(color: look.line) : BorderSide.none);
    return Give(
      child: Material(
        color: main ? look.fill : look.card,
        shape: shape,
        clipBehavior: main ? Clip.antiAlias : Clip.none,
        child: InkWell(
          customBorder: shape,
          onTap: tap,
          child: Stack(children: [
            // An olive branch grows in from the main tile's corner.
            if (main) const Positioned(right: -26, bottom: -8, child: Olive(size: Size(111, 74))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 19),
              child: Row(children: [
                if (main) SizedBox.square(dimension: 34, child: Icon(icon, size: 25, color: Colors.white)) else Sign(icon, tone: tone, size: 34),
                const SizedBox(width: 11),
                Expanded(child: Whole(Text(name, maxLines: 1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: main ? Colors.white : look.ink)))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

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
        if (ark.daily.plan == null) Padding(padding: const EdgeInsets.only(top: 6), child: Line(icon: Icons.wb_sunny_rounded, tone: 3, title: 'Daily Bible reading', under: 'Set a pace, and keep your place', onTap: () => openDaily(context, ark))),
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
          Held(title: () => noteName(n), all: () => noteOptions(context, ark, n), child: InkWell(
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
                    if (n.text.isNotEmpty) Text(glance(n.text), maxLines: n.title.isEmpty ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.35, color: look.quiet)),
                  ]),
                ),
              ]),
            ),
          )),
      ]),
    );
  }

  Widget _pages(BuildContext context, Look look) {
    final pages = ark.study.pages.where((p) => ark.study.above(p) == null).take(4).toList(), now = DateTime.now();
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Heading('Studies', flush: true)),
        if (pages.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: Text('For longer writing: talks, projects, studies. With pictures and tables, and only in Ark.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet))),
        for (final p in pages)
          Held(title: () => p.name, all: () => leafOptions(context, ark, p), child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Go.of(context).page(p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.35, fontWeight: FontWeight.w700, color: look.ink)),
                Text([if (p.sticky) 'Sticky note', if (p.section.isNotEmpty) folderName(p.section), dayName(p.changed, now)].join(', '), style: TextStyle(fontSize: 13, color: look.quiet)),
              ]),
            ),
          )),
        Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 4), child: TextButton.icon(onPressed: () => Go.of(context).sticky(null), icon: const Icon(Icons.sticky_note_2_outlined, size: 18), label: const Text('New sticky note')))),
      ]),
    );
  }
}

/// All of a tab in the side bar can be tapped, but what lights up under the
/// mouse is the shape the chosen one has, in the same place.
class _PillInk extends InkWell {
  _PillInk({super.key, super.onTap, super.child, required this.pill, required this.top}) : super(borderRadius: BorderRadius.circular(pill.height / 2));
  final Size pill;
  final double top;
  @override
  RectCallback getRectCallback(RenderBox referenceBox) => () => Rect.fromLTWH((referenceBox.size.width - pill.width) / 2, top, pill.width, pill.height);
}
