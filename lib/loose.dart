import 'dart:convert';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Rule, Leaf, Block;
import 'package:flutter_quill/quill_delta.dart' show Delta;

import 'ark.dart';
import 'bubble.dart' show Refers;
import 'finder.dart' show editRef;
import 'inside.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart' show deskMenus;
import 'rich.dart';

export 'package:flutter_quill/flutter_quill.dart' show FlowText;

/// What's picked up: it's just where the finger has it.
class Carried {
  Carried(this.id, this.part, this.rect, this.wide, this.from);
  final String id;
  final Part part;
  Rect rect;

  /// Its width, for what has one; a bubble is as wide as it is.
  double? wide;

  /// The one in the line that was picked up; null if it lay free already.
  final GripState? from;
}

/// Everything that lies free on the page of a study: where it is, what's
/// chosen and what's being dragged. The words are told to go around it.
class Loose extends ChangeNotifier implements FlowPieces {
  Loose([this.control]);

  /// Null while it's only read.
  final QuillController? control;
  RenderFlowStage? _stage;
  List<Placed> all = const [];
  final sizes = <String, Size>{};
  final rects = <String, Rect>{};
  double column = 0, em = 17;
  Carried? hold;

  /// The id of a piece that lies free, or the one in a line.
  Object? chosen;
  @override
  int version = 0;

  /// Goes up when something else is on the page than before.
  final set = ValueNotifier(0);

  Placed? named(String id) => all.where((p) => p.id == id).firstOrNull;

  /// Takes them from the words, as these are now.
  void read(Iterable<Object?> embeds) {
    final now = <Placed>[], ids = <String>{};
    for (final e in embeds) {
      if (e is Map && e.containsKey('placed')) {
        if (_known(e) case final p? when ids.add(p.id)) now.add(p);
      }
    }
    if (now.length == all.length && [for (final (i, p) in now.indexed) identical(p, all[i])].every((b) => b)) return;
    all = now;
    sizes.removeWhere((id, _) => !ids.contains(id) && hold?.id != id);
    rects.removeWhere((id, _) => !ids.contains(id));
    if (chosen is String && !ids.contains(chosen)) chosen = null;
    version++;
    set.value++;
    notifyListeners();
  }

  /// While reading: [now] is what's there.
  void take(List<Placed> now) {
    if (now.length == all.length && [for (final (i, p) in now.indexed) jsonEncode(p.op) == jsonEncode(all[i].op)].every((b) => b)) return;
    all = now;
    rects.clear();
    version++;
  }

  static final _parsed = <String, Placed?>{};
  static Placed? _known(Map<Object?, Object?> e) {
    final data = e['placed'];
    if (data is! String) return null;
    if (_parsed.length > 400) _parsed.clear();
    return _parsed[data] ??= switch (Part.from({'placed': data})) { final Placed p => p, _ => null };
  }

  /// Room between it and the words. None on top: a line has its own.
  EdgeInsets get room => EdgeInsets.fromLTRB(em * .75, 0, em * .75, em * .35);

  FlowSpot? spot(Placed p) {
    final s = sizes[p.id];
    if (s == null || hold?.id == p.id) return null;
    return FlowSpot(p.id, Offset((p.x * column).clamp(0, max(0, column - s.width)), p.y * em) & s, room);
  }

  @override
  List<FlowSpot> of(Line line) {
    if (all.isEmpty || !line.hasEmbed) return const [];
    return [
      for (final n in line.children)
        if (n is Embed && n.value.type == 'placed')
          if (_known({'placed': n.value.data}) case final p? when named(p.id) != null) ?spot(p),
    ];
  }

  @override
  Rect? get held => switch (hold) { null => null, final h => room.inflateRect(h.rect) };

  @override
  void placed(Map<String, Rect> all) => rects
    ..clear()
    ..addAll(all);

  void choose(Object? what) {
    if (chosen == what) return;
    chosen = what;
    set.value++;
    notifyListeners();
  }

  void pick(Carried h) {
    hold = h;
    sizes[h.id] = h.rect.size;
    chosen = h.id;
    version++;
    set.value++;
    notifyListeners();
  }

  void moved() => notifyListeners();

  void leave() {
    if (hold == null) return;
    final h = hold!;
    hold = null;
    if (named(h.id) == null) chosen = null;
    version++;
    set.value++;
    notifyListeners();
  }

  @override
  void dispose() {
    set.dispose();
    super.dispose();
  }
}

/// The words of a study while they're written. What lies free on the page
/// stands in them before a paragraph; typing and deleting there leave it alone.
class PageControl extends QuillController {
  PageControl({required super.document, required super.selection, super.config}) {
    loose = Loose(this);
    aim = _aim;
    addListener(_read);
    _read();
  }
  late final Loose loose;
  bool _through = false;

  void _read() => loose.read([for (final o in document.toDelta().toList()) if (o.data is Map) o.data]);

  @override
  void dispose() {
    removeListener(_read);
    loose.dispose();
    super.dispose();
  }

