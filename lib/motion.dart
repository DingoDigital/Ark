import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'steady.dart';

/// Whether things should stand still: the device's own setting, or Ark's.
bool still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Comes in once, when it's first shown: unfolds, or only fades and grows.
class Arrive extends StatefulWidget {
  const Arrive({super.key, required this.child, this.unfold = false, this.from = Alignment.center});
  final Widget child;
  final bool unfold;
  final Alignment from;
  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.unfold ? 240 : 170));
  late final _in = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    still(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _in.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _in,
        child: widget.unfold ? SizeTransition(sizeFactor: _in, alignment: Alignment.topCenter, child: widget.child) : ScaleTransition(scale: Tween(begin: .86, end: 1.0).animate(_in), alignment: widget.from, child: widget.child),
      );
}

/// A study view whose mouse wheel glides instead of jumping, line by line.
/// Fingers, touchpads and the scroll bar already move smoothly.
class Glide extends StatefulWidget {
  const Glide({super.key, required this.builder});
  final Widget Function(ScrollController scroll) builder;
  @override
  State<Glide> createState() => _GlideState();
}

class _GlideState extends State<Glide> {
  final _scroll = GlideController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_scroll);
}

class GlideController extends ScrollController {
  GlideController({super.keepScrollOffset});
  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) => _Gliding(physics: physics, context: context, initialPixels: initialScrollOffset, keepScrollOffset: keepScrollOffset, oldPosition: oldPosition, debugLabel: debugLabel);
}

class _Gliding extends ScrollPositionWithSingleContext {
  _Gliding({required super.physics, required super.context, super.initialPixels, super.keepScrollOffset, super.oldPosition, super.debugLabel});
  double? _aim;

  @override
  void pointerScroll(double delta) {
    final c = context.notificationContext;
    if (delta == 0 || c == null || still(c)) return super.pointerScroll(delta);
    final to = ((_aim ?? pixels) + delta).clamp(minScrollExtent, maxScrollExtent);
    if (to == pixels) return;
    _aim = to;
    animateTo(to, duration: const Duration(milliseconds: 170), curve: Curves.easeOutCubic).whenComplete(() => _aim == to ? _aim = null : null);
  }

  @override
  void applyUserOffset(double delta) {
    _aim = null;
    super.applyUserOffset(delta);
  }
}

/// How long something takes, or no time at all where things should stand still.
Duration takes(BuildContext context, int ms) => Duration(milliseconds: still(context) ? 0 : ms);

/// The same for an [AnimatedSize], which trips over itself when it has no time
/// at all.
Duration grows(BuildContext context, int ms) => Duration(milliseconds: still(context) ? 1 : ms);

/// One thing in the place of another: the new one fades in and grows a little.
/// Told apart by their keys.
class Swap extends StatelessWidget {
  const Swap({super.key, required this.child, this.ms = 200, this.from = .8, this.align = Alignment.center});
  final Widget child;
  final int ms;
  final double from;
  final Alignment align;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: takes(context, ms),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (now, before) => Stack(alignment: align, children: [...before, ?now]),
        transitionBuilder: (child, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: from, end: 1.0).animate(a), child: child)),
        child: child,
      );
}

/// The same for things of different sizes: what's around it glides along, from
/// the size of the one to that of the other. What leaves only fades where it is.
class Morph extends StatelessWidget {
  const Morph({super.key, required this.child, this.ms = 240, this.from = .96, this.align = Alignment.centerLeft});
  final Widget child;
  final int ms;
  final double from;
  final Alignment align;
  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: grows(context, ms),
        curve: Curves.easeInOutCubic,
        alignment: align,
        child: AnimatedSwitcher(
          duration: takes(context, ms),
          switchInCurve: const Interval(.25, 1, curve: Curves.easeOutCubic),
          switchOutCurve: const Interval(.5, 1, curve: Curves.easeIn),
          layoutBuilder: (now, before) => Stack(alignment: align, children: [for (final b in before) Positioned.fill(key: ValueKey((b.key, 'gone')), child: IgnorePointer(child: b)), ?now]),
          transitionBuilder: (child, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: from, end: 1.0).animate(a), alignment: align, child: child)),
          child: child,
        ),
      );
}

/// Gives a little under the finger, like a key. Nothing runs while it isn't
/// touched.
class Give extends StatefulWidget {
  const Give({super.key, required this.child, this.to = .975});
  final Widget child;
  final double to;
  @override
  State<Give> createState() => _GiveState();
}

