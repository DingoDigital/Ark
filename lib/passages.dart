import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'beside.dart';
import 'bubble.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'mark_bar.dart';
import 'marking.dart';
import 'motion.dart';
import 'notes.dart' show NotePage;
import 'options.dart';
import 'page_view.dart';
import 'parts.dart';
import 'reader/article.dart';
import 'reader/quote.dart';
import 'reading.dart';
import 'rich.dart' show Bubble;
import 'scripture.dart';
import 'study.dart';
import 'writing.dart';

/// One verse or paragraph, and everything on it.
class Passage {
  const Passage({required this.id, this.block, this.number, this.marks = const [], this.notes = const [], this.pages = const [], this.put, this.name = '', this.addLabel, this.bars = 0, this.onOpen, this.onCopy, this.picture});

  /// The verse or paragraph; 0 is the whole chapter or article.
  final int id;
  final Block? block;
  final String? number;
  final List<Mark> marks;
  final List<Note> notes;
  final List<Leaf> pages;

  /// Where a note written here goes. Null: nothing can be added.
  final Put? put;

  /// What a screen reader calls it.
  final String name;

  /// Words on the button that adds a note, for the whole chapter or article.
  final String? addLabel;

  /// Without the text, highlights are bars on this many words.
  final int bars;
  final VoidCallback? onOpen, onCopy;
  final Widget? picture;
}

/// Words that were chosen, the highlight that was tapped, or neither: then a
/// line was.
typedef _Picked = ({Passage on, List<Words> words, Map<int, List<bool>> solid, String text, Rect at, Mark? mark});

/// Shows the notes, or only the text.
class NotesButton extends StatelessWidget {
  const NotesButton({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: ark.notesShown ? 'Hide the notes' : 'Show the notes',
        icon: Icon(ark.notesShown ? Icons.speaker_notes_outlined : Icons.speaker_notes_off_outlined),
        onPressed: () => ark.choose('notes shown', !ark.notesShown),
      );
}

/// Text with its notes beside it, or under it on a phone. Tapping a line offers
/// a note on it, a verse's number writes one at once, and tapping a note
/// changes it in place: not a letter moves.
class Passages extends StatefulWidget {
  const Passages({super.key, required this.ark, required this.all, this.target, this.asides = const {}, this.refs = const {}, this.onPage, this.top = const [], this.bottom = const [], this.live, this.canMark = true, this.preview = false, this.way, this.fold});
  final Ark ark;
  final List<Passage> all;

  /// How far the page's own bar is folded away: on a phone it makes room while
  /// a note is written ([Headed]).
  final ValueNotifier<double>? fold;
  final int? target;
  final Map<String, String> asides;

  /// Those that are a place in another publication.
  final Map<String, PubCite> refs;
  final ValueChanged<Leaf>? onPage;
  final List<Widget> top, bottom;

  /// A page that's shown as it looks, instead of its words one after another.
  final ({PagePlan plan, Future<ui.Image> Function(int width) draw, ValueNotifier<double> zoom})? live;

  /// False where Ark can't say which words JW Library would count.
  final bool canMark;

  /// Only to look at.
  final bool preview;
  final TextDirection? way;
  @override
  State<Passages> createState() => _PassagesState();
}

class _PassagesState extends State<Passages> with TickerProviderStateMixin, WidgetsBindingObserver {
  final _target = GlobalKey();
  ({int at, String id, Note? note, Put? put, String quote, Offset? tapped, Sheet sheet, GlobalKey key})? _open;

  /// Each note keeps its place on the page, read or written.
  final _slots = <String, GlobalKey>{};

