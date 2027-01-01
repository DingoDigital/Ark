import 'dart:async';

import 'package:flutter/foundation.dart';

import 'jw/place.dart';
import 'reader/seek.dart';
import 'reader/shelf.dart';

/// Ten years of a magazine, or the books: what can be looked into at once.
typedef Seam = ({String name, List<String> all});

/// Gets the words of publications ready to be searched, two at a time: only
/// what was asked for, and it goes on while something else is read.
class Delve extends ChangeNotifier {
  Delve(this.shelf);
  final Shelf shelf;
  final _queue = <String>[], _asked = <String>{};

  /// What's here. Null until it was looked up.
  Set<String>? here;
  int all = 0, done = 0;
  String wrong = '';
  bool _gone = false;
  int _workers = 0;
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
    wrong = '';
    final more = [for (final k in s.all) if (!here!.contains(k) && _asked.add(k)) k];
    if (!busy) all = done = 0;
    _queue.addAll(more);
    all += more.length;
    while (_workers < 2 && _workers < _queue.length) {
      unawaited(_work());
    }
    if (!_gone) notifyListeners();
  }

  void stop([String why = '']) {
    wrong = why;
    _asked.removeAll(_queue);
    _queue.clear();
    if (!_gone) notifyListeners();
  }

  Future<void> _work() async {
    _workers++;
    while (_queue.isNotEmpty && !_gone) {
      final k = _queue.removeAt(0);
      try {
        await shelf.lookInto(k);
        here!.add(k);
      } on NotOffered {
        // The newest may still come.
        if ((int.tryParse(k.split('|').last) ?? 0) ~/ 10000 < DateTime.now().year) await shelf.nothingIn(k);
        here!.add(k);
      } on ShelfError catch (e) {
        // Most likely no connection: the rest would fail as well.
        _asked.remove(k);
        stop(e.message);
        break;
      } catch (_) {} // one that can't be read: another time
      _asked.remove(k);
      done++;
      if (!_gone) notifyListeners();
    }
    _workers--;
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _queue.clear();
    super.dispose();
  }
}