class _GiveState extends State<Give> with SingleTickerProviderStateMixin {
  AnimationController? _c;
  double _to = 1;
  void _turn(bool down) {
    if (still(context)) return;
    // Something tall gives way by as much as a button does, not by a share of
    // its height: a long note would move by half a line and more.
    if (down) _to = max(widget.to, 1 - 10 / max(1, context.size?.longestSide ?? 1));
    final c = _c;
    if (c != null) {
      if (down) setState(() {});
      return down ? c.forward().ignore() : c.reverse().ignore();
    }
    if (!down) return;
    // Made at the first touch: a long list has none of them until then.
    setState(() => _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 90), reverseDuration: const Duration(milliseconds: 220)));
    _c!.forward().ignore();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Listener(
      onPointerDown: (_) => _turn(true),
      onPointerUp: (_) => _turn(false),
      onPointerCancel: (_) => _turn(false),
      // The same shape of tree either way, so what's inside keeps its state.
      child: ScaleTransition(scale: c == null ? const AlwaysStoppedAnimation(1) : c.drive(Tween(begin: 1.0, end: _to).chain(CurveTween(curve: Curves.easeOut))), child: widget.child),
    );
  }
}

/// A tap beside a window closes it at once. By itself Flutter takes that for
/// the back button, which in a window with steps goes back only one.
mixin _Shuts<T> on ModalRoute<T> {
  @override
  Widget buildModalBarrier() {
    final b = super.buildModalBarrier();
    if (b is! AnimatedModalBarrier) return b;
    return AnimatedModalBarrier(
      color: b.color,
      dismissible: b.dismissible,
      semanticsLabel: b.semanticsLabel,
      barrierSemanticsDismissible: b.barrierSemanticsDismissible,
      clipDetailsNotifier: b.clipDetailsNotifier,
      semanticsOnTapHint: b.semanticsOnTapHint,
      onDismiss: () => isCurrent ? navigator?.pop() : null,
    );
  }
}

class _Window<T> = RawDialogRoute<T> with _Shuts<T>;
class _Lifted<T> = ModalBottomSheetRoute<T> with _Shuts<T>;

/// A window in the middle: it comes forward out of the page, and goes back
/// into it.
/// [under]: only over the page, so Ark's floating boxes still come on top.
Future<T?> pop<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true, bool under = false}) {
  final dark = Theme.of(context).brightness == Brightness.dark, look = Theme.of(context);
  return Navigator.of(context, rootNavigator: !under).push<T>(_Window(
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: dark ? .55 : .3),
    transitionDuration: takes(context, 230),
    pageBuilder: (context, _, _) => Theme(data: look, child: SafeArea(child: Builder(builder: builder))),
    transitionBuilder: (context, a, _, child) {
      final eased = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(opacity: eased, child: ScaleTransition(scale: Tween(begin: .93, end: 1.0).animate(eased), child: child));
    },
  ));
}

/// The keyboard's room is made already, so nothing inside makes it again.
Widget _clear(BuildContext context, WidgetBuilder builder) => MediaQuery.removeViewInsets(context: context, removeBottom: true, child: Builder(builder: builder));

/// A sheet from the bottom on a phone, with a handle to pull it down by. On a
/// wide window the same in the middle.
Future<T?> lift<T>({required BuildContext context, required WidgetBuilder builder, double width = 520, double tall = .9}) {
  final size = MediaQuery.sizeOf(context), look = Theme.of(context), card = look.colorScheme.surface;
  if (size.width >= 720) {
    return pop<T>(
      context: context,
      builder: (context) => Center(
        child: Padding(
          // Clear of the keyboard as well, on a tablet.
          padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: Material(color: card, elevation: 18, shadowColor: Colors.black.withValues(alpha: .4), shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(30)), clipBehavior: Clip.antiAlias, child: Padding(padding: const EdgeInsets.only(top: 10), child: _clear(context, builder))),
          ),
        ),
      ),
    );
  }
  final nav = Navigator.of(context, rootNavigator: true), said = MaterialLocalizations.of(context);
  return nav.push<T>(_Lifted(
    capturedThemes: InheritedTheme.capture(from: context, to: nav.context),
    barrierLabel: said.scrimLabel,
    barrierOnTapHint: said.scrimOnTapHint(said.bottomSheetLabel),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: card,
    modalBarrierColor: Colors.black.withValues(alpha: .3),
    constraints: BoxConstraints(maxHeight: size.height * tall),
    shape: const RoundedSuperellipseBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: AnimationStyle(duration: takes(context, 300), reverseDuration: takes(context, 220), curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic),
    // Clear of the keyboard, and of the buttons to find one's way at the foot.
    builder: (context) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom), child: SafeArea(top: false, child: _clear(context, builder))),
  ));
}