  bool _isPlaced(int at) {
    if (at < 0 || at >= document.length) return false;
    final q = document.queryChild(at), line = q.node;
    if (line is! Line || !line.hasEmbed) return false;
    final leaf = line.queryChild(q.offset, true).node;
    return leaf is Embed && leaf.value.type == 'placed' && leaf.documentOffset == at;
  }

  /// Before what lies free right before [at].
  int before(int at) {
    while (_isPlaced(at - 1)) {
      at--;
    }
    return at;
  }

  /// Behind everything that stands before the paragraph [at] is in.
  int _past(int at) {
    while (_isPlaced(at)) {
      at++;
    }
    return at;
  }

  // One step with an arrow goes from the first letter to the line above.
  TextSelection _aim(TextSelection from, TextSelection to) {
    if (loose.all.isEmpty || !to.isValid) return to;
    int one(int was, int at) {
      if (!_isPlaced(at)) return at;
      final past = _past(at);
      var start = at;
      while (_isPlaced(start - 1)) {
        start--;
      }
      return was == past && at == past - 1 && start > 0 ? start - 1 : past;
    }

    // Everything is everything.
    if (!to.isCollapsed && to.start == 0 && to.end >= document.length - 1) return to;
    return to.isCollapsed ? TextSelection.collapsed(offset: one(from.extentOffset, to.extentOffset), affinity: to.affinity) : to.copyWith(baseOffset: one(from.baseOffset, to.baseOffset), extentOffset: one(from.extentOffset, to.extentOffset));
  }

  @override
  void replaceText(int index, int len, Object? data, TextSelection? textSelection, {bool ignoreFocus = false, bool shouldNotifyListeners = true}) {
    // ignore: experimental_member_use
    void go(int index, int len, TextSelection? to) => super.replaceText(index, len, data, to, ignoreFocus: ignoreFocus, shouldNotifyListeners: shouldNotifyListeners);
    if (!_through && len == 0 && loose.all.isNotEmpty) {
      final at = _past(index);
      return go(at, 0, at == index ? textSelection : TextSelection.collapsed(offset: at + (data is String ? data.length : 1)));
    }
    if (_through || loose.all.isEmpty || (index == 0 && index + len >= document.length - 1)) return go(index, len, textSelection);
    var from = index;
    final end = index + len, start = document.queryChild(index), line = start.node is Line ? start.node! as Line : null;
    if (line == null) return go(index, len, textSelection);
    from = _past(from);
    final among = [for (var i = from; i < end; i++) i].any(_isPlaced);
    if (!among && end <= line.documentOffset + line.length - 1) {
      // Within one paragraph: what stands before it isn't part of the words.
      if (from == index) return go(index, len, textSelection);
      if (from < end) return go(from, end - from, textSelection == null ? null : TextSelection.collapsed(offset: from + (data is String ? data.length : 1)));
      // Backspace before its first letter: it joins the paragraph above.
      if (data != '' || line.documentOffset == 0) return;
      return replaceText(line.documentOffset - 1, 1, '', TextSelection.collapsed(offset: line.documentOffset - 1));
    }
    // Paragraphs become one: what belongs to them goes to that one, and stays
    // where it is on the page.
    final last = document.queryChild(end).node, stop = last is Line ? last.documentOffset + last.length : end;
    final tops = {for (final l in linesOf(loose)) l.line.documentOffset: l.top}, top = tops[line.documentOffset];
    final gone = <(int, Placed)>[];
    var at = 0;
    for (final o in document.toDelta().toList()) {
      if (at >= from && at < stop && o.data is Map) {
        if (Loose._known(o.data! as Map) case final p?) gone.add((at, p));
      }
      at += o.length ?? 0;
    }
    if (gone.isEmpty) return go(from, end - from, from == index || textSelection == null ? textSelection : TextSelection.collapsed(offset: from + (data is String ? data.length : 1)));
    final to = line.documentOffset, d = Delta()..retain(to);
    for (final (at, p) in gone) {
      final own = tops[document.queryChild(at).node?.documentOffset];
      d.insert(Placed(p.id, p.part, x: p.x, w: p.w, y: max(0, p.y + (own == null || top == null ? 0 : (own - top) / loose.em))).op);
    }
    at = to;
    for (final (i, _) in gone) {
      if (i > at) d.retain(i - at);
      d.delete(1);
      at = i + 1;
    }
    final n = gone.length, inside = gone.where((g) => g.$1 < end).length;
    _through = true;
    try {
      document.compose(d, ChangeSource.local);
      final now = textSelection == null ? null : TextSelection.collapsed(offset: (from + n + (data is String ? data.length : 1)).clamp(0, document.length));
      go(from + n, end - from - inside, now);
    } finally {
      _through = false;
    }
  }

  /// Puts [p] on the page instead of what's at [had], before the paragraph
  /// that starts at [to]. One step for Undo.
  void place(Placed p, {required int had, required int count, required int to}) {
    final d = Delta();
    if (to <= had) {
      if (to > 0) d.retain(to);
      d.insert(p.op);
      if (had > to) d.retain(had - to);
      d.delete(count);
    } else {
      if (had > 0) d.retain(had);
      d.delete(count);
      if (to > had + count) d.retain(to - had - count);
      d.insert(p.op);
    }
    _one(d);
  }

