import 'package:flutter/material.dart';

import 'chapter.dart';
import 'look.dart';
import 'study.dart';

/// All notes, newest first, narrowed by words, a colour or a tag.
class NoteSearch extends StatefulWidget {
  const NoteSearch({super.key, required this.study, required this.onClose, required this.onOpen});
  final Study study;
  final VoidCallback onClose;
  final ValueChanged<Place> onOpen;
  @override
  State<NoteSearch> createState() => _NoteSearchState();
}

class _NoteSearchState extends State<NoteSearch> {
  final _words = TextEditingController();
  int? _colour;
  String? _tag;
  final _whole = <Note>{}; // notes with no place open here instead

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), study = widget.study, total = study.notes.length;
    final found = study.find(_words.text, colour: _colour, tag: _tag);
    return Column(children: [
      AppBar(
        primary: true,
        automaticallyImplyLeading: false,
        leading: IconButton(tooltip: 'Back to the books', icon: const Icon(Icons.arrow_back), onPressed: widget.onClose),
        titleSpacing: 0,
        title: TextField(
          controller: _words,
          autofocus: true,
          textInputAction: TextInputAction.search,
          cursorColor: Colors.white,
          style: const TextStyle(fontSize: 17, color: Colors.white),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: 'Search $total ${total == 1 ? 'note' : 'notes'}',
            hintStyle: const TextStyle(color: Color(0xFFDCE4F4)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          if (_words.text.isNotEmpty) IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => setState(_words.clear)),
          const SizedBox(width: 4),
        ],
      ),
      SizedBox(
        height: 60,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), children: [
          for (final c in study.colours) _colourDot(look, c),
          if (study.colours.isNotEmpty) const SizedBox(width: 8),
          for (final t in study.tags) _tagChip(look, t),
        ]),
      ),
      Expanded(
        child: found.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('No notes match.', style: TextStyle(fontSize: 15, color: look.quiet))))
            : ListView.builder(
                padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
                itemCount: found.length,
                itemBuilder: (context, i) {
                  final day = dayName(found[i].changed, DateTime.now());
                  final first = i == 0 || dayName(found[i - 1].changed, DateTime.now()) != day;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (first)
                      Padding(
                        padding: EdgeInsets.fromLTRB(18, i == 0 ? 4 : 18, 18, 0),
                        child: Semantics(header: true, child: Text(day, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: look.quiet))),
                      )
                    else
                      Divider(height: 1, thickness: 1, indent: 18, endIndent: 18, color: look.line),
                    _row(look, found[i]),
                  ]);
                },
              ),
      ),
    ]);
  }

  Widget _row(Look look, Note n) => InkWell(
        onTap: () => n.chapter == null ? setState(() => _whole.contains(n) ? _whole.remove(n) : _whole.add(n)) : widget.onOpen(Place(n.book!, n.chapter!, verse: n.verse)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (n.colour > 0) ...[
                Container(width: 12, height: 12, decoration: BoxDecoration(color: look.mark(n.colour), borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(n.place, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: look.accent))),
            ]),
            const SizedBox(height: 4),
            NoteText(note: n, lines: _whole.contains(n) ? null : 3),
          ]),
        ),
      );

  static const _names = ['Yellow', 'Green', 'Blue', 'Pink', 'Orange', 'Purple'];

  Widget _colourDot(Look look, int c) {
    final on = _colour == c;
    void tap() => setState(() => _colour = on ? null : c);
    return Semantics(
      button: true,
      selected: on,
      label: _names[c - 1],
      excludeSemantics: true,
      onTap: tap,
      child: InkResponse(
        onTap: tap,
        radius: 22,
        child: SizedBox(
          width: 40,
          height: 44,
          child: Center(
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: look.mark(c), borderRadius: BorderRadius.circular(5)),
              child: on ? const Icon(Icons.check, size: 20, color: Color(0xFF1C2434)) : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _tagChip(Look look, String t) {
    final on = _tag == t;
    void tap() => setState(() => _tag = on ? null : t);
    return Semantics(
      button: true,
      selected: on,
      label: t,
      excludeSemantics: true,
      onTap: tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: Material(
          color: on ? look.chosen : look.soft,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tap,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Center(child: Text(t, style: TextStyle(fontSize: 14, color: on ? Colors.white : look.ink)))),
          ),
        ),
      ),
    );
  }
}

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// Today, Yesterday, 12 December, or 12 December 2024 in another year.
String dayName(DateTime d, DateTime now) {
  final l = d.toLocal();
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${l.day} ${_months[l.month - 1]}${l.year == now.year ? '' : ' ${l.year}'}';
}
