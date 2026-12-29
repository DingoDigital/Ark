import 'package:flutter/material.dart';

import 'look.dart';

/// Small pieces several screens share.
class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
        child: Semantics(header: true, child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Look.of(context).quiet))),
      );
}

/// One line that can be tapped, with an optional second line.
class Line extends StatelessWidget {
  const Line({super.key, required this.title, this.under, this.icon, this.end, this.onTap});
  final String title;
  final String? under;
  final IconData? icon;
  final Widget? end;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    // With large letters a button gets its own line under the words.
    final large = end is ButtonStyleButton && MediaQuery.textScalerOf(context).scale(10) > 13;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(children: [
          if (icon != null) Padding(padding: const EdgeInsets.only(right: 16), child: Icon(icon, color: look.accent)),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 16, color: look.ink)),
                if (under != null && under!.isNotEmpty) Text(under!, style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet)),
                if (large) end!,
              ]),
            ),
          ),
          if (end != null && !large) Padding(padding: const EdgeInsets.only(left: 8), child: end),
        ]),
      ),
    );
  }
}

/// Keeps long pages readable on a wide window.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.children, this.bottom = 24});
  final List<Widget> children;
  final double bottom;
  @override
  Widget build(BuildContext context) => ListView(
        padding: EdgeInsets.only(bottom: bottom + MediaQuery.paddingOf(context).bottom),
        children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
        ],
      );
}

void say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, duration: Duration(seconds: text.length > 70 ? 8 : 4)));

/// Asks one question. True only if [yes] was tapped.
Future<bool> ask(BuildContext context, String title, String text, {required String yes, String no = 'Cancel'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(text, style: const TextStyle(height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;
