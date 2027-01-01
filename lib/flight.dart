import 'dart:math';

import 'package:flutter/material.dart';

import 'bubble.dart';
import 'motion.dart';
import 'rich.dart' show Bubble;

/// A bubble that goes from a verse to the study beside it or over it: it's seen
/// flying there, and the one that's written there shows when it has landed.
final _flight = ValueNotifier<Bubble?>(null);
BuildContext? _goal;

/// Where a finger or the mouse last came down: that's where it takes off.
Offset? lastDown;

void fly(BuildContext context, Bubble b, BuildContext study) {
  final over = Overlay.maybeOf(context, rootOverlay: true), page = study.findRenderObject(), from = lastDown;
  if (from == null || still(context) || over == null || _flight.value != null || page is! RenderBox || !page.attached) return;
  _flight.value = b;
  _goal = null;
  late final OverlayEntry e;
  e = OverlayEntry(builder: (_) => _Flying(b, from, study, over.context, () {
        _flight.value = null;
        _goal = null;
        WidgetsBinding.instance.addPostFrameCallback((_) => e..remove()..dispose());
        WidgetsBinding.instance.ensureVisualUpdate();
      }));
  over.insert(e);
}

class _Flying extends StatefulWidget {
  const _Flying(this.b, this.from, this.study, this.over, this.onDone);
  final Bubble b;
  final Offset from;
  final BuildContext study, over;
  final VoidCallback onDone;
  @override
  State<_Flying> createState() => _FlyingState();
}

class _FlyingState extends State<_Flying> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 460))..forward().whenComplete(widget.onDone);
  Offset _to = Offset.zero;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static Rect? _place(BuildContext? c) {
    final box = c != null && c.mounted ? c.findRenderObject() : null;
    return box is RenderBox && box.attached && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
  }

  /// Where it lands: on its place in the words, or as near to that as the page shows.
  Offset _aim() {
    final page = _place(widget.study)?.deflate(30), at = _place(_goal);
    if (page == null || page.isEmpty) return _to;
    final c = at?.center ?? page.center;
    return _to = Offset(c.dx.clamp(page.left, page.right), c.dy.clamp(page.top, page.bottom));
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final t = Curves.easeInOutCubic.transform(_c.value), a = widget.from, z = _aim(), up = min(70.0, (z - a).distance * .25);
              // In a bow, and a little larger on its way.
              final at = Offset.lerp(a, z, t)! - Offset(0, up * sin(pi * t)), size = 1 + .12 * sin(pi * t);
              return CustomSingleChildLayout(
                delegate: _On((widget.over.findRenderObject()! as RenderBox).globalToLocal(at)),
                child: Opacity(opacity: (_c.value * 8).clamp(0, 1), child: Transform.scale(scale: size, child: child)),
              );
            },
            child: RepaintBoundary(child: Material(type: MaterialType.transparency, child: BubbleView(widget.b, size: 17, lifted: true))),
          ),
        ),
      );
}

class _On extends SingleChildLayoutDelegate {
  const _On(this.at);
  final Offset at;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: min(280, c.maxWidth));
  @override
  Offset getPositionForChild(Size size, Size child) => at - child.center(Offset.zero);
  @override
  bool shouldRelayout(_On old) => old.at != at;
}

/// Round a bubble in a study: not there yet while it's still on its way.
class Lands extends StatefulWidget {
  const Lands(this.b, {super.key, required this.child});
  final Bubble b;
  final Widget child;
  @override
  State<Lands> createState() => _LandsState();
}

class _LandsState extends State<Lands> {
  bool _waits = false;

  @override
  void initState() {
    super.initState();
    // The one in the air has this round it too.
    if (_flight.value == null || _flight.value!.op['bubble'] != widget.b.op['bubble'] || context.findAncestorWidgetOfExactType<_Flying>() != null) return;
    _waits = true;
    _goal = context;
    _flight.addListener(_landed);
  }

  void _landed() {
    if (_flight.value != null) return;
    _flight.removeListener(_landed);
    if (mounted) setState(() => _waits = false);
  }

  @override
  void dispose() {
    _flight.removeListener(_landed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(opacity: _waits ? 0 : 1, child: widget.child);
}