  /// Takes what's at [at] off the page; [line] is put in the line instead.
  void unplace(int at, [Part? line]) {
    final d = Delta();
    if (line == null) {
      if (at > 0) d.retain(at);
      return _one(d..delete(1));
    }
    var start = document.queryChild(at).node?.documentOffset ?? at;
    if (line is Small) start = at;
    if (start > 0) d.retain(start);
    d.insert(line.op);
    if (line is! Small) d.insert('\n');
    if (at > start) d.retain(at - start);
    _one(d..delete(1));
  }

  void _one(Delta d) {
    final s = selection;
    _through = true;
    try {
      compose(d, s.isValid ? TextSelection(baseOffset: d.transformPosition(s.baseOffset), extentOffset: d.transformPosition(s.extentOffset)) : const TextSelection.collapsed(offset: 0), ChangeSource.local);
    } finally {
      _through = false;
    }
  }

  int? at(String id) {
    var i = 0;
    for (final o in document.toDelta().toList()) {
      if (o.data is Map && Loose._known(o.data! as Map)?.id == id) return i;
      i += o.length ?? 0;
    }
    return null;
  }
}

RenderObject? _words(RenderObject? of) {
  if (of == null || of is RenderEditor || of is RenderFlowColumn) return of;
  RenderObject? found;
  of.visitChildren((c) => found ??= _words(c));
  return found;
}

/// The lines of words on the page and where they begin, from the top down.
List<({Line line, double top})> linesOf(Loose loose) {
  final page = loose._stage;
  if (page == null || !page.attached) return const [];
  final root = _words(page.body);
  if (root is! RenderEditor) return const [];
  final out = <({Line line, double top})>[];
  void visit(RenderObject o, double top) {
    final here = top + ((o.parentData as BoxParentData?)?.offset.dy ?? 0);
    if (o is RenderEditableTextLine) {
      out.add((line: o.line, top: here));
    } else if (o is RenderEditableTextBlock) {
      o.visitChildren((c) => visit(c, here));
    }
  }

  root.visitChildren((c) => visit(c, 0));
  return out;
}

/// Whether [l] is a line of words, not one a picture has to itself.
bool _wordy(Line l) => !l.hasEmbed || l.children.every((n) => n is! Embed || Part.from({n.value.type: n.value.data}) is Small?);

/// The page of a study: its words, and above them what lies free.
class FlowPage extends StatefulWidget {
  const FlowPage({super.key, required this.loose, required this.style, required this.child, this.home = '', this.focus});
  final Loose loose;
  final TextStyle style;
  final String home;
  final Widget child;

  /// Of the words, which let go when something else is chosen.
  final FocusNode? focus;
  static FlowPageState? of(BuildContext context) => context.getInheritedWidgetOfExactType<_Here>()?.page;
  @override
  State<FlowPage> createState() => FlowPageState();
}

class _Here extends InheritedWidget {
  const _Here({required this.page, required super.child});
  final FlowPageState page;
  @override
  bool updateShouldNotify(_Here old) => false;
}

class FlowPageState extends State<FlowPage> {
  Loose get loose => widget.loose;
  PageControl? get control => loose.control as PageControl?;
  bool get writing => control != null;
  final _keys = FocusNode(debugLabel: 'piece', skipTraversal: true);
  EdgeDraggingAutoScroller? _edge;

  @override
  void initState() {
    super.initState();
    loose.set.addListener(_draw);
  }

