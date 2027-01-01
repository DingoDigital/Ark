import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'ark.dart';

/// Keeps the screen on while something's open to read or write, until nothing
/// was touched for as long as was chosen: a phone left on a table goes dark.
class Awake {
  Awake(this.ark);
  final Ark ark;
  final _open = <Object>{}, _long = <Object, Duration>{};
  DateTime Function() now = DateTime.now;
  late DateTime _last = now();
  Timer? _end;
  bool on = false;

  /// In minutes; 0 leaves it to the device.
  int get minutes => ark.choice('awake', 10);

  void hold(Object page, bool open) {
    if (open ? !_open.add(page) : !_open.remove(page)) return;
    if (open) _last = now();
    look();
  }

  /// For a page the screen stays on for longer, whatever was chosen: while a
  /// talk is given nobody touches it. Until nothing was touched for [most];
  /// null lets go. Left open on a table, that goes dark too.
  void long(Object page, Duration? most) {
    if (most == null ? _long.remove(page) == null : _long[page] == most) return;
    if (most != null) {
      _long[page] = most;
      _last = now();
    }
    look();
  }

  bool _hears = false;
  void _hear(bool on) {
    if (on == _hears) return;
    _hears = on;
    if (on) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_touch);
      HardwareKeyboard.instance.addHandler(_key);
    } else {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_touch);
      HardwareKeyboard.instance.removeHandler(_key);
    }
  }

  void _touch(PointerEvent _) => touched();
  bool _key(KeyEvent _) {
    touched();
    return false;
  }

  void touched() {
    _last = now();
    if (!on && _hears) look();
  }

  /// After a touch, a page that opened or closed, or another choice.
  void look() {
    _end?.cancel();
    _end = null;
    _hear(_open.isNotEmpty || _long.isNotEmpty);
    final most = [if (_open.isNotEmpty) Duration(minutes: minutes), ..._long.values].fold(Duration.zero, (a, b) => a > b ? a : b), left = most - now().difference(_last), stay = most > Duration.zero && left > Duration.zero;
    if (stay) _end = Timer(left + const Duration(seconds: 1), look);
    if (stay == on) return;
    on = stay;
    ark.native.awake(on).onError((_, _) {});
  }
}

/// A page to read or write on. Only the one that's looked at counts: under
/// another page, or on another tab, its [TickerMode] is off.
mixin KeepsAwake<T extends StatefulWidget> on State<T> {
  Awake get awake;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    awake.hold(this, TickerMode.valuesOf(context).enabled);
  }

  @override
  void dispose() {
    awake.hold(this, false);
    super.dispose();
  }
}