/// A page that grows out of what it was opened from, and goes back into it.
/// It has its full size from the start, so no word in it moves to another line.
class Grow extends PageRouteBuilder<void> with Lone<void> {
  Grow(Widget page, Rect from, BuildContext nav)
      : super(
          transitionDuration: takes(nav, 340),
          reverseTransitionDuration: takes(nav, 280),
          pageBuilder: (_, _, _) => page,
          transitionsBuilder: (context, a, _, child) {
            final box = nav.findRenderObject(), at = box is RenderBox && box.hasSize ? from.shift(-box.localToGlobal(Offset.zero)) : from;
            return _Growing(a, at, child);
          },
        );

  /// Where the next one comes from, on the screen. Said just before it opens.
  static Rect? from;
  static void leave(BuildContext context) => from = switch (context.findRenderObject()) { final RenderBox b when b.hasSize => b.localToGlobal(Offset.zero) & b.size, _ => null };
}

class _Growing extends StatefulWidget {
  const _Growing(this.a, this.from, this.child);
  final Animation<double> a;
  final Rect from;
  final Widget child;
  @override
  State<_Growing> createState() => _GrowingState();
}

class _GrowingState extends State<_Growing> {
  late final _size = CurvedAnimation(parent: widget.a, curve: Curves.easeInOutCubic);
  // What's under it shows through at first, so one becomes the other.
  late final _seen = CurvedAnimation(parent: widget.a, curve: const Interval(0, .4, curve: Curves.easeOut));
  @override
  void dispose() {
    _size.dispose();
    _seen.dispose();
    super.dispose();
  }

  // Laid out and drawn once; from then on only the window on it opens.
  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _seen,
        child: Opening(at: _size, from: widget.from, child: RepaintBoundary(child: widget.child)),
      );
}

/// Shows its child through a window that goes from [from] to all of it. The
/// child has its full size all along, and moves along with the window's top.
class Opening extends SingleChildRenderObjectWidget {
  const Opening({super.key, required this.at, required this.from, super.child});
  final Animation<double> at;
  final Rect from;
  @override
  RenderOpening createRenderObject(BuildContext context) => RenderOpening(at, from);
  @override
  void updateRenderObject(BuildContext context, RenderOpening renderObject) => renderObject
    ..at = at
    ..from = from;
}

class RenderOpening extends RenderProxyBox {
  RenderOpening(this._at, this.from);
  Rect from;
  Animation<double> _at;
  set at(Animation<double> a) {
    if (a == _at) return;
    if (attached) _at.removeListener(markNeedsPaint);
    _at = a;
    if (attached) _at.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _at.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _at.removeListener(markNeedsPaint);
    super.detach();
  }

  Rect get _now => Rect.lerp(from, Offset.zero & size, _at.value)!;

  /// The words begin where the note's did. On a wide window they stand in the
  /// middle of the page, so there that's what keeps its place.
  Offset _shift(Rect now) => Offset(size.width < 900 ? now.left : now.center.dx - size.width / 2, now.top);
  final _clip = LayerHandle<ClipRRectLayer>();

