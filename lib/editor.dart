import 'dart:async';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'jw/place.dart' as jw;
import 'look.dart';
import 'parts.dart';
import 'study.dart';

/// Saves by itself: when you leave, when Ark goes to the background, and a
/// few seconds after the last letter.
mixin SavesItself<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  Timer? _rest;
  Future<void> _last = Future.value();
  Future<void> store();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rest?.cancel();
    super.dispose();
  }

  void touched() {
    _rest?.cancel();
    _rest = Timer(const Duration(seconds: 8), saveNow);
  }

  /// One save at a time, so a new note is only made once.
  Future<bool> saveNow() {
    _rest?.cancel();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final done = _last.then((_) => store());
    _last = done.then((_) {}, onError: (_) {});
    return done.then((_) => true, onError: (Object e) {
      messenger?.showSnackBar(SnackBar(content: Text('This couldn\'t be saved. Copy your words somewhere, then open Ark again. ($e)'), duration: const Duration(seconds: 20)));
      return false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) saveNow();
  }

  Widget leaving(Widget child) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) async {
          if (popped || !await saveNow() || !mounted) return;
          Navigator.of(context).pop();
        },
        child: child,
      );
}

const colourNames = ['Yellow', 'Green', 'Blue', 'Pink', 'Orange', 'Purple'];

/// Writes or changes a note that JW Library will also have: plain words only.
class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, required this.ark, this.note, this.place, this.verse});
  final Ark ark;
  final Note? note;

  /// For a new note: [jw.Place.key] and verse.
  final jw.Place? place;
  final int? verse;
  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> with WidgetsBindingObserver, SavesItself {
  late Note? _was = widget.note;
  late final String _id = widget.note?.id ?? Ark.newId();
  late final _title = TextEditingController(text: widget.note?.title), _text = TextEditingController(text: widget.note?.text);
  late final Set<String> _tags = {...?widget.note?.tags};
  late int _colour = widget.note?.colour ?? 0;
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
    await widget.ark.saveNote(_was, id: _id, title: _title.text.trim(), text: _text.text, tags: {..._tags}, colour: _colour, place: widget.place?.key, verse: widget.verse);
    _was = widget.ark.study.notes.where((n) => n.id == _id).firstOrNull;
  }

  Future<void> _delete() async {
    if (!await ask(context, 'Delete this note?', 'It goes to the bin, and is deleted from JW Library the next time you restore a file from Ark.', yes: 'Delete') || !mounted) return;
    _deleted = true;
    if (_was != null) await widget.ark.delete('note', _id);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _newTag() async {
    final c = TextEditingController();
    final t = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New tag'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.sentences, onSubmitted: (v) => Navigator.pop(context, v)),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Add'))],
      ),
    );
    if (t == null || t.trim().isEmpty || !mounted) return;
    setState(() => _tags.add(t.trim()));
    touched();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final where = widget.note?.place ?? (widget.place == null ? 'On its own' : '${books[widget.place!.book! - 1].name} ${widget.place!.chapter}${widget.verse == null ? '' : ':${widget.verse}'}');
    final all = {...widget.ark.study.tags, for (final r in widget.ark.records.of('tag')) r.id, ..._tags}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return leaving(Scaffold(
      appBar: AppBar(title: Text(where), actions: [IconButton(tooltip: 'Delete note', icon: const Icon(Icons.delete_outline), onPressed: _delete), const SizedBox(width: 4)]),
      body: SafeArea(
        child: Narrow(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (widget.note?.mark != null)
                Wrap(children: [
                  for (var c = 1; c <= 6; c++)
                    Semantics(
                      button: true,
                      selected: _colour == c,
                      label: colourNames[c - 1],
                      excludeSemantics: true,
                      child: InkResponse(
                        radius: 24,
                        onTap: () {
                          setState(() => _colour = c);
                          touched();
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 8, 14, 8),
                          child: Container(width: 30, height: 30, decoration: BoxDecoration(color: look.mark(c), borderRadius: BorderRadius.circular(5)), child: _colour == c ? const Icon(Icons.check, size: 20, color: Color(0xFF1C2434)) : null),
                        ),
                      ),
                    ),
                ]),
              TextField(
                controller: _title,
                onChanged: (_) => touched(),
                textCapitalization: TextCapitalization.sentences,
                maxLines: null,
                textInputAction: TextInputAction.next,
                style: TextStyle(fontFamily: serif, fontSize: 24, fontWeight: FontWeight.w700, color: look.ink),
                decoration: const InputDecoration(border: InputBorder.none, hintText: 'Title'),
              ),
              TextField(
                controller: _text,
                autofocus: widget.note == null,
                onChanged: (_) => touched(),
                textCapitalization: TextCapitalization.sentences,
                minLines: 6,
                maxLines: null,
                style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.45, color: look.ink),
                decoration: const InputDecoration(border: InputBorder.none, hintText: 'Your note'),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final t in all)
                  FilterChip(
                    label: Text(t),
                    selected: _tags.contains(t),
                    onSelected: (on) {
                      setState(() => on ? _tags.add(t) : _tags.remove(t));
                      touched();
                    },
                  ),
                ActionChip(avatar: const Icon(Icons.add, size: 18), label: const Text('New tag'), onPressed: _newTag),
              ]),
            ]),
          ),
        ]),
      ),
    ));
  }
}