  @override
  void didUpdateWidget(FlowPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loose == loose) return;
    oldWidget.loose.set.removeListener(_draw);
    loose.set.addListener(_draw);
  }

  @override
  void dispose() {
    loose.set.removeListener(_draw);
    _edge?.stopAutoScroll();
    _keys.dispose();
    super.dispose();
  }

  void _draw() => mounted ? setState(() {}) : null;

  RenderFlowStage? get stage => loose._stage;

  void choose(Object? what) {
    if (what != null) {
      widget.focus?.unfocus();
      _keys.requestFocus();
    }
    loose.choose(what);
  }

  // Dragging and resizing.
  Offset _grab = Offset.zero, _last = Offset.zero;
  Rect _was = Rect.zero;
  (int, int)? _corner;

  void pick(GripState? line, String? id, Offset at, {(int, int)? corner}) {
    final s = stage, had = id == null ? null : loose.named(id);
    if (s == null || (line == null && had == null)) return;
    final rect = line == null ? loose.rects[id] : s.rectOf(line);
    if (rect == null) return;
    final part = had?.part ?? line!.widget.part, bubble = part is Small;
    _was = rect;
    _corner = corner;
    _last = at;
    _grab = s.globalToLocal(at) - (corner == null ? rect.topLeft : Offset.zero);
    HapticFeedback.selectionClick().ignore();
    widget.focus?.unfocus();
    _keys.requestFocus();
    loose.pick(Carried(had?.id ?? Ark.newId(), part, rect, corner == null && bubble && had?.w == null ? null : rect.width, line));
    final scroll = Scrollable.maybeOf(context);
    _edge = scroll == null ? null : EdgeDraggingAutoScroller(scroll, velocityScalar: 24, onScrollViewScrolled: () => move(_last));
  }

  void move(Offset at) {
    final s = stage, h = loose.hold;
    if (s == null || h == null) return;
    _last = at;
    final p = s.globalToLocal(at), wide = loose.column;
    if (_corner case (final x, final y)) {
      final by = p - _grab, ratio = _was.height / max(1, _was.width), least = min(wide, leastOf(h.part, loose.em));
      // The way that's gone furthest counts: along or down.
      var w = _was.width + by.dx * x;
      if (y != 0 && (by.dy * y).abs() > (by.dx * x).abs()) w = _was.width + by.dy * y / max(.05, ratio);
      w = w.clamp(least, max(least, x > 0 ? wide - _was.left : _was.right)).toDouble();
      final high = y < 0 ? w * ratio : _was.height;
      h
        ..wide = w
        ..rect = Rect.fromLTWH(x > 0 ? _was.left : _was.right - w, y < 0 ? max(0, _was.bottom - high) : _was.top, w, y == 0 ? _was.height : w * ratio);
    } else {
      final o = p - _grab, z = loose.sizes[h.id] ?? h.rect.size;
      h.rect = Offset(o.dx.clamp(0, max(0, wide - z.width)).toDouble(), o.dy.clamp(0, max(0, s.foot)).toDouble()) & z;
    }
    loose.moved();
    _edge?.startAutoScrollIfNecessary(Rect.fromCenter(center: at, width: 40, height: 70));
  }

  /// It stays where it's let go: before the paragraph that begins above it.
  void drop({bool cancel = false}) {
    _edge?.stopAutoScroll();
    _edge = null;
    final h = loose.hold, c = control;
    if (h == null || c == null) return;
    _corner = null;
    if (cancel || h.rect == _was) {
      final from = h.from;
      loose.leave();
      if (from != null && from.mounted) loose.choose(from);
      return;
    }
    // Where it's drawn now is what the words went around.
    final lines = linesOf(loose).where((l) => _wordy(l.line)).toList();
    final line = lines.where((l) => l.top <= h.rect.top + .5).lastOrNull ?? lines.firstOrNull;
    if (line == null) return loose.leave();
    final wide = max(1.0, loose.column), p = Placed(h.id, h.part, x: h.rect.left / wide, y: max(0, (h.rect.top - line.top) / loose.em), w: h.wide == null ? null : h.wide! / wide);
    final had = h.from == null ? c.at(h.id) : h.from!.widget.at(), text = c.document.toPlainText();
    if (had == null) return loose.leave();
    var count = 1;
    if (h.from != null) {
      if (h.part is! Small) {
        // Its line goes along, unless it's the last there is.
        if (had + 2 < text.length && text[had + 1] == '\n') count = 2;
      } else if (had + 1 < text.length && text[had + 1] == ' ' && (had == 0 || text[had - 1] == ' ' || text[had - 1] == '\n')) {
        count = 2;
      }
    }
    loose.hold = null;
    loose.chosen = h.id;
    c.place(p, had: had, count: count, to: line.line.documentOffset);
    loose
      ..version += 1
      ..set.value += 1
      ..moved();
    HapticFeedback.selectionClick().ignore();
  }

  void change(Object what, Part to) {
    final c = control;
    if (c == null) return;
    if (what is GripState) return what.widget.onChange(to);
    final p = loose.named(what as String), at = c.at(what);
    if (p != null && at != null) c.place(Placed(p.id, to, x: p.x, y: p.y, w: p.w), had: at, count: 1, to: at);
  }

  void takeOut(Object what) {
    loose.choose(null);
    if (what is GripState) return what.widget.onDrop();
    if (control?.at(what as String) case final at?) control!.unplace(at);
  }

  void backInLine(String id) {
    final p = loose.named(id), at = control?.at(id);
    loose.choose(null);
    if (p != null && at != null) control!.unplace(at, p.part);
  }

  @override
  Widget build(BuildContext context) {
    final hold = loose.hold, chosen = loose.chosen, look = Look.of(context), style = widget.style;
    loose.em = style.fontSize ?? 17;
    Widget piece(String id, Part part) => Grip(
          loose: loose,
          part: part,
          id: id,
          at: () => control?.at(id) ?? 0,
          onChange: (p) => change(id, p),
          onDrop: () => takeOut(id),
          child: AnimatedOpacity(opacity: hold?.id == id ? .9 : 1, duration: takes(context, 120), child: LaidView(part, style: style, home: widget.home, wide: (hold?.id == id ? hold!.wide : loose.named(id)?.w) != null)),
        );
    final part = chosen is GripState ? chosen.widget.part : chosen is String ? loose.named(chosen)?.part ?? hold?.part : null;
    Widget page = FlowScope(
      pieces: loose,
      child: _Here(
        page: this,
        child: _Stage(loose: loose, children: [
          _Seat(kind: _Kind.body, child: widget.child),
          for (final p in loose.all) _Seat(key: ValueKey(p.id), kind: _Kind.piece, id: p.id, child: piece(p.id, p.part)),
          if (hold != null && loose.named(hold.id) == null) _Seat(key: ValueKey(hold.id), kind: _Kind.piece, id: hold.id, child: piece(hold.id, hold.part)),
          if (writing && part != null) ...[
            _Seat(key: const ValueKey('frame'), kind: _Kind.frame, child: TapRegion(groupId: loose, child: _Frame(this, part, chosen!))),
            if (hold == null) _Seat(key: const ValueKey('bar'), kind: _Kind.bar, child: TapRegion(groupId: loose, onTapOutside: (_) => loose.choose(null), child: Arrive(child: PieceBar(this, part, chosen)))),
          ],
        ]),
      ),
    );
    if (!writing) return page;
    page = CallbackShortcuts(
      bindings: {
        if (chosen != null) ...{
          const SingleActivator(LogicalKeyboardKey.delete): () => takeOut(chosen),
          const SingleActivator(LogicalKeyboardKey.backspace): () => takeOut(chosen),
          const SingleActivator(LogicalKeyboardKey.escape): () => loose.choose(null),
        },
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () => control!.undo(),
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () => control!.redo(),
      },
      child: Focus(focusNode: _keys, child: IconTheme.merge(data: IconThemeData(color: look.ink), child: const SizedBox.shrink())),
    ).let((keys) => Stack(children: [page, keys]));
    return page;
  }
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

