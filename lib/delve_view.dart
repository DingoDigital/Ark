import 'package:flutter/material.dart';

import 'ark.dart';
import 'delve.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';

/// What can be looked into for its words, ten years at a time.
class DelveList extends StatefulWidget {
  const DelveList({super.key, required this.ark});
  final Ark ark;
  @override
  State<DelveList> createState() => _DelveListState();
}

class _DelveListState extends State<DelveList> {
  late final _all = Delve.seams(DateTime.now());
  @override
  void initState() {
    super.initState();
    widget.ark.delve.see().ignore();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), d = widget.ark.delve;
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
        Text('Ark can find a sentence in any of these once it has their words. It fetches them from jw.org, and goes on while you do something else in Ark. Ask for as much as you like: it\'s done bit by bit. Pictures aren\'t fetched.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet)),
        const SizedBox(height: 8),
        for (final s in _all)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
                  Text(_said(d, s), style: TextStyle(fontSize: 13, color: look.quiet)),
                ]),
              ),
              const SizedBox(width: 10),
              if (d.here != null && d.left(s) == 0)
                Padding(padding: const EdgeInsets.all(10), child: Icon(Icons.check_circle_rounded, size: 22, color: look.accent, semanticLabel: 'Here'))
              else if (d.going(s))
                // How far it is. One that turns would draw for as long as it takes.
                Padding(padding: const EdgeInsets.all(11), child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.6, backgroundColor: look.some, value: 1 - d.left(s) / s.all.length, semanticsLabel: 'On its way')))
              else
                Pill('Get', icon: Icons.download_rounded, onTap: d.here == null ? null : () => d.start(s)),
            ]),
          ),
      ]),
    );
  }

  static String _said(Delve d, Seam s) {
    final left = d.left(s), of = s.all.length;
    if (d.here == null) return ' ';
    if (left == 0) return 'Here, to be searched';
    // About 0.4 MB goes over the line for each.
    return '${left < of ? '${of - left} of $of here, ' : '$left to get, '}about ${(left * .4).ceil()} MB';
  }
}

/// The same in a window of its own.
Future<void> lookInMore(BuildContext context, Ark ark) => lift<void>(
      context: context,
      width: 560,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .74,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('Find a sentence', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Look.of(context).ink))),
          Expanded(child: DelveList(ark: ark)),
          Padding(padding: const EdgeInsets.fromLTRB(20, 6, 14, 10), child: DelveBar(ark: ark)),
        ]),
      ),
    );

/// How far it is, with a way to stop it. Nothing while nothing is fetched.
class DelveBar extends StatelessWidget {
  const DelveBar({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), d = ark.delve;
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) => !d.busy
          ? d.wrong.isEmpty
              ? const SizedBox.shrink()
              : Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 6), child: Text(d.wrong, style: TextStyle(fontSize: 14, color: look.ink)))
          : Row(children: [
              if (d.wrong.isNotEmpty) Expanded(child: Text(d.wrong, style: TextStyle(fontSize: 13, color: look.quiet))) else
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(minHeight: 6, value: d.done / (d.all == 0 ? 1 : d.all), color: look.accent, backgroundColor: look.some))),
              Padding(padding: const EdgeInsets.only(left: 12), child: Text('${d.done} of ${d.all}', style: TextStyle(fontSize: 13, color: look.quiet))),
              TextButton(onPressed: d.stop, child: const Text('Stop')),
            ]),
    );
  }
}
