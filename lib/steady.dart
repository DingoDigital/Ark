import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'backing.dart';

/// Keeps what can't be seen, or is about to be covered, as it was laid out.
///
/// When a page takes the window to itself, or the keyboard comes up, the room
/// changes for every page there is, also for those behind it and in the other
/// tabs. A long chapter then found all its lines anew, frame after frame, and
/// that's what stuttered on an older tablet.

/// Around a tab's pages: whether one of them has the window to itself, and
/// what Ark's own bar takes away otherwise.
class Room extends InheritedWidget {
  const Room({super.key, required this.alone, required this.bar, required super.child});
  final bool alone;
  final EdgeInsets bar;
  @override
  bool updateShouldNotify(Room old) => old.alone != alone || old.bar != bar;
}

/// A page that can have the window to itself.
mixin Lone<T> on PageRoute<T> {}

class LonePage extends MaterialPageRoute<void> with Lone<void> {
  LonePage({required super.builder});
}

/// Around every page (look.dart): it keeps its size while another has the
/// window, or while it had the window itself and Ark's bar is back.
class Under extends StatefulWidget {
  const Under({super.key, required this.route, required this.child});
  final PageRoute<Object?> route;
  final Widget child;
  @override
  State<Under> createState() => _UnderState();
}

class _UnderState extends State<Under> {
  // One opened from a lone page in the ordinary way has its room too.
  bool? _lone;
  late final _guard = SwipeGuard(widget.route);
  @override
  void initState() {
    super.initState();
    widget.route.registerPopEntry(_guard);
  }

  @override
  void dispose() {
    widget.route.unregisterPopEntry(_guard);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = context.dependOnInheritedWidgetOfExactType<Room>(), lone = _lone ??= widget.route is Lone || (room?.alone ?? false);
    return Steady(hold: room != null && room.alone != lone, shift: room == null ? Offset.zero : lone ? -room.bar.topLeft : room.bar.topLeft, child: widget.child);
  }
}

class Steady extends StatefulWidget {
  const Steady({super.key, required this.hold, this.shift = Offset.zero, required this.child});

  /// Stay as you were.
  final bool hold;

  /// Where that is now, seen from where it's asked for.
  final Offset shift;
  final Widget child;
  @override
  State<Steady> createState() => _SteadyState();
}

class _SteadyState extends State<Steady> {
  MediaQueryData? _was;

  /// Laid out again meanwhile, in the room of what's over it.
  bool _moved = false;
  @override
  Widget build(BuildContext context) {
    final now = MediaQuery.of(context), was = _was;
    // Turned, or the window made larger: then the old size says nothing.
    final same = was != null && was.size == now.size && was.textScaler == now.textScaler && was.platformBrightness == now.platformBrightness;
    _moved = widget.hold && (_moved || !same);
    final hold = widget.hold && same && (!_moved || widget.shift == Offset.zero);
    if (!hold) _was = now;
    return MediaQuery(data: _was!, child: _Hold(hold: hold, shift: hold ? widget.shift : Offset.zero, child: widget.child));
  }
}

class _Hold extends SingleChildRenderObjectWidget {
  const _Hold({required this.hold, required this.shift, super.child});
  final bool hold;
  final Offset shift;
  @override
  RenderHold createRenderObject(BuildContext context) => RenderHold(hold, shift);
  @override
  void updateRenderObject(BuildContext context, RenderHold renderObject) => renderObject.take(hold, shift);
}

class RenderHold extends RenderShiftedBox {
  RenderHold(this.hold, this.shift) : super(null);
  bool hold;
  Offset shift;
  BoxConstraints? _was;

  void take(bool h, Offset s) {
    if (h == hold && s == shift) return;
    hold = h;
    shift = s;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    final c = hold ? _was ?? constraints : _was = constraints;
    child?.layout(c);
    if (child?.parentData case final BoxParentData d) d.offset = hold ? shift : Offset.zero;
  }
}
