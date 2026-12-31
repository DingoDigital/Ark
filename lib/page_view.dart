import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import 'motion.dart';
import 'reader/article.dart';
import 'reader/words.dart';
import 'study.dart';

/// Letters [from] up to [to] of the piece of text [pid].
typedef Bit = ({int pid, int from, int to});

/// The page of a PDF as it looks, with its highlights on the words. Holding a
/// finger on a word, or dragging with a mouse, chooses words; the bar with the
/// colours and the notes are the same as beside any other text.
class LivePage extends StatefulWidget {
  const LivePage({super.key, required this.blocks, required this.plan, required this.draw, required this.marks, required this.count, required this.zoom, required this.scroll, required this.onStart, required this.onPick, required this.onMark, required this.onLine, this.onMenu, this.refs = _none, this.onRef});
  static List<({int start, int end, Object to})> _none(String text) => const [];
  final List<Block> blocks;
  final PagePlan plan;

  /// The page as a picture, so many dots wide.
  final Future<ui.Image> Function(int width) draw;
  final List<Mark> marks;
  final Count count;
  final ValueNotifier<double> zoom;
  final ScrollController scroll;

  /// Choosing begins, or its ends are moved; then what's chosen, and where on
  /// the screen.
  final VoidCallback onStart;
  final void Function(List<Bit> bits, Rect at) onPick;
  final void Function(Mark mark, Rect at) onMark;
  final void Function(int pid, Offset at) onLine;

  /// A right click, on a paragraph or one of its highlights.
  final void Function(int pid, Mark? mark, Offset at)? onMenu;

  /// What a text refers to, and a tap on one.
  final List<({int start, int end, Object to})> Function(String text) refs;
  final ValueChanged<Object>? onRef;
  @override
  State<LivePage> createState() => LivePageState();
}

/// A line on the page: which letters, and how high it is.
typedef _Row = ({int block, int from, int to, Rect box});

/// A letter: the block's place in the list, and the letter's in it.
typedef _Spot = ({int block, int letter});