  /// Long notes that are shown in full.
  final _full = <String>{};
  Offset? _tap;
  (int, String)? _aside;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_makeRoom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _target.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: .12);
    });
  }

  // With the keyboard up a phone has little left. The bar at the top of the
  // page folds away then, and the page scrolls by just as much, so not a word
  // moves: there are only more of them.
  late final _folding = AnimationController(vsync: this)..addListener(_folded);
  double _head = 0;
  bool _away = false;

  @override
  void didChangeMetrics() {
    _makeRoom();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _makeRoom() : null);
  }

  void _makeRoom() {
    final fold = widget.fold;
    if (fold == null || !mounted || !_scroll.hasClients) return;
    final view = View.of(context), want = _open != null && view.viewInsets.bottom > 0 && view.physicalSize.shortestSide / view.devicePixelRatio < 600;
    if (want == _away) return;
    if (want) {
      if (_folding.isAnimating) return;
      _head = (_topOf(_frame) ?? 0) - view.padding.top / view.devicePixelRatio;
      // Near the start of the page there's nothing to scroll back by yet.
      if (_head <= 0 || _scroll.offset < _head || _apart && _side.hasClients && _side.offset < _head) return;
    }
    _away = want;
    _folding.animateTo(want ? 1 : 0, duration: takes(context, 200), curve: Curves.easeOutCubic);
  }

  void _folded() {
    final fold = widget.fold!, by = (_folding.value - fold.value) * _head;
    if (by == 0) return;
    fold.value = _folding.value;
    for (final c in [_scroll, if (_apart) _side]) {
      if (!c.hasClients) continue;
      final p = c.position;
      if (p.isScrollingNotifier.value) p.jumpTo(p.pixels);
      p.correctPixels(max(0, p.pixels - by));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final fold = widget.fold;
    if (fold != null && fold.value > 0) WidgetsBinding.instance.addPostFrameCallback((_) => fold.value = 0);
    _folding.dispose();
    _toForm?.cancel();
    _back.dispose();
    _side.dispose();
    _status?.removeListener(_choosing);
    _scroll.dispose();
    super.dispose();
  }

  // Highlighting: words are chosen the way this device always does it, and
  // the colours come up beside them.
  final _scroll = GlideController(), _area = GlobalKey<SelectionAreaState>(), _frame = GlobalKey(), _live = GlobalKey<LivePageState>(), _texts = <int, GlobalKey<MarkedTextState>>{};

  /// By its place in the list: an article can have a paragraph in two parts.
  GlobalKey<MarkedTextState> _text(Passage p) => _texts[widget.all.indexOf(p)] ??= GlobalKey();
  ValueListenable<SelectableRegionSelectionStatus>? _status;
  _Picked? _picked;

  void _watch(ValueListenable<SelectableRegionSelectionStatus>? s) {
    if (identical(s, _status)) return;
    _status?.removeListener(_choosing);
    _status = s?..addListener(_choosing);
  }

  void _choosing() {
    if (!mounted) return;
    if (_picked != null) setState(() => _picked = null);
    if (_status?.value != SelectableRegionSelectionStatus.finalized) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _choose());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// [r] is where the words are on the screen; kept as on the whole page.
  Rect _onPage(Rect r) => (_frame.currentContext!.findRenderObject()! as RenderBox).globalToLocal(r.topLeft).translate(0, _at) & r.size;

  /// How far the text is scrolled: beside longer notes it waits at its end.
  double get _at => !_scroll.hasClients ? 0 : _scroll.offset - (_field?.held ?? 0);
  RenderBeside? get _field => switch (_pair.currentContext?.findRenderObject()) { final RenderBeside b when b.attached && b.hasSize => b, _ => null };

  // While a note beside the text is written, the two scroll by themselves
  // (lib/beside.dart). Coming apart moves nothing. Going back, the note that
  // was written stays where it is, and the text glides back beside it.
  final _side = SideController(), _pair = GlobalKey();
  bool _apart = false, _joining = false, _roomBeside = false;
  double _from = 0, _toText = 0, _toNotes = 0, _wasText = 0, _wasNotes = 0;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))
    ..addListener(() {
      final t = Curves.easeInOutCubic.transform(_back.value);
      // Either can be gone: the page was left, or the last note deleted.
      if (_scroll.hasClients) _scroll.jumpTo(_wasText + (_toText - _wasText) * t);
      if (_side.hasClients) _side.jumpTo(_wasNotes + (_toNotes - _wasNotes) * t);
    })
    ..addStatusListener((s) => s == AnimationStatus.completed ? setState(_together) : null);

  void _part(double more) {
    final now = _scroll.offset, field = _field;
    _from = now + more;
    _side.hasClients ? _side.position.correctPixels(_from) : _side.start = _from;
    // The bar stands over the notes alone: the text doesn't give way.
    _scroll.position.correctPixels(field == null ? now : min(now, field.textMost));
    _apart = true;
  }

  /// One field again, exactly where the two have come to stand.
  void _together() {
    if (!_joining) return;
    _back.stop();
    _apart = _joining = false;
    if (_scroll.hasClients) _scroll.position.correctPixels(_toNotes);
  }

  void _join() {
    final f = _field;
    if (!_joining || f == null || !_side.hasClients || !_scroll.hasClients) return setState(() => _apart = _joining = false);
    _wasText = _scroll.offset;
    _wasNotes = _side.offset;
    _toNotes = _wasNotes.clamp(0.0, f.most);
    _toText = min(_toNotes, f.textMost);
    if (still(context) || (_toText - _wasText).abs() + (_toNotes - _wasNotes).abs() < 1) return setState(_together);
    _back.forward(from: 0);
  }

  void _choose() {
    if (!mounted || _status?.value != SelectableRegionSelectionStatus.finalized) return;
    final words = <Words>[], solid = <int, List<bool>>{}, text = <String>[];
    Passage? first;
    Rect? at;
    for (final p in widget.all) {
      final t = _text(p).currentState, c = t?.chosen, r = c == null ? null : t!.place(c.from, c.to);
      if (c == null || r == null) continue;
      first ??= p;
      at = at?.expandToInclude(r) ?? r;
      words.add([...p.put!.block!, c.first, c.last]);
      solid[p.id] = t!.widget.count.solid(p.block!.text, skip: p.block!.skip);
      text.add(p.block!.text.substring(c.from, c.to));
    }
    if (first == null) return;
    if (words.isEmpty) return;
    final box = _onPage(at!);
    setState(() => _picked = (on: first!, words: words, solid: solid, text: text.join('\n'), at: box, mark: null));
  }

  // What was up when the finger came down: a tap on the same thing puts it
  // away, and a tap elsewhere doesn't leave it behind.
  _Picked? _wasUp;
  Offset? _downAt;
  void _pickedLive(List<Bit> bits, Rect at) {
    final on = [for (final b in bits) (bit: b, passage: widget.all.firstWhere((p) => p.id == b.pid))], count = widget.ark.counting.count;
    setState(() => _picked = (
          on: on.first.passage,
          words: [
            for (final (:bit, :passage) in on)
              if (count.touched(passage.block!.text, bit.from, bit.to, skip: passage.block!.skip) case final t?) [...passage.put!.block!, t.first, t.last],
          ],
          solid: {for (final (bit: _, :passage) in on) passage.id: count.solid(passage.block!.text, skip: passage.block!.skip)},
          text: [for (final (:bit, :passage) in on) passage.block!.text.substring(bit.from, bit.to)].join('\n'),
          at: _onPage(at),
          mark: null,
        ));
  }

  void _down(PointerDownEvent e) {
    if (_joining) setState(_together);
    _wasUp = _picked;
    _downAt = e.position;
  }

  void _up(PointerUpEvent e) {
    if (_picked != null && _downAt != null && (e.position - _downAt!).distance <= 8) {
      _live.currentState?.clear();
      setState(() => _picked = null);
    }
  }

  void _later(VoidCallback f) => WidgetsBinding.instance
    ..addPostFrameCallback((_) => mounted ? f() : null)
    ..ensureVisualUpdate();

  void _tapped(Passage p, Mark m, [Rect? where]) {
    final had = _wasUp?.mark?.id == m.id;
    if (!had) {
      _later(() {
        final t = _text(p).currentState, s = where == null ? t?.letters(m) : widget.ark.counting.count.span(p.block!.text, m.start, m.end, skip: p.block!.skip), r = where ?? (s == null ? null : t!.place(s.$1, s.$2));
        if (r == null) return;
        setState(() => _picked = (on: p, words: const [], solid: const {}, text: p.block!.text.substring(s!.$1, s.$2), at: _onPage(r), mark: m));
      });
    }
  }

  void _line(Passage p, Offset at) {
    final up = _wasUp;
    // Beside chosen words, a tap only lets go of them.
    if (up != null && (up.on.id == p.id || up.words.isNotEmpty || up.mark != null)) return;
    _later(() => setState(() => _picked = (on: p, words: const [], solid: const {}, text: p.block!.text, at: _onPage(Rect.fromCenter(center: at, width: 2, height: widget.ark.letters * 1.5)), mark: null)));
  }

  void _copy(_Picked k) {
    final whole = k.words.isEmpty && k.mark == null;
    _unpick();
    if (whole && k.on.onCopy != null) return k.on.onCopy!();
    Clipboard.setData(ClipboardData(text: k.text));
    say(context, 'Copied.');
  }

  /// A right click: what's chosen, the highlight under the mouse, or else the
  /// whole verse or paragraph.
  void _menu(Passage p, Mark? m, Offset at) {
    final up = _wasUp, b = p.block;
    if (b == null || widget.preview) return;
    final count = widget.ark.counting.count, s = m == null ? null : count.span(b.text, m.start, m.end, skip: b.skip);
    final k = up != null && up.words.isNotEmpty ? up : (on: p, words: const <Words>[], solid: const <int, List<bool>>{}, text: s == null ? b.text : b.text.substring(s.$1, s.$2), at: Rect.zero, mark: s == null ? null : m);
    final whole = k.words.isEmpty && k.mark == null, all = whole && widget.canMark && p.put?.block != null ? count.touched(b.text, 0, b.text.length, skip: b.skip) : null;
    final _Picked marked = all == null ? k : (on: p, words: [[...p.put!.block!, all.first, all.last]], solid: {p.id: count.solid(b.text, skip: b.skip)}, text: k.text, at: k.at, mark: null);
    final bible = p.put?.place?.isBible ?? false;
    showOptions(context, at, title: whole ? (bible ? 'The whole verse' : 'The whole paragraph') : k.mark != null ? 'The highlight' : 'The chosen words', [
      if (k.mark != null || marked.words.isNotEmpty && widget.canMark) ...[OptColours(k.mark?.colour ?? 0, (c) => _colour(marked, c), none: false), null],
      if (p.put != null) Opt(Icons.edit_outlined, 'Write a note', () => _noteOn(k)),
      Opt(Icons.copy_rounded, 'Copy', () => _copy(k)),
      if (p.put?.place != null) Opt(Icons.bubble_chart_outlined, 'Put it in a study', () => _toScroll(k)),
      if (whole && p.onOpen != null) Opt(Icons.open_in_new_rounded, 'Open in JW Library', () => p.onOpen!()),
      if (k.mark != null) ...[null, Opt(Icons.format_color_reset_rounded, 'Take the highlight off', () => _remove(k.mark!), grave: true)],
    ]);
  }

  void _unpick() {
    _area.currentState?.selectableRegion.clearSelection();
    _live.currentState?.clear();
    if (mounted) setState(() => _picked = null);
  }

  Future<String> _colour(_Picked k, int c) async {
    final m = k.mark;
    _unpick();
    unawaited(HapticFeedback.selectionClick());
    if (m == null) return widget.ark.highlight(k.on.put!, k.words, c, solid: k.solid);
    if (m.colour != c) await widget.ark.recolour(m.id, c);
    return m.id;
  }

  Future<void> _noteOn(_Picked k) async {
    final has = k.mark == null ? null : k.on.notes.where((n) => n.mark == k.mark!.id).firstOrNull;
    if (has != null) {
      _unpick();
      return _write(k.on, has);
    }
    // On a line, or on words this Bible can't mark, it's a note on the verse.
    if (k.mark == null && (k.words.isEmpty || !widget.canMark)) {
      _unpick();
      return _write(k.on);
    }
    final c = k.mark?.colour ?? widget.ark.ink, id = await _colour(k, c);
    if (mounted) _write(k.on, null, k.on.put!.on(id, c), k.text);
  }

  /// The verses or paragraphs that are chosen, as a bubble. Only the place.
  void _toScroll(_Picked k) {
    final at = k.on.put!.place!, ids = k.words.isEmpty ? [k.on.id] : [for (final w in k.words) w[1]! as int], one = widget.all.where((p) => p.id == ids.first).firstOrNull;
    final Object to = at.isBible
        ? Cite(at.book!, at.chapter!, [(ids.first, ids.last)], 0, 0)
        // The name of a file of one's own stays on this device.
        : PubCite(at.publication, [isOwnPlace(at.publication) ? 'From a file of mine' : publicationName(at.publication), if (one?.number != null) '¶${one!.number}'].join(' '), document: at.document, first: ids.first, last: ids.last);
    _unpick();
    putInScroll(context, widget.ark, Bubble(to));
  }

  Future<void> _remove(Mark m) async {
    final ark = widget.ark;
    _unpick();
    await ark.unmark(m.id);
    if (mounted) say(context, 'Highlight taken off.', action: 'Undo', onAction: () => ark.restore('mark', m.id));
  }

  /// The words of [p] that a highlight is on.
  String _quote(Passage p, String? mark) {
    final b = p.block, m = mark == null || b == null ? null : p.marks.where((m) => m.id == mark).firstOrNull;
    if (m == null) return '';
    String? words(int i) {
      if (i < 0 || i >= widget.all.length) return null;
      final b = widget.all[i].block, m = widget.all[i].marks.where((m) => m.id == mark).firstOrNull;
      final s = b == null || m == null ? null : widget.ark.counting.count.span(b.text, m.start, m.end, skip: b.skip);
      return s == null ? null : b!.text.substring(s.$1, s.$2);
    }

    // It can go on over the next verses or paragraphs.
    final at = widget.all.indexWhere((x) => x.id == p.id), out = [?words(at)];
    for (var i = at - 1; words(i) != null; i--) {
      out.insert(0, words(i)!);
    }
    for (var i = at + 1; words(i) != null; i++) {
      out.add(words(i)!);
    }
    return out.join('\n');
  }

  /// What was drawn and hasn't changed is used again, so that a tap only costs
  /// what it changes, however long the page is.
  final _drawn = <Object, (List<Object?>, Widget)>{};
  Widget _keep(Object what, List<Object?> from, Widget Function() make) {
    if (_drawn[what] case (final was, final it) when listEquals(was, from)) return it;
    final it = make();
    _drawn[what] = (from, it);
    return it;
  }

  /// [p] as it is now: what's drawn may be from before a change.
  Passage _now(int i, Passage p) => i < widget.all.length && widget.all[i].id == p.id ? widget.all[i] : p;

  double? _topOf(GlobalKey? k) => switch (k?.currentContext?.findRenderObject()) { final RenderBox b when b.attached => b.localToGlobal(Offset.zero).dy, _ => null };
  bool get _above => !toolsUnder(context, widget.ark);

  Timer? _toForm;
  void _write(Passage p, [Note? n, Put? put, String? quote]) {
    final key = GlobalKey(), id = n?.id ?? Ark.newId(), slot = _slots[id] ??= GlobalKey(), was = n == null ? null : _topOf(slot);
    // The bar with the buttons takes room at the top; the page, or the notes
    // alone, give way by just as much, so what was tapped stays under the finger.
    _together();
    final row = n == null && _field == null ? _topOf(_text(p)) : null;
    if (_open == null && _scroll.hasClients) {
      final more = _above ? Tools.height : 0.0;
      _roomBeside && widget.ark.notesShown ? _part(more) : _scroll.position.correctPixels(_scroll.offset + more);
    }
    // Where in the note it was tapped, wherever the note comes to stand.
    final box = slot.currentContext?.findRenderObject(), tap = n == null || _tap == null || box is! RenderBox || !box.attached ? null : box.globalToLocal(_tap!);
    setState(() => _open = (at: p.id, id: id, note: n, put: put ?? p.put, quote: quote ?? _quote(p, n?.mark ?? put?.mark), tapped: tap, sheet: NoteForm.sheetFor(widget.ark, n, put: put ?? p.put), key: key));
    _tap = null;
    // Another note further up may just have closed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = was == null || !mounted ? null : _topOf(slot);
      if (now != null && (now - was!).abs() > .5) _by(now - was);
      // The first note makes room for itself beside the text: the line that
      // was tapped stays.
      final line = row == null || !mounted ? null : _topOf(_text(p));
      if (line != null && (line - row!).abs() > .5) {
        _scroll.jumpTo((_scroll.offset + line - row).clamp(0.0, _scroll.position.maxScrollExtent));
        if (_apart && _side.hasClients) _side.jumpTo(_side.offset + line - row);
      }
    });
    // A new one unfolds first; then all of it should be on the screen.
    _toForm?.cancel();
    if (n != null) return;
    _toForm = Timer(const Duration(milliseconds: 260), () {
      final c = mounted ? key.currentContext : null, b = c?.findRenderObject() as RenderBox?, area = _frame.currentContext?.findRenderObject() as RenderBox?;
      // With a keyboard the page already goes along with the cursor.
      if (c == null || b == null || area == null || !_scroll.hasClients || View.of(c).viewInsets.bottom > 0) return;
      final bar = _apart ? Tools.height : 0.0, top = area.globalToLocal(b.localToGlobal(Offset.zero)).dy - (_above ? bar : 0), over = top + b.size.height + 12 - area.size.height + bar;
      if (over <= 0 && top >= 0) return;
      _by(over > 0 && over < top - 64 ? over : top - 64, glide: !still(context));
    });
  }

  /// Scrolls what the notes are in: their own side, or the page.
  void _by(double d, {bool glide = false}) {
    final c = _apart && _side.hasClients ? _side : _scroll, p = c.position, to = (p.pixels + d).clamp(p.minScrollExtent, p.maxScrollExtent);
    glide ? c.animateTo(to, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic) : c.jumpTo(to);
  }

  /// The same note with the window to itself.
  void _whole(Note? now, Put? put, TextSelection cursor) {
    final o = _open;
    if (o == null) return;
    final page = NotePage(ark: widget.ark, id: o.id, note: now, put: put, quote: o.quote, cursor: cursor), go = Go.of(context);
    _done();
    go.whole == null ? Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)).ignore() : go.whole!(page);
  }

  void _done() {
    if (_open == null) return;
    final less = _above ? Tools.height : 0.0;
    // The two sides glide back by themselves: the bar is there at once.
    if (_apart && (_away || _folding.isAnimating)) {
      _away = false;
      _folding.value = 0;
    }
    if (_apart && _side.hasClients && _scroll.hasClients) {
      // A long note folds up again: its beginning comes onto the screen.
      final area = _topOf(_frame), top = _topOf(_slots[_open!.id]), off = area == null || top == null ? 0.0 : min(0.0, top - area - 8);
      _side.position.correctPixels(max(0, _side.offset - less + off));
      _joining = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted && _joining && !_back.isAnimating ? _join() : null);
    } else {
      _apart = false;
    }
    if (_scroll.hasClients && !_apart) {
      _scroll.position.correctPixels(max(0, _scroll.offset - less));
      _settling = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
    }
    setState(() => _open = null);
    _makeRoom();
  }

  /// The room there was for writing at the end goes once it's out of sight.
  bool _settling = false;
  double _more = 0;
  Future<void> _settle() async {
    if (!mounted || !_scroll.hasClients) return;
    final most = max(0.0, _scroll.position.maxScrollExtent - _more);
    if (_open == null && _scroll.offset > most) await _scroll.animateTo(most, duration: takes(context, 240) + const Duration(milliseconds: 1), curve: Curves.easeOutCubic);
    if (mounted) setState(() => _settling = false);
  }

  /// The buttons, where they stand over the notes beside the text.
  Widget? _tools;

  /// Room for the verses' numbers, where there are any.
  late double _gutter;
  double get _room => widget.all.any((p) => p.number != null) ? 48 : 10;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        // Without the notes the text is in the middle, and stays there while one
        // is written.
        final shown = widget.ark.notesShown, any = _open != null || widget.all.any((p) => p.notes.isNotEmpty || p.pages.isNotEmpty);
        _roomBeside = box.maxWidth >= 720 && widget.ark.notesBeside;
        final beside = _roomBeside && shown && any, open = _open;
        _gutter = _room;
        Widget page(double view) {
          _more = !beside && (open != null || _settling) ? roomBelow(view) : 0;
          return SingleChildScrollView(
          controller: _scroll,
          child: Builder(builder: (context) {
            final here = SelectionContainer.maybeOf(context);
            _watch(SelectableRegionSelectionStatusScope.maybeOf(context));
            // Only the text itself can be chosen, not the notes and buttons.
            return SelectionContainer.disabled(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: beside ? 1320 : 860),
                  child: Padding(
                    padding: beside ? const EdgeInsets.fromLTRB(6, 0, 24, 0) : EdgeInsets.fromLTRB(6, 4, 16, 40 + _more),
                    child: beside
                        ? _beside(here, view)
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            ...widget.top,
                            if (widget.live != null) ..._asItLooks() else for (final p in widget.all) _row(p, here),
                            ...widget.bottom,
                          ]),
                  ),
                ),
              ),
            );
          }),
        );
        }

        open?.sheet.under = _above ? 0 : Tools.height;
        final k = _picked, tools = open == null ? null : _keep('tools', [open.sheet, _above], () => Tools(key: ObjectKey(open.sheet), sheet: open.sheet, ark: _above ? null : widget.ark, onClose: _done)), over = beside && _apart && !_joining;
        _tools = over ? tools : null;
        return Column(children: [
          if (_above && !over) ?tools,
          Expanded(
            child: LayoutBuilder(builder: (context, room) => Stack(children: [
              Positioned.fill(child: Listener(onPointerDown: _down, onPointerUp: _up, child: KeyedSubtree(key: _frame, child: widget.preview || widget.live != null ? page(room.maxHeight) : SelectionArea(key: _area, contextMenuBuilder: (_, _) => const SizedBox.shrink(), child: page(room.maxHeight))))),
              // What scrolls out of sight fades away instead of being cut off.
              if (!widget.preview) Positioned(top: 0, left: 0, right: 0, height: 18, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Look.of(context).page, Look.of(context).page.withValues(alpha: 0)]))))),
              if (k != null)
                Positioned.fill(
                  child: MarkBar(
                    key: ValueKey((k.at, k.mark?.id)),
                    at: k.at,
                    scroll: _scroll,
                    offset: () => _at,
                    colour: k.mark?.colour,
                    onColour: k.mark == null && (k.words.isEmpty || !widget.canMark) ? null : (c) => _colour(k, c),
                    onNote: () => _noteOn(k),
                    onScroll: widget.preview || k.on.put?.place == null ? null : () => _toScroll(k),
                    onCopy: () => _copy(k),
                    onOpen: k.words.isEmpty && k.mark == null && k.on.onOpen != null
                        ? () {
                            _unpick();
                            k.on.onOpen!();
                          }
                        : null,
                    onRemove: k.mark == null ? null : () => _remove(k.mark!),
                  ),
                ),
            ])),
          ),
          if (!_above && !over) ?tools,
        ]);
      });

  /// The page as it looks, and all of its notes under it.
  List<Widget> _asItLooks() => [
        Padding(padding: const EdgeInsets.only(left: 10), child: _looks()),
        const SizedBox(height: 14),
        Padding(padding: const EdgeInsets.only(left: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _looksNotes())),
      ];

  Widget _looks() {
    final live = widget.live!, by = {for (final p in widget.all) p.id: p};
    return LivePage(
      key: _live,
      blocks: [for (final p in widget.all) if (p.block?.pid != null) p.block!],
      plan: live.plan,
      draw: live.draw,
      zoom: live.zoom,
      scroll: _scroll,
      marks: [for (final p in widget.all) ...p.marks],
      count: widget.ark.counting.count,
      onStart: () => _picked == null ? null : setState(() => _picked = null),
      onPick: _pickedLive,
      onMark: (m, at) => _tapped(by[m.verse]!, m, at),
      refs: widget.ark.refs,
      onRef: Go.of(context).open,
      onLine: (pid, at) => _line(by[pid]!, at),
      onMenu: (pid, m, at) => _menu(by[pid]!, m, at),
    );
  }

  List<Widget> _looksNotes() => [
      for (final p in widget.all) ...[
        if (p.addLabel != null && _open?.at != p.id) Padding(padding: const EdgeInsets.only(bottom: 10), child: Align(alignment: Alignment.centerLeft, child: Pill(p.addLabel!, icon: Icons.add_rounded, onTap: () => _write(p)))),
        ..._written(p),
      ],
    ];

  /// The text goes on without a gap, whatever is written beside it.
  Widget _beside(SelectionRegistrar? here, double view) {
    final notes = <({int at, String? name, Widget note})>[], first = widget.top.length, looks = widget.live != null;
    if (looks) notes.add((at: first, name: null, note: Column(key: const ValueKey('notes'), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: _looksNotes())));
    for (final (i, p) in looks ? const <(int, Passage)>[] : widget.all.indexed) {
      final w = _written(p);
      if (w.isNotEmpty) notes.add((at: first + i, name: p.number, note: Column(key: ValueKey(('notes', p.id)), crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: w)));
    }
    return Beside(
      pair: _pair,
      scroll: _scroll,
      side: _side,
      view: view,
      apart: _apart,
      joining: _joining,
      from: _from,
      part: looks ? .6 : .55,
      bar: _tools,
      low: !_above,
      text: [
        ...widget.top,
        if (looks) Padding(padding: const EdgeInsets.only(left: 10), child: _looks()) else for (final p in widget.all) _row(p, here, under: false),
        ...widget.bottom,
      ],
      notes: notes,
    );
  }

  /// The notes on [p], and the one being written first.
  List<Widget> _written(Passage p) {
    final look = Look.of(context), ark = widget.ark, open = _open?.at == p.id ? _open : null;
    Widget slot(String id, Widget child) => RepaintBoundary(key: _slots[id] ??= GlobalKey(), child: Padding(padding: const EdgeInsets.only(bottom: 8), child: child));
    Widget? form;
    if (open != null) {
      form = _keep('form', [open, look, ark.noteLetters, ark.noteFace, ark.spacing, ark.bible, ark.bubbles, widget.preview, _above], () => NoteForm(key: open.key, ark: ark, id: open.id, note: open.note, put: open.note == null ? open.put : null, sheet: open.sheet, quote: open.quote, tapped: open.tapped, foot: _above, onDone: _done, onWhole: widget.preview ? null : _whole));
      if (open.note == null) form = Arrive(unfold: true, child: form);
      form = slot(open.id, form);
    }
    var shown = false;
    final written = <Widget>[];
    final all = ark.notesShown;
    for (final n in p.notes) {
      if (!all && n.id != _open?.id) continue;
      if (n.id == _open?.id) {
        if (form != null) written.add(form);
        shown = true;
      } else {
        final quote = _quote(p, n.mark), full = _full.contains(n.id);
        written.add(_keep(n.id, [n, look, ark.noteLetters, ark.noteFace, ark.bible, widget.preview, ark.bubbles, quote, p.id, full], () => slot(
          n.id,
          Held(all: () => widget.preview ? const [] : noteOptions(context, ark, n, open: () => _write(widget.all.where((x) => x.id == p.id).firstOrNull ?? p, n)), child: Panel(
            colour: look.paper(n.colour),
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
            onTapAt: (at) => _tap = at,
            onTap: widget.preview ? null : () => _write(widget.all.where((x) => x.id == p.id).firstOrNull ?? p, n),
            child: Fold(
              open: full,
              onTurn: () => setState(() => full ? _full.remove(n.id) : _full.add(n.id)),
              colour: look.paper(n.colour),
              most: ark.noteLetters * 8,
              child: NoteText(note: n, size: ark.noteLetters * .9, face: ark.noteFace, from: false, quote: quote),
            ),
          )),
        )));
      }
    }
    if (form != null && !shown) written.insert(0, form);
    for (final l in all ? p.pages : const <Leaf>[]) {
      written.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Align(alignment: Alignment.centerLeft, child: Pill(l.name, icon: l.sticky ? Icons.push_pin_outlined : Icons.history_edu_rounded, onTap: () => widget.onPage?.call(l)))));
    }
    return written;
  }

  Widget _row(Passage p, SelectionRegistrar? here, {bool under = true}) {
    final look = Look.of(context), ark = widget.ark, open = _open?.at == p.id, written = under ? _written(p) : const <Widget>[], i = widget.all.indexOf(p);
    final aside = _aside?.$1 == p.id ? widget.asides[_aside!.$2] : null;
    return _keep(('row', i, under), [p.id, p.block, p.number, p.name, p.addLabel, p.bars, p.picture, p.put?.place?.key, p.put == null, look, open, aside, here, ark.letters, ark.face, ark.spacing, ark.bible, ark.counting.count, widget.way, widget.refs, widget.asides, widget.target, _gutter, ...p.marks, '', ...written], () => _rowNow(i, p, here, look, open, written));
  }

  Widget _rowNow(int i, Passage p, SelectionRegistrar? here, Look look, bool open, List<Widget> written) {
    final b = p.block;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (b != null) _words(p, b, look, here),
      if (b == null && p.marks.isNotEmpty) _bars(p, look),
      if (p.addLabel != null && !open) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Align(alignment: Alignment.centerLeft, child: Pill(p.addLabel!, icon: Icons.add_rounded, onTap: () => _write(_now(i, p))))),
      if (_aside case (final int at, final String id) when at == p.id && widget.asides[id] != null) _asideBox(widget.asides[id]!, look),
    ]);
    return RepaintBoundary(child: Row(key: p.id == widget.target && p.id != 0 ? _target : null, crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: _gutter, child: p.number == null ? null : _number(i, p, look, open)),
      const SizedBox(width: 6),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          b?.boxed ?? false ? _boxed(look, text, i) : text,
          if (written.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: written)),
        ]),
      ),
    ]));
  }

  Widget _boxed(Look look, Widget child, int i) {
    bool boxed(int i) => i >= 0 && i < widget.all.length && (widget.all[i].block?.boxed ?? false);
    final first = !boxed(i - 1), last = !boxed(i + 1);
    return Container(
      margin: EdgeInsets.only(top: first ? 6 : 0, bottom: last ? 10 : 0),
      padding: EdgeInsets.fromLTRB(16, first ? 6 : 0, 14, last ? 6 : 0),
      decoration: BoxDecoration(color: look.some.withValues(alpha: .45), borderRadius: BorderRadius.vertical(top: Radius.circular(first ? 18 : 0), bottom: Radius.circular(last ? 18 : 0))),
      child: child,
    );
  }

  Widget _number(int i, Passage p, Look look, bool on) {
    final words = Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(p.number!, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: on ? Colors.white : look.accent))));
    if (p.put == null) return SizedBox(height: 42, child: words);
    return Semantics(
      button: true,
      label: '${p.name}, write a note',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Material(
          color: on ? look.fill : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: () => on ? _done() : _write(_now(i, p)), child: SizedBox(height: 42, child: words)),
        ),
      ),
    );
  }

  /// What the words themselves refer to, where the file has no link for it.
  final _links = Expando<(Block, List<Object>)>();
  (Block, List<Object>) _linked(Passage p, Block b) => p.put?.place?.isBible ?? false ? (b, const []) : _links[b] ??= () {
        final all = widget.ark.refs(b.text);
        return (linked(b, [for (final (i, r) in all.indexed) (start: r.start, end: r.end, link: 'ref-$i')]), [for (final r in all) r.to]);
      }();

  Widget _words(Passage p, Block plain, Look look, SelectionRegistrar? here) {
    if (p.picture != null) return _wordsNow(p, plain, look, here);
    final ark = widget.ark;
    return _keep(widget.all.indexOf(p), [plain, look, here, ark.letters, ark.face, ark.spacing, ark.bible, ark.counting.count, widget.way, widget.refs, widget.asides, p.id, p.put?.place?.key, ...p.marks], () => _wordsNow(p, plain, look, here));
  }

  Widget _wordsNow(Passage p, Block plain, Look look, SelectionRegistrar? here) {
    final i = widget.all.indexOf(p);
    final (b, to) = _linked(p, plain);
    final ark = widget.ark, size = ark.letters, usual = TextStyle(fontFamily: ark.face, fontSize: size, height: ark.spacing, color: look.ink, letterSpacing: 0);
    if (b.kind == BlockKind.picture || b.kind == BlockKind.answer) return Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: p.picture);
    final (style, room) = switch (b.kind) {
      BlockKind.heading => (usual.copyWith(fontSize: size * 1.55, height: 1.25, fontWeight: FontWeight.w700), const EdgeInsets.only(top: 14, bottom: 10)),
      BlockKind.subheading => (usual.copyWith(fontSize: size * 1.12, height: 1.3, fontWeight: FontWeight.w700, color: look.accent), const EdgeInsets.only(top: 18, bottom: 6)),
      BlockKind.small => (usual.copyWith(fontSize: size * .86, color: look.quiet), const EdgeInsets.only(top: 6, bottom: 4)),
      BlockKind.question => (usual.copyWith(fontSize: size * .84, color: look.quiet), const EdgeInsets.only(top: 14, bottom: 2)),
      BlockKind.caption => (usual.copyWith(fontSize: size * .84, color: look.quiet), const EdgeInsets.only(bottom: 14)),
      BlockKind.item => (usual, const EdgeInsets.fromLTRB(16, 4, 0, 6)),
      _ => (p.id == 0 ? usual.copyWith(fontStyle: FontStyle.italic) : usual, const EdgeInsets.only(top: 6, bottom: 9)),
    };
    final text = MarkedText(
        key: _text(p),
        registrar: p.put?.block == null ? null : here,
        onMark: (m) => _tapped(_now(i, p), m),
        onLine: (at) => _line(_now(i, p), at),
        onMenu: (m, at) => _menu(_now(i, p), m, at),
        block: b,
        style: style,
        marks: p.marks,
        count: ark.counting.count,
        onLink: (l) {
          if (l.startsWith('ref-')) return Go.of(context).open(to[int.parse(l.substring(4))]);
          if (widget.refs[l] case final PubCite r) return Go.of(context).quote(r);
          // A scripture opens in the floating box; the page's own copy of the
          // verse stands in while the Bible isn't here.
          final cite = l.startsWith('citation') && ark.bible != null ? ark.cites(widget.asides[l] ?? '').firstOrNull : null;
          if (cite != null) return Go.of(context).cite(cite);
          setState(() => _aside = _aside == (p.id, l) ? null : (p.id, l));
        },
    );
    return Padding(
      padding: room,
      child: Directionality(
        textDirection: widget.way ?? TextDirection.ltr,
        // Without a number to tap, a screen reader gets the note this way.
        child: p.put?.block == null || p.number != null ? text : Semantics(customSemanticsActions: {const CustomSemanticsAction(label: 'Write a note'): () => _write(p)}, child: text),
      ),
    );
  }

  Widget _asideBox(String text, Look look) {
    final ark = widget.ark, v = ark.cites(text).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        colour: look.soft,
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: TextStyle(fontFamily: ark.face, fontSize: ark.letters * .92, height: 1.45, color: look.ink)),
          Row(children: [
            if (v != null) TextButton(onPressed: () => Go.of(context).verse(v.book, v.chapter, v.first), child: const Text('Open in the Bible')),
            const Spacer(),
            IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => setState(() => _aside = null)),
          ]),
        ]),
      ),
    );
  }

  Widget _bars(Passage p, Look look) => Semantics(
        label: holds(0, p.marks.length),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: LayoutBuilder(builder: (context, box) {
            final unit = box.maxWidth / p.bars;
            return SizedBox(
              height: 14,
              child: Stack(children: [
                Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: look.some, borderRadius: BorderRadius.circular(7)))),
                for (final m in p.marks) Positioned(left: m.start * unit, width: ((m.end < 0 ? p.bars : m.end + 1) - m.start) * unit, top: 0, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: look.dot(m.colour), borderRadius: BorderRadius.circular(7)))),
              ]),
            );
          }),
        ),
      );
}
