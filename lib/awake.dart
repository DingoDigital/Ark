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
  final _open = <Object>{}, _always = <Object>{};
  DateTime _last = DateTime.now();
  Timer? _end;
  bool on = false;

  /// In minutes; 0 leaves it to the device.
  int get minutes => ark.choice('awake', 10);

  void hold(Object page, bool open) {
    if (open ? !_open.add(page) : !_open.remove(page)) return;
    if (open && _open.length == 1) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_touch);
      HardwareKeyboard.instance.addHandler(_key);
    } else if (_open.isEmpty) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_touch);
      HardwareKeyboard.instance.removeHandler(_key);
    }
    if (open) _last = DateTime.now();
    look();
  }

  /// For a page the screen may never go dark on, whatever was chosen: while a
  /// talk is given nobody touches it for a long time.
  void always(Object page, bool open) {
    if (open ? _always.add(page) : _always.remove(page)) look();
  }

  void _touch(PointerEvent _) => touched();
  bool _key(KeyEvent _) {
    touched();
    return false;
  }

  void touched() {
    _last = DateTime.now();
    if (!on && _open.isNotEmpty && minutes > 0) look();
  }

  /// After a touch, a page that opened or closed, or another choice.
  void look() {
    _end?.cancel();
    _end = null;
    final left = Duration(minutes: minutes) - DateTime.now().difference(_last), a = _open.isNotEmpty && minutes > 0 && left > Duration.zero, stay = a || _always.isNotEmpty;
    if (a) _end = Timer(left + const Duration(seconds: 1), look);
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
