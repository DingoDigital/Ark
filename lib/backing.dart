import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent;

/// Who goes back when the device says so: what's on top, and only that.
///
/// Android's swipe asks every page there is, also one under a pop-up, a
/// floating box or in another tab, and each that could go back went. Now a page
/// only takes the swipe if [mine] says it's the one that's seen. Otherwise the
/// swipe is an ordinary back, which closes what's on top.
class Backing with WidgetsBindingObserver {
  Backing(this._mine) {
    WidgetsBinding.instance.addObserver(this);
    _now = this;
  }

  /// Whether the page on top of this navigator is what's seen.
  final bool Function(NavigatorState) _mine;
  static Backing? _now;
  static bool _asking = false;

  /// Asked before any page is, as it's older than all of them.
  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    _asking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _asking = false);
    Future.microtask(() => _asking = false);
    return false;
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_now == this) _now = null;
  }

  static final _bars = <_ShutsState>[];

  /// Closes the bar that came last, if one is seen.
  static bool shut() {
    final b = _bars.where((b) => b.seen).lastOrNull;
    b?.widget.onBack();
    return b != null;
  }
}

/// A small bar over the page that going back closes first.
class Shuts extends StatefulWidget {
  const Shuts({super.key, required this.onBack, required this.child});
  final VoidCallback onBack;
  final Widget child;
  @override
  State<Shuts> createState() => _ShutsState();
}

class _ShutsState extends State<Shuts> {
  bool _on = true;
  ModalRoute<Object?>? _route;
  bool get seen => _on && (_route?.isCurrent ?? true);
  @override
  void initState() {
    super.initState();
    Backing._bars.add(this);
  }

  @override
  void dispose() {
    Backing._bars.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _on = TickerMode.valuesOf(context).enabled;
    _route = ModalRoute.of(context);
    return widget.child;
  }
}

/// On a page's route: keeps Android's swipe from a page that isn't on top.
/// Says no only while the swipe asks, so the page's own ways out are as ever.
class SwipeGuard extends PopEntry<Object?> {
  SwipeGuard(this.route);
  final ModalRoute<Object?> route;
  @override
  late final ValueListenable<bool> canPopNotifier = _May(route);
}

class _May extends ValueListenable<bool> {
  const _May(this.route);
  final ModalRoute<Object?> route;
  @override
  bool get value {
    final n = route.navigator, by = Backing._now;
    return !Backing._asking || n == null || by == null || !Backing._bars.any((b) => b.seen) && by._mine(n);
  }

  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}
