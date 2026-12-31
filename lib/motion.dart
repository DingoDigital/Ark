import 'package:flutter/material.dart';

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
  void _turn(bool down) {
    if (still(context)) return;
    final c = _c;
    if (c != null) return down ? c.forward().ignore() : c.reverse().ignore();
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
      child: ScaleTransition(scale: c == null ? const AlwaysStoppedAnimation(1) : c.drive(Tween(begin: 1.0, end: widget.to).chain(CurveTween(curve: Curves.easeOut))), child: widget.child),
    );
  }
}

/// A window in the middle: it comes forward out of the page, and goes back
/// into it.
/// [under]: only over the page, so Ark's floating boxes still come on top.
Future<T?> pop<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true, bool under = false}) {
  final dark = Theme.of(context).brightness == Brightness.dark, look = Theme.of(context);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: !under,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: dark ? .55 : .3),
    transitionDuration: takes(context, 230),
    pageBuilder: (context, _, _) => Theme(data: look, child: SafeArea(child: Builder(builder: builder))),
    transitionBuilder: (context, a, _, child) {
      final eased = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(opacity: eased, child: ScaleTransition(scale: Tween(begin: .93, end: 1.0).animate(eased), child: child));
    },
  );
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
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: card,
    barrierColor: Colors.black.withValues(alpha: .3),
    constraints: BoxConstraints(maxHeight: size.height * tall),
    shape: const RoundedSuperellipseBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    clipBehavior: Clip.antiAlias,
    sheetAnimationStyle: AnimationStyle(duration: takes(context, 300), reverseDuration: takes(context, 220), curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic),
    // Clear of the keyboard, and of the buttons to find one's way at the foot.
    builder: (context) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom), child: SafeArea(top: false, child: _clear(context, builder))),
  );
}

/// A page that grows out of what it was opened from, and goes back into it.
/// It has its full size from the start, so no word in it moves to another line.
class Grow extends PageRouteBuilder<void> {
  Grow(Widget page, Rect from, BuildContext nav)
      : super(
          transitionDuration: takes(nav, 340),
          reverseTransitionDuration: takes(nav, 280),
          pageBuilder: (_, _, _) => page,
          transitionsBuilder: (context, a, _, child) {
            final box = nav.findRenderObject(), at = box is RenderBox && box.hasSize ? from.shift(-box.localToGlobal(Offset.zero)) : from;
            return _Growing(CurvedAnimation(parent: a, curve: Curves.easeInOutCubic), at, child);
          },
        );

  /// Where the next one comes from, on the screen. Said just before it opens.
  static Rect? from;
  static void leave(BuildContext context) => from = switch (context.findRenderObject()) { final RenderBox b when b.hasSize => b.localToGlobal(Offset.zero) & b.size, _ => null };
}

class _Growing extends AnimatedWidget {
  const _Growing(Animation<double> a, this.from, this.child) : super(listenable: a);
  final Rect from;
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final v = (listenable as Animation<double>).value, all = Offset.zero & box.biggest, now = Rect.lerp(from, all, v)!;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fromRect(
            rect: now,
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22 * (1 - v)), boxShadow: v == 1 ? null : [BoxShadow(color: Colors.black.withValues(alpha: .22 * (1 - v)), blurRadius: 30)]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22 * (1 - v)),
                child: OverflowBox(alignment: Alignment.topCenter, minWidth: all.width, maxWidth: all.width, minHeight: all.height, maxHeight: all.height, child: child),
              ),
            ),
          ),
        ]);
      });
}