double leastOf(Part p, double em) => em * switch (p) { Picture() => 3, TablePart() => 8, ClipPart() => 12, ScrollPart() => 9, NotePart() => 9, _ => 3 };

/// Goes along the outside of what's chosen, with a point on each corner to
/// make it larger or smaller by. Something without a fixed shape has them at
/// its sides: there only the width is its own.
class _Frame extends StatelessWidget {
  const _Frame(this.page, this.part, this.what);
  final FlowPageState page;
  final Part part;
  final Object what;
  static const out = 18.0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), shaped = part is Picture || part is Bubble;
    Widget point(int x, int y) => Align(
          alignment: Alignment(x.toDouble(), y.toDouble()),
          child: Semantics(
            label: 'Drag to change the size',
            child: MouseRegion(
              cursor: y == 0 ? SystemMouseCursors.resizeLeftRight : x == y ? SystemMouseCursors.resizeUpLeftDownRight : SystemMouseCursors.resizeUpRightDownLeft,
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  // At once: whoever is on the point means the point.
                  ImmediateMultiDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<ImmediateMultiDragGestureRecognizer>(ImmediateMultiDragGestureRecognizer.new, (r) => r.onStart = (at) {
                        if (page.loose.hold != null) return null;
                        page.pick(what is GripState ? what as GripState : null, what is String ? what as String : null, at, corner: (x, y));
                        return _Pull(page, at);
                      }),
                },
                child: SizedBox.square(
                  dimension: out * 2,
                  child: Center(child: Container(key: ValueKey('point $x $y'), width: y == 0 ? 8 : 13, height: y == 0 ? 24 : 13, decoration: BoxDecoration(color: look.card, borderRadius: BorderRadius.circular(7), border: Border.all(color: look.accent, width: 2.2), boxShadow: look.lifted))),
                ),
              ),
            ),
          ),
        );
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: Padding(padding: const EdgeInsets.all(out - 3), child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: look.accent.withValues(alpha: .75), width: 1.6)))))),
      if (shaped) ...[point(-1, -1), point(1, -1), point(-1, 1), point(1, 1)] else ...[point(-1, 0), point(1, 0)],
    ]);
  }
}

/// What can be done with it, over it.
class PieceBar extends StatelessWidget {
  const PieceBar(this.page, this.part, this.what, {super.key});
  final FlowPageState page;
  final Part part;
  final Object what;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), id = what is String ? what as String : null, p = part;
    Widget button(IconData i, String name, VoidCallback f) => IconButton(tooltip: name, icon: Icon(i, size: 21), visualDensity: VisualDensity.compact, onPressed: f);
    Future<void> edit(Future<Object?> Function() ask) async {
      final did = await ask();
      if (did is Part) page.change(what, did);
      if (did == true) page.takeOut(what);
    }

    return Material(
      color: look.card,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: .35),
      shape: StadiumBorder(side: BorderSide(color: look.line)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (p is Picture) button(Icons.zoom_out_map_rounded, 'Look at it larger', () => lookAt(context, p)),
          if (p is Picture) button(Icons.short_text_rounded, 'Words under it', () => edit(() => askPicture(context, p, sizes: id == null))),
          // With a mouse that's in the menu of the right button.
          if (p is Bubble && !deskMenus && Refers.of(context) != null)
            TextButton.icon(
              onPressed: () {
                final at = id == null ? (what as GripState).widget.at() : page.control!.at(id), sheet = Refers.of(context)!, over = Navigator.of(context).context;
                page.loose.choose(null);
                if (at != null) editRef(over, sheet, at, 1, p.to).ignore();
              },
              icon: const Icon(Icons.edit_location_alt_outlined, size: 19),
              label: const Text('Edit'),
            ),
          if (p is TablePart) TextButton.icon(onPressed: () => edit(() => editTable(context, p)), icon: const Icon(Icons.edit_outlined, size: 19), label: const Text('Edit')),
          if (id != null) button(Icons.wrap_text_rounded, p is Small ? 'Back among the words' : 'Back on a line of its own', () => page.backInLine(id)),
          button(Icons.delete_outline_rounded, 'Take it out', () => page.takeOut(what)),
        ]),
      ),
    );
  }
}