class LivePageState extends State<LivePage> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  final _side = ScrollController(), _paper = GlobalKey();
  late final List<Block> _blocks = [for (final b in widget.blocks) if (widget.plan.letters[b.pid] != null) b];
  late final List<_Row> _rows = [for (final (i, b) in _blocks.indexed) ..._rowsOf(i, widget.plan.letters[b.pid]!)];
  Set<String> _new = const {};
  ui.Image? _image;
  String? _wrong;
  Timer? _sharper;
  int _drawing = 0;
  double _wide = 0;
  (_Spot, _Spot)? _chosen;

  static List<_Row> _rowsOf(int block, List<Rect?> letters) {
    final out = <_Row>[];
    Rect? box, last;
    var from = 0;
    for (var i = 0; i < letters.length; i++) {
      final r = letters[i];
      if (r == null || r.width <= 0 && r.height <= 0) continue;
      if (box != null && last != null && (r.left < last.left - r.height || r.top >= box.bottom || r.bottom <= box.top)) {
        out.add((block: block, from: from, to: i, box: box));
        box = null;
        from = i;
      }
      box = box?.expandToInclude(r) ?? r;
      last = r;
    }
    if (box != null) out.add((block: block, from: from, to: letters.length, box: box));
    return out;
  }

  @override
  void didUpdateWidget(LivePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final had = {for (final m in oldWidget.marks) m.id}, fresh = {for (final m in widget.marks) if (!had.contains(m.id)) m.id};
    if (fresh.isEmpty || still(context)) return;
    _new = fresh;
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    widget.zoom.removeListener(_zoomed);
    _sharper?.cancel();
    _drawing = -1;
    _image?.dispose();
    _move.dispose();
    _side.dispose();
    super.dispose();
  }

  Future<void> _draw() async {
    final n = ++_drawing, w = min(2600, (_wide * widget.zoom.value * MediaQuery.devicePixelRatioOf(context)).round());
    if (w <= 0) return;
    try {
      final got = await widget.draw(w);
      if (!mounted || n != _drawing) return got.dispose();
      setState(() {
        _image?.dispose();
        _image = got;
      });
    } catch (_) {
      if (mounted && n == _drawing && _image == null) setState(() => _wrong = 'This page couldn\'t be drawn. Its words are under "Text".');
    }
  }

  void clear() {
    if (mounted && _chosen != null) setState(() => _chosen = null);
  }

  double get _scale => _wide * widget.zoom.value / widget.plan.width;
  RenderBox? get _box => _paper.currentContext?.findRenderObject() as RenderBox?;
  Offset _onPaper(Offset global) => _box!.globalToLocal(global) / _scale;
  Rect _onScreen(Rect r) => _box!.localToGlobal(r.topLeft * _scale) & r.size * _scale;

  /// The letter nearest to a place on the page, or null for one too far off.
  _Spot? _near(Offset at, {double within = double.infinity}) {
    _Row? best;
    var far = within;
    for (final r in _rows) {
      final d = Offset(max(0, max(r.box.left - at.dx, at.dx - r.box.right)), 3 * max(0, max(r.box.top - at.dy, at.dy - r.box.bottom))).distance;
      if (d < far || best == null && d <= far) (best, far) = (r, d);
    }
    if (best == null) return null;
    final letters = widget.plan.letters[_blocks[best.block].pid]!;
    var i = best.from, off = double.infinity;
    for (var k = best.from; k < best.to; k++) {
      final r = letters[k];
      if (r == null) continue;
      final d = max(0.0, max(r.left - at.dx, at.dx - r.right));
      if (d < off) (i, off) = (k, d);
    }
    return (block: best.block, letter: i);
  }

  /// What's chosen, as whole words.
  List<Bit> get _bits {
    final c = _chosen;
    if (c == null) return const [];
    final (a, b) = c.$1.block < c.$2.block || c.$1.block == c.$2.block && c.$1.letter <= c.$2.letter ? c : (c.$2, c.$1);
    return [
      for (var i = a.block; i <= b.block; i++)
        if (widget.count.touched(_blocks[i].text, i == a.block ? a.letter : 0, i == b.block ? b.letter + 1 : _blocks[i].text.length, skip: _blocks[i].skip) case final t?) (pid: _blocks[i].pid!, from: t.from, to: t.to),
    ];
  }

  /// The scriptures and publications the page refers to.
  late final _links = <({List<Rect> lines, Object to})>[
    if (widget.onRef != null)
      for (final b in _blocks)
        for (final r in widget.refs(b.text)) (lines: [for (final l in _lines(b.pid!, r.start, r.end)) l.deflate(l.height * .1)], to: r.to),
  ];

  /// The lines these letters are on, each as high as the whole line.
  List<Rect> _lines(int pid, int from, int to) {
    final i = _blocks.indexWhere((b) => b.pid == pid);
    if (i < 0) return const [];
    final letters = widget.plan.letters[pid]!;
    return [
      for (final r in _rows)
        if (r.block == i && r.from < to && r.to > from)
          if ([for (var k = max(from, r.from); k < min(to, r.to); k++) ?letters[k]] case final on when on.isNotEmpty)
            () {
              final all = on.reduce((a, b) => a.expandToInclude(b));
              return Rect.fromLTRB(all.left, r.box.top, all.right, r.box.bottom).inflate(r.box.height * .12);
            }(),
    ];
  }

  void _start(Offset global) {
    final s = _near(_onPaper(global), within: 40);
    if (s == null) return;
    widget.onStart();
    setState(() => _chosen = (s, s));
  }

  void _goOn(Offset global, {bool first = false}) {
    final c = _chosen, s = _near(_onPaper(global));
    if (c == null || s == null) return;
    setState(() => _chosen = first ? (s, c.$2) : (c.$1, s));
  }

  void _end() {
    final bits = _bits;
    if (bits.isEmpty) return clear();
    widget.onPick(bits, _onScreen([for (final b in bits) ..._lines(b.pid, b.from, b.to)].reduce((a, b) => a.expandToInclude(b))));
  }

  void _tap(Offset global) {
    clear();
    final at = _onPaper(global);
    for (final m in widget.marks.reversed) {
      final lines = _of(m);
      if (lines.any((r) => r.inflate(2).contains(at))) return widget.onMark(m, _onScreen(lines.reduce((a, b) => a.expandToInclude(b))));
    }
    for (final l in _links) {
      if (l.lines.any((r) => r.inflate(3).contains(at))) return widget.onRef!(l.to);
    }
    final s = _near(at, within: 24);
    if (s != null) widget.onLine(_blocks[s.block].pid!, global);
  }

  void _menu(Offset global) {
    final at = _onPaper(global), s = _near(at, within: 24), m = widget.marks.reversed.where((m) => _of(m).any((r) => r.inflate(2).contains(at))).firstOrNull;
    if (m != null || s != null) widget.onMenu?.call(m?.verse ?? _blocks[s!.block].pid!, m, global);
  }

  List<Rect> _of(Mark m) {
    final b = _blocks.where((b) => b.pid == m.verse).firstOrNull, s = b == null ? null : widget.count.span(b.text, m.start, m.end, skip: b.skip);
    return s == null ? const [] : _lines(m.verse, s.$1, s.$2);
  }

  /// Closer or further, with what's under [at] staying there.
  void zoomTo(double to, {Offset? at}) {
    final was = widget.zoom.value, now = to.clamp(1.0, 5.0), box = _box;
    if (now == was || box == null) return;
    final by = now / was, here = at == null ? Offset(_side.offset + _wide / 2, 0) : box.globalToLocal(at);
    _byHand = true;
    widget.zoom.value = now;
    _byHand = false;
    setState(() {});
    // Before it's laid out again, so that nothing jumps.
    _side.position.correctPixels(max(0, _side.offset + here.dx * (by - 1)));
    if (at != null) widget.scroll.position.correctPixels(max(0, widget.scroll.offset + here.dy * (by - 1)));
    _soon();
  }

  void _soon() {
    _sharper?.cancel();
    _sharper = Timer(const Duration(milliseconds: 220), () => unawaited(_draw()));
  }

  /// The buttons over the page.
  bool _byHand = false;
  void _zoomed() {
    if (_byHand || !mounted) return;
    setState(() {});
    _soon();
  }

  @override
  void initState() {
    super.initState();
    widget.zoom.addListener(_zoomed);
  }

  double _from = 1;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        if (_wide != room.maxWidth) {
          _wide = room.maxWidth;
          WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _draw() : null);
        }
        final look = Look.of(context), z = widget.zoom.value, size = Size(_wide * z, _wide * z * widget.plan.height / widget.plan.width);
        final bright = Look.named(null, dark: false), bits = _bits, ends = [for (final b in bits) ..._lines(b.pid, b.from, b.to)];
        final strokes = [for (final m in widget.marks) (lines: _of(m), colour: bright.mark(m.colour), fresh: _new.contains(m.id))];
        return RawGestureDetector(
          gestures: {_Pinch: GestureRecognizerFactoryWithHandlers<_Pinch>(_Pinch.new, (g) => g
            ..onStart = ((_) => _from = widget.zoom.value)
            ..onUpdate = (d) => zoomTo(_from * d.scale, at: d.focalPoint))},
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SingleChildScrollView(
              controller: _side,
              scrollDirection: Axis.horizontal,
              child: RawGestureDetector(
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) => g
                    ..onTapUp = ((d) => _tap(d.globalPosition))
                    ..onSecondaryTapUp = (d) => _menu(d.globalPosition)),
                  LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                    () => LongPressGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus}),
                    (g) => g
                      ..onLongPressStart = (d) {
                        HapticFeedback.selectionClick();
                        _start(d.globalPosition);
                      }
                      ..onLongPressMoveUpdate = ((d) => _goOn(d.globalPosition))
                      ..onLongPressEnd = (_) => _end(),
                  ),
                  PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
                    () => PanGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse}),
                    (g) => g
                      ..dragStartBehavior = DragStartBehavior.down
                      ..onStart = ((d) => _start(d.globalPosition))
                      ..onUpdate = ((d) => _goOn(d.globalPosition))
                      ..onEnd = (_) => _end(),
                  ),
                },
                behavior: HitTestBehavior.opaque,
                child: MouseRegion(
                  cursor: _blocks.isEmpty ? MouseCursor.defer : SystemMouseCursors.text,
                  child: SizedBox.fromSize(
                    key: _paper,
                    size: size,
                    child: Stack(key: const ValueKey('paper'), clipBehavior: Clip.none, children: [
                      Positioned.fill(
                        child: Semantics(
                          label: _blocks.isEmpty ? 'A page without words' : [for (final b in _blocks) b.text].join('\n'),
                          child: CustomPaint(painter: _Paper(_image, strokes, [for (final l in _links) ...l.lines], look.dark ? bright.accent : look.accent, ends, look.accent.withValues(alpha: .28), _scale, _move)),
                        ),
                      ),
                      if (_image == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: _wrong == null ? const CircularProgressIndicator() : Text(_wrong!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF2A2338))))),
                      if (ends.isNotEmpty) ...[_handle(ends.first.bottomLeft * _scale, look, true), _handle(ends.last.bottomRight * _scale, look, false)],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      });

  /// A knob to move one end of what's chosen.
  Widget _handle(Offset at, Look look, bool first) => Positioned(
        left: at.dx - (first ? 34 : 10),
        top: at.dy - 8,
        child: RawGestureDetector(
          gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
          child: Listener(
            onPointerDown: (_) {
              // In reading order, so that this end is the one that's moved.
              final (a, b) = _chosen!;
              if (a.block > b.block || a.block == b.block && a.letter > b.letter) _chosen = (b, a);
              widget.onStart();
            },
            onPointerMove: (e) => _goOn(e.position - const Offset(0, 16), first: first),
            onPointerUp: (_) => _end(),
            child: SizedBox(width: 44, height: 44, child: Align(alignment: first ? const Alignment(.4, -.5) : const Alignment(-.4, -.5), child: Container(width: 18, height: 18, decoration: BoxDecoration(color: look.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))))),
          ),
        ),
      );
}