  @override
  void paint(PaintingContext context, Offset offset) {
    final v = _at.value;
    if (v == 1) {
      _clip.layer = null;
      return super.paint(context, offset);
    }
    final now = _now, round = RRect.fromRectAndRadius(now, Radius.circular(22 * (1 - v)));
    // A few thin rings instead of a blur: that's dear on an older screen.
    for (var i = 3; i > 0; i--) {
      context.canvas.drawRRect(round.shift(offset).inflate(i * 3), Paint()..color = Colors.black.withValues(alpha: .035 * (1 - v)));
    }
    _clip.layer = context.pushClipRRect(needsCompositing, offset, now, round, (context, o) => context.paintChild(child!, o + _shift(now)), oldLayer: _clip.layer);
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final s = _shift(_now);
    transform.translateByDouble(s.dx, s.dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(offset: _shift(_now), position: position, hitTest: (r, p) => child!.hitTest(r, position: p));

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}

/// A round box to tick: the circle fills from the middle and the tick is
/// written in it. At rest it's only a sign, so a long list costs nothing.
class Tick extends StatefulWidget {
  const Tick(this.on, {super.key, required this.id, required this.size, required this.colour, this.empty, this.label});
  final bool on;

  /// What it's the tick of.
  final Object? id;
  final double size;
  final Color colour;

  /// The circle's colour while there's nothing in it.
  final Color? empty;
  final String? label;

  /// Does [f] for a finger. The tick is drawn at once: keeping it can take a
  /// while. What's ticked is often drawn by another one of these then, which
  /// knows by its [id] that it was this one, and goes on where that was.
  static void by(VoidCallback f, Object? id) {
    _tapped = (id, DateTime.now());
    for (final s in [..._all]) {
      if (s.widget.id == id) s._tap();
    }
    f();
  }

  static (Object?, DateTime)? _tapped;
  static final _all = <_TickState>{};

  @override
  State<Tick> createState() => _TickState();
}

class _TickState extends State<Tick> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  /// What it was tapped to, until that's kept. If it never is, the tick goes again.
  bool? _to;
  Timer? _never;
  bool get _on => _to ?? widget.on;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_seen) {
      Tick._all.add(this);
      _look();
    }
    _seen = true;
  }

  void _tap() {
    setState(() => _to = !_on);
    _never?.cancel();
    _never = Timer(const Duration(seconds: 4), () => mounted ? setState(() => _to = null) : null);
    _play();
  }

  bool _seen = false;
  void _look() {
    final at = Tick._tapped, since = at == null ? 0 : DateTime.now().difference(at.$2).inMilliseconds;
    if (at == null || at.$1 != widget.id || since > 300) return;
    Tick._tapped = null;
    _play(since / (widget.on ? 340 : 180));
  }

  @override
  void didUpdateWidget(Tick old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) {
      if (old.on == widget.on) return;
      final drawn = _to == widget.on;
      _never?.cancel();
      _to = null;
      if (!drawn) _look();
      return;
    }
    _never?.cancel();
    _to = null;
    _c?.value = widget.on ? 1 : 0;
    _look();
  }

  void _play([double by = 0]) {
    if (by >= 1 || still(context)) return;
    final c = _c ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 340), reverseDuration: const Duration(milliseconds: 180))..addStatusListener((s) => s.isAnimating || !mounted ? null : setState(() {}));
    (_on ? c.forward(from: by) : c.reverse(from: 1 - by)).ignore();
  }

  @override
  void dispose() {
    Tick._all.remove(this);
    _never?.cancel();
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c, w = widget;
    if (c == null || !c.isAnimating) return Icon(_on ? Icons.check_circle_rounded : Icons.circle_outlined, size: w.size, color: _on ? w.colour : w.empty ?? w.colour, semanticLabel: w.label);
    return Semantics(label: w.label, child: RepaintBoundary(child: CustomPaint(size: Size.square(w.size), painter: _Ticked(c, w.colour, w.empty ?? w.colour))));
  }
}

/// The same shapes as the two signs, in between.
class _Ticked extends CustomPainter {
  _Ticked(this.t, this.colour, this.empty) : super(repaint: t);
  final Animation<double> t;
  final Color colour, empty;
  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 24, mid = size.center(Offset.zero), full = Curves.easeOut.transform((t.value / .5).clamp(0, 1)), pen = Curves.easeInOut.transform(((t.value - .35) / .65).clamp(0, 1));
    canvas.drawCircle(mid, 9 * u, Paint()..color = Color.lerp(empty, colour, full)!..style = PaintingStyle.stroke..strokeWidth = 2 * u);
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawCircle(mid, 10 * u * full, Paint()..color = colour);
    final tick = Path()..moveTo(6.5 * u, 12.5 * u)..lineTo(10 * u, 15.9 * u)..lineTo(17.5 * u, 8.5 * u);
    for (final m in tick.computeMetrics()) {
      if (pen > 0) canvas.drawPath(m.extractPath(0, m.length * pen), Paint()..blendMode = BlendMode.clear..style = PaintingStyle.stroke..strokeWidth = 2 * u..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Ticked old) => old.t != t || old.colour != colour || old.empty != empty;
}

/// A bookmark: put in, the ribbon drops into the page from above and settles.
/// Taken off, it's pulled out again.
class Drop extends StatelessWidget {
  const Drop(this.on, {super.key});
  final bool on;
  @override
  Widget build(BuildContext context) => ClipRect(
        child: Stack(children: [
          const Icon(Icons.bookmark_border_rounded),
          TweenAnimationBuilder(
            tween: Tween(end: on ? 0.0 : -1.0),
            duration: takes(context, on ? 420 : 200),
            curve: on ? Curves.easeOutBack : Curves.easeIn,
            builder: (_, v, child) => v <= -1 ? const SizedBox.shrink() : FractionalTranslation(translation: Offset(0, min(v, 0) + max(v, 0)), child: child),
            child: const Icon(Icons.bookmark_rounded),
          ),
        ]),
      );
}