class _Pull extends Drag {
  _Pull(this.page, this.at);
  final FlowPageState page;
  Offset at;
  @override
  void update(DragUpdateDetails details) => page.move(at = details.globalPosition);
  @override
  void end(DragEndDetails details) => page.drop();
  @override
  void cancel() => page.drop(cancel: true);
}

/// Lets a piece be picked up: with the mouse at once, with a finger by holding
/// it a moment, or at once when it's chosen already.
class Grip extends StatefulWidget {
  const Grip({super.key, required this.loose, required this.part, required this.at, required this.onChange, required this.onDrop, required this.child, this.id});
  final Loose loose;
  final Part part;
  final String? id;

  /// Where it stands in the words now.
  final int Function() at;
  final ValueChanged<Part> onChange;
  final VoidCallback onDrop;
  final Widget child;
  @override
  State<Grip> createState() => GripState();
}

class GripState extends State<Grip> {
  FlowPageState? get page => FlowPage.of(context);
  Object get me => widget.id ?? this;

  @override
  void dispose() {
    final l = widget.loose;
    if (identical(l.chosen, this)) l.chosen = null;
    super.dispose();
  }

  Drag? _start(Offset at) {
    final p = page;
    if (p == null || widget.loose.hold != null) return null;
    p.pick(widget.id == null ? this : null, widget.id, at);
    return _Pull(p, at);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loose.control == null) return widget.child;
    // A picture and a table do nothing by themselves while there's writing.
    final still = widget.part is Picture || widget.part is TablePart || widget.part is Newfangled;
    return Measured(
      child: TapRegion(
      groupId: widget.loose,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _Now: GestureRecognizerFactoryWithHandlers<_Now>(_Now.new, (r) => r
              ..finger = (() => widget.loose.chosen == me)
              ..onStart = _start),
            _Later: GestureRecognizerFactoryWithHandlers<_Later>(_Later.new, (r) => r
              ..finger = (() => widget.loose.chosen != me)
              ..onStart = _start),
          },
          child: GestureDetector(
            onTap: still ? () => widget.loose.chosen == me ? _again() : page?.choose(me) : null,
            child: still ? AbsorbPointer(child: widget.child) : widget.child,
          ),
        ),
      ),
    ),
    );
  }

  /// Tapped once more: into the table, or a closer look.
  Future<void> _again() async {
    final p = widget.part;
    if (p is Picture) return lookAt(context, p);
    if (p is! TablePart) return;
    final did = await editTable(context, p);
    if (did is Part) widget.onChange(did);
    if (did == true) widget.onDrop();
  }
}

class _Now extends ImmediateMultiDragGestureRecognizer {
  bool Function()? finger;
  @override
  bool isPointerAllowed(PointerDownEvent event) => super.isPointerAllowed(event) && (event.kind == PointerDeviceKind.mouse || (finger?.call() ?? false));
}

class _Later extends DelayedMultiDragGestureRecognizer {
  _Later() : super(delay: const Duration(milliseconds: 260));
  bool Function()? finger;
  @override
  bool isPointerAllowed(PointerDownEvent event) => super.isPointerAllowed(event) && event.kind != PointerDeviceKind.mouse && (finger?.call() ?? true);
}

/// Around something in a line. While it's picked up it takes no room there,
/// but stays: the finger is still on it.
class Lifted extends SingleChildRenderObjectWidget {
  const Lifted({super.key, required this.loose, required super.child});
  final Loose loose;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLifted(loose);
  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderLifted).loose = loose;
}

class _RenderLifted extends RenderProxyBox {
  _RenderLifted(this._loose);
  Loose _loose;
  set loose(Loose v) {
    if (v == _loose) return;
    if (attached) _loose.removeListener(_look);
    _loose = v;
    if (attached) v.addListener(_look);
    _look();
  }

  bool _up = false;
  void _look() {
    final from = _loose.hold?.from, up = from != null && from.mounted && _has(from.context.findRenderObject());
    if (up == _up) return;
    _up = up;
    markNeedsLayout();
    markNeedsPaint();
  }

  bool _has(RenderObject? o) {
    for (var x = o; x != null; x = x.parent) {
      if (x == this) return true;
    }
    return false;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _loose.addListener(_look);
  }

  @override
  void detach() {
    _loose.removeListener(_look);
    super.detach();
  }