/// Two fingers only: with one, the page scrolls.
class _Pinch extends ScaleGestureRecognizer {
  _Pinch() : super(supportedDevices: const {PointerDeviceKind.touch});
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (pointerCount >= 2) resolve(GestureDisposition.accepted);
  }

  @override
  void resolve(GestureDisposition disposition) {
    if (disposition == GestureDisposition.accepted && pointerCount < 2) return;
    super.resolve(disposition);
  }
}

class _Paper extends CustomPainter {
  _Paper(this.image, this.strokes, this.links, this.line, this.chosen, this.over, this.scale, this.move) : super(repaint: move);
  final ui.Image? image;
  final List<({List<Rect> lines, Color colour, bool fresh})> strokes;

  /// What can be tapped has a line under it.
  final List<Rect> links;
  final Color line;
  final List<Rect> chosen;
  final Color over;
  final double scale;
  final Animation<double> move;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, i = image, t = Curves.easeInOut.transform(move.value);
    canvas.drawRect(all, Paint()..color = Colors.white);
    if (i != null) canvas.drawImageRect(i, Offset.zero & Size(i.width.toDouble(), i.height.toDouble()), all, Paint()..filterQuality = FilterQuality.medium);
    canvas.scale(scale);
    // As ink does: the paper takes the colour and the words stay black.
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.colour
        ..blendMode = BlendMode.multiply;
      var ink = s.fresh ? s.lines.fold(0.0, (n, r) => n + r.width) * t : double.infinity;
      for (final r in s.lines) {
        if (ink <= 0) break;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left, r.top, min(r.width, ink), r.height), const Radius.circular(3)), paint);
        ink -= r.width;
      }
    }
    for (final r in links) {
      canvas.drawLine(r.bottomLeft, r.bottomRight, Paint()..color = line..strokeWidth = .9);
    }
    for (final r in chosen) {
      canvas.drawRect(r, Paint()..color = over);
    }
  }

  @override
  bool shouldRepaint(_Paper old) => old.image != image || !listEquals(old.chosen, chosen) || !listEquals(old.links, links) || old.scale != scale || old.strokes.length != strokes.length || Iterable<int>.generate(strokes.length).any((i) => old.strokes[i].colour != strokes[i].colour || !listEquals(old.strokes[i].lines, strokes[i].lines));
}
