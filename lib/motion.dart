import 'package:flutter/material.dart';

/// Whether things should stand still: the device's own setting, or Ark's.
bool still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Comes in once, when it's first shown: unfolds, or only fades and grows.
class Arrive extends StatefulWidget {
  const Arrive({super.key, required this.child, this.unfold = false, this.from = Alignment.center});
  final Widget child;
  final bool unfold;
  final Alignment from;
  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.unfold ? 240 : 170));
  late final _in = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    still(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _in.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _in,
        child: widget.unfold ? SizeTransition(sizeFactor: _in, alignment: Alignment.topCenter, child: widget.child) : ScaleTransition(scale: Tween(begin: .86, end: 1.0).animate(_in), alignment: widget.from, child: widget.child),
      );
}
