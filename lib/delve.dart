import 'dart:async';

import 'package:flutter/foundation.dart';

import 'jw/place.dart';
import 'reader/hands.dart';
import 'reader/seek.dart';
import 'reader/shelf.dart';

/// Ten years of a magazine, or the books: what can be looked into at once.
typedef Seam = ({String name, List<String> all});

/// Gets the words of publications ready to be searched, as many as are asked
/// for and a little at a time (reader/hands.dart). It goes on while something
/// else is read, by itself after a lost connection, and the next time Ark opens.
class Delve extends ChangeNotifier {
  Delve(this.shelf, {this.keep, this.waits = const Duration(seconds: 20)});
  final Shelf shelf;

  /// Remembers what was asked for, by name, till it's here.
  final void Function(List<String> names)? keep;

  /// How long after the first lost connection it's tried again.
  final Duration waits;
  final _refused = <String, int>{};
  final _queue = <String>[], _asked = <String>{}, _seams = <String, Seam>{};

  /// What's here. Null until it was looked up.
  Set<String>? here;
  int all = 0, done = 0;
  String wrong = '';
  bool _gone = false;
  int _workers = 0, _misses = 0;
  Timer? _again;
  bool get busy => _queue.isNotEmpty || _workers > 0;

  static List<Seam> seams(DateTime now) => [
        for (final (s, name) in const [('w', 'The Watchtower'), ('g', 'Awake!')])
          for (var from = now.year ~/ 10 * 10; from >= (s == 'w' ? 1950 : 1970); from -= 10)
            (name: '$name ${from}s', all: {for (var y = from + 9; y >= from; y--) if (y <= now.year) for (final t in [s, if (s == 'w') 'wp']) for (final k in issuesIn(t, y, now)) catalogued(k)}.toList()),
        (name: 'Meeting Workbook', all: [for (var y = now.year; y > 2015; y--) for (final k in issuesIn('mwb', y, now)) catalogued(k)]),
        (name: 'Books and brochures', all: [for (final p in publications.values) if (p.text && p.sort != Sort.bible && p.symbol != 'it' && !Asked.inIssues(p.symbol)) '${p.symbol}|0']),
      ];

  int left(Seam s) => here == null ? s.all.length : s.all.where((k) => !here!.contains(k)).length;
  bool going(Seam s) => s.all.any(_asked.contains);

  Future<void> see() async {
    final now = await shelf.lookedIntoAll();
    if (_gone) return;
    here = now;
    notifyListeners();
  }

  Future<void> start(Seam s) async {
    if (here == null) await see();
    if (_gone) return;
    final more = [for (final k in s.all) if (!here!.contains(k) && _asked.add(k)) k];
    if (!busy) all = done = 0;
    _queue.addAll(more);
    all += more.length;
    if (more.isNotEmpty && _seams[s.name] == null) {
      _seams[s.name] = s;
      _remember();
    }
    back();
    if (!_gone) notifyListeners();
  }

  /// What wasn't finished when Ark was closed.
  Future<void> resume(Iterable<String> names, {DateTime? now}) async {
    final all = names.toSet();
    if (all.isEmpty) return;
    for (final s in seams(now ?? DateTime.now())) {
      if (all.contains(s.name)) await start(s);
    }
  }

  void _remember() => keep?.call([..._seams.keys]);

  /// Goes on at once: it was asked for, or there may be a connection again.
  void back() {
    _again?.cancel();
    _again = null;
    wrong = '';
    while (_workers < Hands.few && _workers < _queue.length) {
      unawaited(_work());
    }
  }

  void stop() {
    _again?.cancel();
    _again = null;
    wrong = '';
    _misses = 0;
    _asked.removeAll(_queue);
    _queue.clear();
    _seams.clear();
    _refused.clear();
    _remember();
    if (!_gone) notifyListeners();
  }

  Future<void> _work() async {
    _workers++;
    while (_queue.isNotEmpty && !_gone && _again == null) {
      final k = _queue.removeAt(0);
      try {
        await shelf.lookInto(k);
        here!.add(k);
        _misses = 0;
      } on NotOffered {
        // The newest may still come.
        if ((int.tryParse(k.split('|').last) ?? 0) ~/ 10000 < DateTime.now().year) await shelf.nothingIn(k).onError((_, _) {});
        here!.add(k);
      } on ShelfError catch (e) {
        // No connection: the rest would fail as well. It's asked less and less,
        // and goes on by itself. One that jw.org won't give is left in the end.
        final again = e is NoLine || e is NoRoom || e is NotNow && (_refused[k] = (_refused[k] ?? 0) + 1) < 4;
        if (again && !_gone && _seams.isNotEmpty) {
          _queue.add(k);
          _pause(e);
          break;
        }
      } catch (_) {} // one that can't be read: another time
      _asked.remove(k);
      done++;
      if (!_gone) notifyListeners();
    }
    _workers--;
    if (_gone) return;
    if (!busy && _seams.isNotEmpty) {
      _seams.clear();
      _refused.clear();
      _remember();
    }
    notifyListeners();
  }

  void _pause(ShelfError e) {
    if (_again != null) return;
    wrong = e is NoRoom ? '${e.message} It goes on once there is.' : e is NoLine ? 'No connection to jw.org. It goes on by itself once there is one.' : '${e.message.replaceFirst(' Try again in a moment.', '')} It goes on by itself.';
    _again = Timer(waits * (1 << _misses.clamp(0, 6)), () {
      back();
      if (!_gone) notifyListeners();
    });
    _misses++;
  }

  @override
  void dispose() {
    _gone = true;
    _again?.cancel();
    _queue.clear();
    super.dispose();
  }
}
