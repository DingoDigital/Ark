import 'package:flutter/material.dart';

import 'look.dart';
import 'motion.dart';
import 'rich.dart';
import 'talk.dart';

/// How deep a point's heading is; what has none counts as the deepest.
int _deep(Point p) => p.rich.lines.first.block['header'] as int? ?? 7;

/// How many of [all] go along with the one at [i]: itself, and what stands under
/// it with smaller headings.
int pointsWith(List<Point> all, int i) {
  final own = _deep(all[i]);
  var n = 1;
  while (i + n < all.length && all[i].name.isNotEmpty && own < 7 && _deep(all[i + n]) > own) {
    n++;
  }
  return n;
}

/// [all] with the one at [from], and what's under it, standing before the one
/// that's at [to] now. Null if that changes nothing.
List<Point>? movedPoint(List<Point> all, int from, int to) {
  final n = pointsWith(all, from);
  // What's said before the first heading stays there.
  if (all.first.name.isEmpty && (to == 0 || from == 0) || to >= from && to <= from + n) return null;
  final some = all.sublist(from, from + n), rest = [...all]..removeRange(from, from + n);
  return rest..insertAll(to > from ? to - n : to, some);
}

Rich joined(List<Point> all) => Rich(all.isEmpty ? [RichLine([], const {})] : [for (final p in all) ...p.rich.lines]);

/// The points of a study or talk: dragged to another place, taken out, or gone
/// to. [put] hears every change at once; [go] the one that was tapped.
Future<void> showPoints(BuildContext context, {required Rich Function() now, required void Function(Rich r) put, required void Function(Point p, int nth) go, Map<String, Object?> own = const {}}) => lift<void>(
      context: context,
      builder: (context) => _Points(now: now, put: put, go: go, own: own),
    );

class _Points extends StatefulWidget {
  const _Points({required this.now, required this.put, required this.go, required this.own});
  final Rich Function() now;
  final void Function(Rich r) put;
  final void Function(Point p, int nth) go;

  /// The times that were set in the talk.
  final Map<String, Object?> own;
  @override
  State<_Points> createState() => _PointsState();
}

class _PointsState extends State<_Points> {
  late List<Point> _all;
  late String _from;
  final _before = <Rich>[];

  @override
  void initState() {
    super.initState();
    final now = widget.now();
    _all = pointsOf(now);
    _from = now.kept;
  }

  /// Words came in from another device meanwhile: they're never written over.
  bool _same() {
    final now = widget.now();
    if (now.kept == _from) return true;
    setState(() {
      _from = now.kept;
      _all = pointsOf(now);
      _before.clear();
      _said = true;
    });
    return false;
  }

  bool _said = false;

  void _set(List<Point> to) {
    if (!_same()) return;
    _said = false;
    _before.add(widget.now());
    widget.put(joined(to));
    _from = widget.now().kept;
    setState(() => _all = to);
  }

  void _back() {
    if (!_same()) return;
    final r = _before.removeLast();
    widget.put(r);
    _from = widget.now().kept;
    setState(() => _all = pointsOf(r));
  }

  static String _time(double minutes) => '${minutes.floor()}:${'${(minutes * 60).round() % 60}'.padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), long = timed(_all, widget.own), all = long.fold(0.0, (n, p) => n + (p.minutes ?? 0));
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 10, 4),
          child: Row(children: [
            Expanded(child: Text(all > 0 ? 'Together ${_time(all)}' : 'Its points', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink))),
            TextButton(onPressed: _before.isEmpty ? null : _back, child: const Text('Undo')),
          ]),
        ),
        if (_said) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('This study just changed on another device. These are its points now.', style: TextStyle(fontSize: 14.5, height: 1.35, color: look.quiet))),
        Flexible(
          child: ReorderableListView(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            proxyDecorator: (child, _, _) => Material(color: look.some, elevation: 6, shape: Look.bend(18), child: child),
            onReorderItem: (from, to) {
              if (movedPoint(_all, from, to > from ? to + 1 : to) case final now?) _set(now);
            },
            children: [
              for (final (i, p) in _all.indexed)
                Padding(
                  key: ObjectKey(p),
                  padding: EdgeInsets.only(left: _deep(p) == 7 ? 0 : (_deep(p) - 1) * 14.0),
                  child: Row(children: [
                    if (p.name.isEmpty)
                      const SizedBox(width: 48)
                    else
                      ReorderableDragStartListener(index: i, child: MouseRegion(cursor: SystemMouseCursors.grab, child: Semantics(label: 'Drag ${p.name}', child: SizedBox(width: 48, height: 52, child: Icon(Icons.drag_indicator_rounded, color: look.quiet))))),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.pop(context);
                          widget.go(p, _all.take(i).where((x) => x.name == p.name).length);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            Expanded(child: Text(p.name.isEmpty ? 'The start' : p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, color: look.ink))),
                            if (long[i].minutes case final m?) Padding(padding: const EdgeInsets.only(left: 10), child: Text(_time(m), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()]))),
                          ]),
                        ),
                      ),
                    ),
                    IconButton(tooltip: 'Take out ${p.name.isEmpty ? 'the start' : p.name}', icon: Icon(Icons.close_rounded, size: 21, color: look.quiet), onPressed: () => _set([..._all]..removeRange(i, i + pointsWith(_all, i)))),
                  ]),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}
