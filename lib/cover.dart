import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'reader/shelf.dart';

/// Fetches covers two at a time: what's on the screen first, the latest asked
/// for before the others, and what's likely to be looked at next after those.
class Covers {
  Covers._(this.shelf);
  final Shelf shelf;
  static final _all = Expando<Covers>();
  static Covers on(Shelf s) => _all[s] ??= Covers._(s);

  final _kept = <String, Uint8List>{}, _bare = <String>{}, _now = <String>{};
  final _asked = <String, ({Completer<void> done, Set<Object> by})>{};
  final _seen = <String>[], _ahead = <String>[];
  int _busy = 0;
  int _early = 0;

  Uint8List? of(String publication) {
    final had = _kept.remove(publication);
    return had == null ? null : _kept[publication] = had; // looked at last, kept longest
  }

  /// jw.org has no picture of it.
  bool bare(String publication) => _bare.contains(publication);

  void forget(String publication) {
    _kept.remove(publication);
    _bare.remove(publication);
  }

  /// Done when it's here, or couldn't be had. [by]: who's showing it.
  Future<void> want(String publication, Object by) {
    final job = _asked[publication] ??= (done: Completer(), by: {});
    job.by.add(by);
    if (_now.contains(publication)) return job.done.future;
    _ahead.remove(publication);
    _seen
      ..remove(publication)
      ..add(publication);
    _next();
    return job.done.future;
  }

  /// Scrolled past before its turn: then it isn't fetched at all. Somebody who
  /// flies through fifty years of issues looks at very few of them.
  void leave(String publication, Object by) {
    final job = _asked[publication];
    if (job == null || !job.by.remove(by) || job.by.isNotEmpty || !_seen.remove(publication)) return;
    _asked.remove(publication)!.done.complete();
  }

  /// To have them before they're looked at.
  void ahead(Iterable<String> all) {
    for (final p in all) {
      if (_kept.containsKey(p) || _bare.contains(p) || _asked.containsKey(p)) continue;
      _asked[p] = (done: Completer(), by: {});
      _ahead.add(p);
    }
    _next();
  }

  Future<void> _one(String p) {
    _busy++;
    return _fetch(p).whenComplete(() {
      _busy--;
      _next();
    });
  }

  void _next() {
    while (_busy < 2 && _seen.isNotEmpty) {
      _one(_seen.removeLast()).ignore();
    }
    // What nobody looks at yet waits for its turn with everything else.
    while (_busy + _early < 2 && _early < _ahead.length) {
      _early++;
      shelf.hands.take(() async {
        _early--;
        if (_busy < 2 && _ahead.isNotEmpty) await _one(_ahead.removeAt(0));
      }).ignore();
    }
  }

  Future<void> _fetch(String p) async {
    final job = _asked[p]!;
    _now.add(p);
    try {
      final b = await shelf.front(p);
      _kept[p] = b;
      while (_kept.length > 240) {
        _kept.remove(_kept.keys.first);
      }
    } on NotOffered {
      _bare.add(p);
    } catch (_) {
      // No connection, say. What's only wanted for later waits for another time.
      for (final a in _ahead) {
        _asked.remove(a)?.done.complete();
      }
      _ahead.clear();
    }
    _asked.remove(p);
    _now.remove(p);
    job.done.complete();
  }
}

/// A publication's cover. Until it's here, and where jw.org has none, as for
/// older magazines, a plain one with its name.
class Cover extends StatefulWidget {
  const Cover({super.key, required this.shelf, required this.publication, this.width = 56});
  final Shelf shelf;
  final String publication;
  final double width;
  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> with SingleTickerProviderStateMixin {
  /// How far the picture has come up. It's painted in, not blended by a layer of
  /// its own: a whole page of covers would have one each.
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: _all.of(_key) == null ? 0 : 1);
  String get _key => widget.publication;
  Covers get _all => Covers.on(widget.shelf);
  Timer? _again;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    _get();
  }

  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    if (old.publication == _key) return;
    _all.leave(old.publication, this);
    _again?.cancel();
    _tries = 0;
    _in.value = _all.of(_key) == null ? 0 : 1;
    _get();
  }

  @override
  void dispose() {
    _again?.cancel();
    _all.leave(_key, this);
    _in.dispose();
    super.dispose();
  }

  Future<void> _get() async {
    final key = _key;
    if (_all.of(key) != null || _all.bare(key)) return;
    await _all.want(key, this);
    if (!mounted || key != _key) return;
    if (_all.of(key) != null) _in.animateTo(1, duration: takes(context, 180));
    setState(() {});
    // Without a connection it comes once there is one.
    if (_all.of(key) == null && !_all.bare(key) && _tries < 6) _again = Timer(Duration(seconds: 10 << _tries++), _get);
  }

  /// A picture that's as wide as it's high is shown whole.
  static bool _square(Uint8List b) {
    for (var i = 2; i + 9 < b.length && b[i] == 0xff;) {
      if (b[i + 1] >= 0xc0 && b[i + 1] <= 0xc3) return (b[i + 7] << 8 | b[i + 8]) > (b[i + 5] << 8 | b[i + 6]) * .95;
      i += 2 + (b[i + 2] << 8 | b[i + 3]);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), bytes = _all.of(_key), w = widget.width, h = w * 1.32;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: w,
        height: h,
        color: look.much,
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _in,
          builder: (context, picture) => Stack(children: [if (picture == null || !_in.isCompleted) _Plain(_key, w), ?picture]),
          child: bytes == null ? null : Image.memory(bytes, key: const ValueKey('cover'), opacity: _in, width: w, height: h, fit: _square(bytes) ? BoxFit.contain : BoxFit.cover, cacheWidth: (w * MediaQuery.devicePixelRatioOf(context)).round(), gaplessPlayback: true, excludeFromSemantics: true, errorBuilder: (_, _, _) => _Plain(_key, w)),
        ),
      ),
    );
  }
}

/// Its name on its own colour: until its picture is here, or for good.
class _Plain extends StatelessWidget {
  const _Plain(this.publication, this.width);
  final String publication;
  final double width;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), full = publicationName(publication), cut = publication.endsWith('|0') ? -1 : full.lastIndexOf(', ');
    final name = cut < 0 ? full : full.substring(0, cut), date = cut < 0 ? '' : full.substring(cut + 2);
    // Always the same one for the same publication.
    final dot = look.dot(1 + publication.split('|').first.codeUnits.fold(0, (n, c) => n * 31 + c & 0xffff) % 6);
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: width * 1.32,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(look.card, dot, .3)!, Color.lerp(look.card, dot, .55)!])),
          child: Padding(
            padding: EdgeInsets.all(width * .1),
            child: width < 80
            ? Icon(Icons.auto_stories_rounded, color: look.ink.withValues(alpha: .55), size: width * .4)
            : MediaQuery.withNoTextScaling(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(name, maxLines: 5, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: min(17, width * .135), height: 1.15, fontWeight: FontWeight.w700, color: look.ink))),
                  if (date.isNotEmpty) Text(date, maxLines: 2, style: TextStyle(fontSize: min(12, width * .1), height: 1.2, fontWeight: FontWeight.w600, color: look.ink.withValues(alpha: .75))),
                ]),
              ),
          ),
        ),
      ),
    );
  }
}
