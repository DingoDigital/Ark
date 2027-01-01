import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Builds with true once it's within a screen of being seen, and with false
/// again when it's further off: a page of two hundred pictures then only
/// holds the few around where it is. Its size must be the same either way.
class Near extends StatefulWidget {
  const Near({super.key, required this.builder});
  final Widget Function(BuildContext context, bool near) builder;
  @override
  State<Near> createState() => _NearState();
}

class _NearState extends State<Near> {
  final _pages = <ScrollPosition>[];
  final _looked = <double>[];
  var _near = false, _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _leave();
    // Each page it lies in: a table may scroll inside one that scrolls.
    for (var at = Scrollable.maybeOf(context); at != null; at = Scrollable.maybeOf(at.context)) {
      _pages.add(at.position..addListener(_moved));
      _looked.add(double.nan);
    }
    _ask();
  }

  // Writing above it moves it as well.
  @override
  void didUpdateWidget(Near old) {
    super.didUpdateWidget(old);
    _ask();
  }

  void _leave() {
    for (final p in _pages) {
      p.removeListener(_moved);
    }
    _pages.clear();
    _looked.clear();
  }

  // Only now and then while it scrolls.
  void _moved() {
    for (final (i, p) in _pages.indexed) {
      if (!p.hasPixels || !p.hasViewportDimension) continue;
      if (!((p.pixels - _looked[i]).abs() < p.viewportDimension / 4)) return _ask();
    }
  }

  void _ask() {
    if (_asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asked = false;
      if (!mounted) return;
      for (final (i, p) in _pages.indexed) {
        if (p.hasPixels) _looked[i] = p.pixels;
      }
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final tall = MediaQuery.sizeOf(context).height, top = box.localToGlobal(Offset.zero).dy, end = box.localToGlobal(Offset(0, box.size.height)).dy;
      final near = end > -tall && top < tall * 2;
      if (near == _near) return;
      // Flown past: not opened for that, but looked at again at the next frame.
      if (near && Scrollable.recommendDeferredLoadingForContext(context)) return _ask();
      setState(() => _near = near);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _near);
}

/// Pictures held for a moment, so going back and forth doesn't open them
/// anew: the last used stay, as many as [room] holds.
class Lately {
  Lately({this.room = 24 << 20});
  final int room;
  final _all = <String, (Future<Uint8List>, int)>{}; // keeps its order
  var _size = 0;

  /// How often one really had to be opened.
  int opens = 0;
  int get size => _size;

  Future<Uint8List> get(String id, Future<Uint8List> Function() open) {
    if (_all.remove(id) case final had?) {
      _all[id] = had; // used last
      return had.$1;
    }
    opens++;
    final coming = open();
    _all[id] = (coming, 0);
    coming.then((b) {
      if (!identical(_all[id]?.$1, coming)) return;
      _all[id] = (coming, b.length);
      _size += b.length;
      for (final k in _all.keys.toList()) {
        if (_size <= room) break;
        if (k != id) _size -= _all.remove(k)!.$2;
      }
    }, onError: (_) {
      if (identical(_all[id]?.$1, coming)) _all.remove(id);
    });
    return coming;
  }
}
