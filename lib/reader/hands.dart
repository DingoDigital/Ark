import 'dart:async';

/// What Ark does by itself or was asked for in bulk goes through here: as much
/// as anybody likes, a little of it at a time. What somebody is waiting for
/// goes first, or doesn't wait here at all. A job never waits for another one
/// in here: that could be for ever.
class Hands {
  Hands({this.most = Hands.few});

  /// Whether the device is sparing its battery: then one thing at a time, with
  /// as long a rest after it as it took.
  Future<bool> Function()? saves;
  static const few = 2;
  final int most;
  final _line = <({Object? key, bool first, void Function() go})>[];
  int _busy = 0;
  bool _sparing = false, _resting = false;
  DateTime? _asked;
  int get waiting => _line.length;

  /// A phone nobody looks at: nothing new is begun until it's back in front.
  set resting(bool on) {
    _resting = on;
    if (!on) _asked = null;
    _next();
  }

  Future<T> take<T>(Future<T> Function() job, {Object? key, bool first = false}) {
    final done = Completer<T>();
    Future<void> go() async {
      final w = Stopwatch()..start();
      try {
        done.complete(await job());
      } catch (e, s) {
        done.completeError(e, s);
      }
      if (_sparing && _line.isNotEmpty) await Future<void>.delayed(Duration(milliseconds: w.elapsedMilliseconds.clamp(0, 3000)));
      _busy--;
      _next();
    }

    final it = (key: key, first: first, go: go);
    first ? _line.insert(0, it) : _line.add(it);
    _next();
    return done.future;
  }

  /// Somebody waits for [key] now: it goes before the others, and beside them
  /// if they're all still busy.
  void hurry(Object key) {
    final i = _line.indexWhere((j) => j.key == key);
    if (i < 0) return;
    final it = _line.removeAt(i);
    _line.insert(0, (key: it.key, first: true, go: it.go));
    _next();
  }

  void _next() {
    if (_line.isNotEmpty && !_resting) _look();
    while (!_resting && _line.isNotEmpty && _busy < (_sparing ? 1 : most) + (_line.first.first ? 1 : 0)) {
      _busy++;
      _line.removeAt(0).go();
    }
  }

  void _look() {
    final now = DateTime.now();
    if (saves == null || _asked != null && now.difference(_asked!) < const Duration(minutes: 2)) return;
    _asked = now;
    saves!().then((on) {
      _sparing = on;
      _next();
    }, onError: (_) {});
  }
}
