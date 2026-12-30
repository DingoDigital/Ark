import 'package:flutter/material.dart';

import 'ark.dart';
import 'go.dart';
import 'look.dart';
import 'parts.dart';
import 'reader/bible.dart' show Bible;

/// Looks for words in the Bible's own text, or opens a scripture that's typed.
class BibleSearch extends StatefulWidget {
  const BibleSearch({super.key, required this.ark, this.words = ''});
  final Ark ark;
  final String words;
  @override
  State<BibleSearch> createState() => _BibleSearchState();
}

class _BibleSearchState extends State<BibleSearch> {
  late final _words = TextEditingController(text: widget.words);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.words.isEmpty) _focus.requestFocus();
  }

  @override
  void dispose() {
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), bible = widget.ark.bible, words = _words.text.trim(), cited = widget.ark.cites(words).take(3).toList();
    final found = bible == null || words.length < 3 ? const <({int book, int chapter, int verse, String text})>[] : bible.find(words);
    void open(int book, int chapter, int? verse) => Go.of(context).verse(book, chapter, verse);

    Widget row(Widget child, VoidCallback tap, {Color? colour}) => Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Panel(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), colour: colour, onTap: tap, child: child));
    final said = words.length < 3 ? 'Type words, or a scripture such as Romans 12:2.' : bible == null ? 'Words can be searched once a Bible is on this device.' : 'No verses match.';
    return Scaffold(
      appBar: AppBar(title: const Text('Search the Bible')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: CustomScrollView(slivers: [
            SliverList.list(children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 14), child: SearchPill(hint: 'Words or a scripture', controller: _words, focus: _focus, onChanged: (_) => setState(() {}))),
              for (final c in cited) row(Text('Open ${c.name}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)), () => open(c.book, c.chapter, c.first), colour: look.some),
              if (found.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                  child: Text(found.length >= Bible.most ? 'The first ${Bible.most} verses' : found.length == 1 ? '1 verse' : '${found.length} verses', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.quiet)),
                )
              else if (cited.isEmpty)
                Padding(padding: const EdgeInsets.all(30), child: Column(children: [const Porthole(), const SizedBox(height: 14), Text(said, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet))])),
            ]),
            SliverList.builder(
              itemCount: found.length,
              itemBuilder: (context, i) {
                final v = found[i];
                return row(
                  Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('${bible!.name(v.book)} ${v.chapter}${v.verse == 0 ? '' : ':${v.verse}'}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent)),
                    const SizedBox(height: 3),
                    Text(v.text.replaceAll('\n', ' '), style: TextStyle(fontFamily: serif, fontSize: 17, height: 1.4, color: look.ink)),
                  ]),
                  () => open(v.book, v.chapter, v.verse),
                );
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ]),
        ),
      ),
    );
  }
}