  @override
  void performLayout() {
    child!.layout(constraints.loosen(), parentUsesSize: true);
    size = _up ? constraints.constrain(Size(constraints.hasTightWidth ? constraints.maxWidth : 0, 0)) : constraints.constrain(child!.size);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => _up ? constraints.constrain(Size.zero) : constraints.constrain(child!.getDryLayout(constraints.loosen()));
  @override
  void paint(PaintingContext context, Offset offset) => _up ? null : super.paint(context, offset);
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => !_up && super.hitTest(result, position: position);
}

enum _Kind { body, piece, frame, bar }

class _SeatData extends ContainerBoxParentData<RenderBox> {
  _Kind kind = _Kind.body;
  String? id;
}

class _Seat extends ParentDataWidget<_SeatData> {
  const _Seat({super.key, required this.kind, this.id, required super.child});
  final _Kind kind;
  final String? id;
  @override
  void applyParentData(RenderObject renderObject) {
    final d = renderObject.parentData! as _SeatData;
    if (d.kind == kind && d.id == id) return;
    d
      ..kind = kind
      ..id = id;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => _Stage;
}

class _Stage extends MultiChildRenderObjectWidget {
  const _Stage({required this.loose, required super.children});
  final Loose loose;
  @override
  RenderFlowStage createRenderObject(BuildContext context) => RenderFlowStage(loose);
  @override
  void updateRenderObject(BuildContext context, RenderFlowStage renderObject) => renderObject.loose = loose;
}

/// First the pieces, to know how large they are; then the words around them;
/// and then it's known where the pieces go.
class RenderFlowStage extends RenderBox with ContainerRenderObjectMixin<RenderBox, _SeatData>, RenderBoxContainerDefaultsMixin<RenderBox, _SeatData> {
  RenderFlowStage(this._loose) {
    _loose._stage = this;
  }
  Loose _loose;
  set loose(Loose v) {
    if (v == _loose) return;
    if (attached) _loose.removeListener(markNeedsLayout);
    if (_loose._stage == this) _loose._stage = null;
    _loose = v.._stage = this;
    if (attached) v.addListener(markNeedsLayout);
    markNeedsLayout();
  }

  RenderBox? get body {
    for (var c = firstChild; c != null; c = childAfter(c)) {
      if (_of(c).kind == _Kind.body) return c;
    }
    return null;
  }

  /// Where the words end: nothing goes further down than right under them.
  double foot = 0;

  static _SeatData _of(RenderBox c) => c.parentData! as _SeatData;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SeatData) child.parentData = _SeatData();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _loose
      .._stage = this
      ..addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _loose.removeListener(markNeedsLayout);
    super.detach();
  }

  Rect? rectOf(GripState g) {
    final b = g.mounted ? g.context.findRenderObject() : null;
    return b is RenderBox && b.attached && b.hasSize ? b.localToGlobal(Offset.zero, ancestor: this) & b.size : null;
  }

  Object? _laid;

