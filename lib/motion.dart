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
