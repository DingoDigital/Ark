import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Draws again whenever [to] changes, but only while it can be seen: a page in
/// another tab, or under one that covers it, catches up when it's back.
/// [of]: only when this is different.
class Follow extends StatefulWidget {
  const Follow({super.key, required this.to, required this.builder, this.of});
  final Listenable to;
  final TransitionBuilder builder;
  final Object? Function()? of;
  @override
  State<Follow> createState() => _FollowState();
}

class _FollowState extends State<Follow> {
  // Flutter's own sign for "not seen": where animations stand still.
  ValueListenable<TickerModeData>? _seen;
  bool _behind = false;
  Object? _was;

  void _changed() {
    if (widget.of case final of?) {
      final now = of();
      if (now == _was) return;
      _was = now;
    }
    _seen!.value.enabled ? setState(() {}) : _behind = true;
  }

  void _turned() {
    if (_behind && _seen!.value.enabled) setState(() {});
  }

  void _look() {
    final now = TickerMode.getValuesNotifier(context);
    if (identical(now, _seen)) return;
    _seen?.removeListener(_turned);
    _seen = now..addListener(_turned);
  }

  @override
  void initState() {
    super.initState();
    _was = widget.of?.call();
    widget.to.addListener(_changed);
    _look();
  }

  @override
  void activate() {
    super.activate();
    _look();
  }

  @override
  void didUpdateWidget(Follow old) {
    super.didUpdateWidget(old);
    if (identical(old.to, widget.to)) return;
    old.to.removeListener(_changed);
    widget.to.addListener(_changed);
  }

  @override
  void dispose() {
    widget.to.removeListener(_changed);
    _seen?.removeListener(_turned);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _behind = false;
    return widget.builder(context, null);
  }
}
