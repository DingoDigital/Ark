import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'chapter.dart';
import 'editor.dart';
import 'look.dart';
import 'note_search.dart' show dayName;
import 'parts.dart';
import 'study.dart';

/// Ark's own pages, by section: longer notes with headings, lists and verses.
class Pages extends StatelessWidget {
  const Pages({super.key, required this.ark});
  final Ark ark;

  void _open(BuildContext context, [Leaf? page]) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: page)));

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), pages = ark.study.pages;
    final sections = {for (final p in pages) p.section}.toList()..sort((a, b) => a.isEmpty ? 1 : b.isEmpty ? -1 : a.toLowerCase().compareTo(b.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Pages')),
      floatingActionButton: FloatingActionButton.extended(heroTag: null, onPressed: () => _open(context), icon: const Icon(Icons.add), label: const Text('New page')),
      body: pages.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('Pages are for longer notes: talks, projects, studies.\nThey stay in Ark and never touch JW Library.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.5, color: look.quiet))))
          : Narrow(bottom: 96, children: [
              for (final s in sections) ...[
                Heading(s.isEmpty ? (sections.length == 1 ? 'All pages' : 'No section') : s),
                for (final p in pages.where((p) => p.section == s))
                  InkWell(
                    onTap: () => _open(context, p),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.title.isEmpty ? 'No title' : p.title, style: TextStyle(fontFamily: serif, fontSize: 19, fontWeight: FontWeight.w700, color: look.ink)),
                        if (p.text.isNotEmpty) Text(p.text.replaceAll(RegExp(r'^(#+ |- |\[[ x]\] )|\*', multiLine: true), '').replaceAll('\n', '  '), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.4, color: look.quiet)),
                        const SizedBox(height: 3),
                        Text(dayName(p.changed, DateTime.now()), style: TextStyle(fontSize: 12, color: look.quiet)),
                      ]),
                    ),
                  ),
              ],
            ]),
    );
  }
}

/// Shows headings, bold and lists as such while they're being written. The
/// page itself stays plain text with a few signs in it.
class StyledText extends TextEditingController {
  StyledText({super.text});
  static final _inline = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*');

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final look = Look.of(context), size = style?.fontSize ?? 18, faint = TextStyle(color: look.quiet.withValues(alpha: .55));
    final out = <TextSpan>[], lines = text.split('\n');
    for (final (i, line) in lines.indexed) {
      final head = RegExp(r'^#{1,3} ').firstMatch(line)?[0], done = line.startsWith('[x] ');
      final mark = head ?? RegExp(r'^(- |\[[ x]\] )').firstMatch(line)?[0] ?? '';
      if (mark.isNotEmpty) out.add(TextSpan(text: mark, style: head != null ? faint : TextStyle(color: look.accent, fontWeight: FontWeight.w700)));
      final base = head != null
          ? TextStyle(fontWeight: FontWeight.w700, fontSize: size + 12 - head.length * 3, color: look.accent)
          : done
              ? TextStyle(color: look.quiet, decoration: TextDecoration.lineThrough)
              : null;
      var at = mark.length;
      for (final m in _inline.allMatches(line, mark.length)) {
        final sign = m[1] != null ? '**' : '*';
        out
          ..add(TextSpan(text: line.substring(at, m.start), style: base))
          ..add(TextSpan(text: sign, style: faint))
          ..add(TextSpan(text: m[1] ?? m[2], style: (base ?? const TextStyle()).merge(m[1] != null ? const TextStyle(fontWeight: FontWeight.w700) : const TextStyle(fontStyle: FontStyle.italic))))
          ..add(TextSpan(text: sign, style: faint));
        at = m.end;
      }
      out.add(TextSpan(text: line.substring(at) + (i == lines.length - 1 ? '' : '\n'), style: base));
    }
    return TextSpan(style: style, children: out);
  }

  /// Puts [sign] around what's chosen, or takes it away again.
  void around(String sign) {
    final s = selection.isValid ? selection : TextSelection.collapsed(offset: text.length), n = sign.length;
    final inner = s.textInside(text), before = s.textBefore(text), after = s.textAfter(text);
    if (before.endsWith(sign) && after.startsWith(sign)) {
      value = TextEditingValue(text: before.substring(0, before.length - n) + inner + after.substring(n), selection: TextSelection(baseOffset: s.start - n, extentOffset: s.end - n));
    } else {
      value = TextEditingValue(text: '$before$sign$inner$sign$after', selection: TextSelection(baseOffset: s.start + n, extentOffset: s.end + n));
    }
  }

  /// Turns the line the cursor is in into a heading or list item, or back.
  /// A to-do goes from open to done to nothing.
  void line(String mark) {
    final at = selection.isValid ? selection.start : text.length;
    final from = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1, had = RegExp(r'(#{1,3} |- |\[[ x]\] )').matchAsPrefix(text, from)?[0] ?? '';
    final to = mark == '[ ] ' && had == '[ ] ' ? '[x] ' : had == mark || (mark == '[ ] ' && had == '[x] ') ? '' : mark;
    value = TextEditingValue(text: text.replaceRange(from, from + had.length, to), selection: TextSelection.collapsed(offset: (at + to.length - had.length).clamp(from, text.length + to.length - had.length)));
  }
}