  @override
  void performLayout() {
    final l = _loose, wide = constraints.maxWidth, body = this.body!;
    var news = l.column != wide;
    l.column = wide;
    final h = l.hold;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      final d = _of(c);
      if (d.kind != _Kind.piece) continue;
      final at = l.named(d.id!), up = h?.id == d.id, w = up ? h!.wide : at?.w == null ? null : at!.w! * wide, part = up ? h!.part : at?.part;
      final least = part == null ? 0.0 : min(wide, leastOf(part, l.em));
      c.layout(w == null ? BoxConstraints(maxWidth: wide) : BoxConstraints.tightFor(width: w.clamp(min(least, wide), wide)), parentUsesSize: true);
      final s = c.size;
      if (l.sizes[d.id] != s) {
        l.sizes[d.id!] = s;
        news = true;
      }
      if (up) h!.rect = h.rect.topLeft & s;
    }
    if (news) l.version++;
    final now = (l.version, h?.rect, l.em);
    if (_laid != now) {
      _laid = now;
      final words = _words(body);
      if (words != null) invokeLayoutCallback<BoxConstraints>((_) => words.markNeedsLayout());
    }
    body.layout(BoxConstraints(minWidth: wide, maxWidth: wide), parentUsesSize: true);
    _of(body).offset = Offset.zero;
    final words = _words(body), from = words is RenderBox ? MatrixUtils.transformPoint(words.getTransformTo(this), Offset.zero) : Offset.zero;
    foot = body.size.height;
    var low = foot;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      final d = _of(c);
      if (d.kind != _Kind.piece) continue;
      d.offset = h?.id == d.id ? h!.rect.topLeft : (l.rects[d.id]?.topLeft ?? Offset.zero) + from;
      low = max(low, d.offset.dy + c.size.height + 4);
    }
    size = constraints.constrain(Size(wide, low));
    final chosen = l.chosen;
    final rect = chosen is GripState ? _inLine(chosen) : h != null && h.id == chosen ? h.rect : l.rects[chosen]?.shift(from);
    for (var c = firstChild; c != null; c = childAfter(c)) {
      final d = _of(c), r = rect ?? Rect.zero;
      if (d.kind == _Kind.frame) {
        final f = r.inflate(_Frame.out);
        c.layout(BoxConstraints.tight(f.size));
        d.offset = rect == null ? const Offset(-9999, 0) : f.topLeft;
      } else if (d.kind == _Kind.bar) {
        c.layout(BoxConstraints(maxWidth: wide), parentUsesSize: true);
        final above = r.top - c.size.height - 12;
        d.offset = rect == null ? const Offset(-9999, 0) : Offset((r.center.dx - c.size.width / 2).clamp(0, max(0, wide - c.size.width)), above > -30 ? above : r.bottom + 12);
      }
    }
  }

  // Everything around it was laid out just now, so its place is known.
  Rect? _inLine(GripState g) {
    final b = g.mounted ? g.context.findRenderObject() : null;
    if (b is! RenderBox || !b.attached) return null;
    return MatrixUtils.transformRect(b.getTransformTo(this), Offset.zero & (_measured[b] ?? Size.zero));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  // The frame and the bar may stick out a little, over the title.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!(Offset.zero & size).inflate(70).contains(position)) return false;
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

/// Says how large it is, also to who isn't its parent.
class Measured extends SingleChildRenderObjectWidget {
  const Measured({super.key, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasured();
}

final _measured = Expando<Size>();

class _RenderMeasured extends RenderProxyBox {
  @override
  void performLayout() {
    super.performLayout();
    _measured[this] = size;
  }
}

/// The lines of a study that's only read, one under the other, around what
/// lies free.
class FlowColumn extends MultiChildRenderObjectWidget {
  const FlowColumn({super.key, required this.loose, required this.own, required super.children});
  final Loose loose;

  /// What belongs to each line.
  final List<List<Placed>> own;
  @override
  RenderFlowColumn createRenderObject(BuildContext context) => RenderFlowColumn(loose, own);
  @override
  void updateRenderObject(BuildContext context, RenderFlowColumn renderObject) => renderObject
    ..loose = loose
    ..own = own
    ..markNeedsLayout();
}

class _LineData extends ContainerBoxParentData<RenderBox> {}

class RenderFlowColumn extends RenderBox with ContainerRenderObjectMixin<RenderBox, _LineData>, RenderBoxContainerDefaultsMixin<RenderBox, _LineData> {
  RenderFlowColumn(this.loose, this.own);
  Loose loose;
  List<List<Placed>> own;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _LineData) child.parentData = _LineData();
  }

  @override
  void performLayout() {
    final wide = constraints.maxWidth, run = FlowRun(pieces: loose, version: loose.version), plain = BoxConstraints(minWidth: wide, maxWidth: wide);
    var y = 0.0, i = 0;
    for (var c = firstChild; c != null; c = childAfter(c)) {
      run.layout(c, plain, Offset(0, y), [for (final p in i < own.length ? own[i] : const <Placed>[]) ?loose.spot(p)]);
      (c.parentData! as _LineData).offset = Offset(0, y);
      y += c.size.height;
      i++;
    }
    loose.placed({for (final s in run.spots) s.id: s.rect});
    size = constraints.constrain(Size(wide, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

/// Something with a line to itself: it goes below what lies in its way.
class FlowBelow extends SingleChildRenderObjectWidget {
  const FlowBelow({super.key, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBelow();
}

class _RenderBelow extends RenderShiftedBox {
  _RenderBelow() : super(null);
  @override
  void performLayout() {
    final c = constraints;
    child!.layout(BoxConstraints(minWidth: c.minWidth, maxWidth: c.maxWidth), parentUsesSize: true);
    final down = c is FlowConstraints ? flowClear(c.holes, child!.size) : 0.0;
    (child!.parentData! as BoxParentData).offset = Offset(0, down);
    size = c.constrain(Size(child!.size.width, child!.size.height + down));
  }
}

/// A bullet, a number or a tick, and the words that hang beside it.
class FlowHung extends MultiChildRenderObjectWidget {
  FlowHung({super.key, required this.room, required Widget sign, required Widget words}) : super(children: [sign, words]);
  final double room;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHung(room);
  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderHung).room = room;
}

class _RenderHung extends RenderBox with ContainerRenderObjectMixin<RenderBox, _LineData>, RenderBoxContainerDefaultsMixin<RenderBox, _LineData> {
  _RenderHung(this._room);
  double _room;
  set room(double v) {
    if (v == _room) return;
    _room = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _LineData) child.parentData = _LineData();
  }

  @override
  void performLayout() {
    final c = constraints, sign = firstChild!, words = lastChild!;
    var inner = c.deflate(EdgeInsets.only(left: _room));
    if (inner is FlowConstraints && inner.holes.isNotEmpty) inner = inner.before(_room);
    words.layout(inner, parentUsesSize: true);
    (words.parentData! as _LineData).offset = Offset(_room, 0);
    sign.layout(BoxConstraints.tightFor(width: _room), parentUsesSize: true);
    (sign.parentData! as _LineData).offset = words is RenderFlowText ? words.first : Offset.zero;
    size = c.constrain(Size(c.maxWidth, max(words.size.height, sign.size.height)));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

/// Made to be picked up in a page that's written on; elsewhere it's just there.
class Gripped extends InheritedWidget {
  const Gripped({super.key, required this.make, required super.child});
  final Widget Function(Widget child) make;
  static Widget on(BuildContext context, Widget child) => context.getInheritedWidgetOfExactType<Gripped>()?.make(child) ?? child;
  @override
  bool updateShouldNotify(Gripped old) => false;
}