class PageEditor extends StatefulWidget {
  const PageEditor({super.key, required this.ark, this.page});
  final Ark ark;
  final Leaf? page;
  @override
  State<PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<PageEditor> with WidgetsBindingObserver, SavesItself {
  late Leaf? _was = widget.page;
  late final String _id = widget.page?.id ?? Ark.newId();
  late final _title = TextEditingController(text: widget.page?.title), _text = StyledText(text: widget.page?.text);
  late String _section = widget.page?.section ?? '';
  bool _deleted = false;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Future<void> store() async {
    if (_deleted || (_was == null && _title.text.trim().isEmpty && _text.text.trim().isEmpty)) return;
    await widget.ark.savePage(_was, id: _id, title: _title.text.trim(), text: _text.text, section: _section);
    _was = widget.ark.study.pages.where((p) => p.id == _id).firstOrNull;
  }

  void _changed() {
    setState(() {});
    touched();
  }

  Future<void> _delete() async {
    if (!await ask(context, 'Delete this page?', 'It goes to the bin.', yes: 'Delete') || !mounted) return;
    _deleted = true;
    if (_was != null) await widget.ark.delete('page', _id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickSection() async {
    final c = TextEditingController(text: _section), all = {for (final p in widget.ark.study.pages) p.section}.where((s) => s.isNotEmpty).toList()..sort();
    final s = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Section'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: c, autofocus: all.isEmpty, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Name, or empty for none'), onSubmitted: (v) => Navigator.pop(context, v)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [for (final s in all) ActionChip(label: Text(s), onPressed: () => Navigator.pop(context, s))]),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Set'))],
      ),
    );
    if (s == null || !mounted) return;
    _section = s.trim();
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), verses = versesIn(_text.text).toSet();
    Widget tool(IconData icon, String name, VoidCallback act) => IconButton(tooltip: name, icon: Icon(icon), color: look.ink, onPressed: () {
          act();
          _changed();
        });
    return leaving(Scaffold(
      appBar: AppBar(title: const Text('Page'), actions: [
        IconButton(tooltip: 'Copy the text', icon: const Icon(Icons.copy), onPressed: () {
          Clipboard.setData(ClipboardData(text: '${_title.text}\n\n${_text.text}'));
          say(context, 'Copied.');
        }),
        IconButton(tooltip: 'Delete page', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        const SizedBox(width: 4),
      ]),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Narrow(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ActionChip(avatar: const Icon(Icons.folder_outlined, size: 18), label: Text(_section.isEmpty ? 'No section' : _section), onPressed: _pickSection),
                  TextField(
                    controller: _title,
                    onChanged: (_) => touched(),
                    maxLines: null,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(fontFamily: serif, fontSize: 28, fontWeight: FontWeight.w700, color: look.ink),
                    decoration: const InputDecoration(border: InputBorder.none, hintText: 'Title'),
                  ),
                  if (verses.isNotEmpty)
                    Wrap(spacing: 8, children: [
                      for (final v in verses)
                        ActionChip(
                          avatar: const Icon(Icons.menu_book_outlined, size: 18),
                          label: Text('${books[v.book - 1].name} ${v.chapter}:${v.verse}'),
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChapterPage(ark: widget.ark, start: Spot(v.book, v.chapter, verse: v.verse)))),
                        ),
                    ]),
                  TextField(
                    controller: _text,
                    autofocus: widget.page == null,
                    onChanged: (_) => _changed(),
                    minLines: 12,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.5, color: look.ink),
                    decoration: const InputDecoration(border: InputBorder.none, hintText: 'Write. A verse such as Romans 12:2 becomes a link.'),
                  ),
                ]),
              ),
            ]),
          ),
          Container(
            color: look.soft,
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                tool(Icons.title, 'Heading', () => _text.line('# ')),
                tool(Icons.text_fields, 'Smaller heading', () => _text.line('## ')),
                tool(Icons.format_bold, 'Bold', () => _text.around('**')),
                tool(Icons.format_italic, 'Italic', () => _text.around('*')),
                tool(Icons.format_list_bulleted, 'List', () => _text.line('- ')),
                tool(Icons.check_box_outlined, 'To do', () => _text.line('[ ] ')),
              ]),
            ),
          ),
        ]),
      ),
    ));
  }
}
