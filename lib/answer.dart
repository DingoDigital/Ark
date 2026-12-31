import 'package:flutter/material.dart';

import 'ark.dart';
import 'jw/place.dart';
import 'look.dart';
import 'options.dart';
import 'questions.dart';
import 'study.dart';
import 'writing.dart' show SavesItself;

/// A box in a publication, such as above a paragraph of the Watchtower, with
/// what's typed in it: JW Library's own, plain words only.
class AnswerBox extends StatefulWidget {
  const AnswerBox({super.key, required this.ark, required this.at, required this.box, this.title = ''});
  final Ark ark;
  final Place at;
  final String box, title;
  @override
  State<AnswerBox> createState() => _AnswerBoxState();
}

class _AnswerBoxState extends State<AnswerBox> with WidgetsBindingObserver, SavesItself {
  late final _text = TextEditingController(text: _had);
  final _focus = FocusNode();
  late String _had = _there?.text ?? '';
  Map<String, int>? _knowing;
  Ark get ark => widget.ark;

  /// The answer in it; first of all the one in this very language.
  Answer? get _there {
    final all = [for (final a in ark.study.answers[widget.at.document] ?? const <Answer>[]) if (a.box == widget.box) a];
    return all.where((a) => a.at.key == widget.at.key).firstOrNull ?? all.firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) {
        saveNow();
        _knowing = null;
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    lastSave();
    ark.wrote();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Future<void> Function()? job() {
    final now = _text.text;
    if (now == _had) return null;
    _had = now;
    // What another device typed since the first letter is asked about.
    final at = _there?.at ?? widget.at, knowing = _knowing ?? ark.records.seen;
    return () => ark.saveAnswer(at, widget.box, now, title: widget.title, knowing: knowing);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), there = _there, words = TextStyle(fontFamily: ark.face, fontSize: ark.letters * .95, height: 1.45, color: look.ink, letterSpacing: 0);
    // Something new from another device shows as soon as nothing is typed here.
    if (!_focus.hasFocus && _text.text == _had && (there?.text ?? '') != _had) {
      _had = there?.text ?? '';
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_focus.hasFocus ? _text.text = _had : null);
    }
    final id = there?.id ?? '${widget.at.key} ${widget.box}', apart = !_focus.hasFocus && ark.questions.any((c) => c.record.kind == 'answer' && c.record.id == id);
    void choose() => compare(context, ark, 'answer/$id');
    OutlineInputBorder edge(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(contextMenuBuilder: wordMenu, 
        controller: _text,
        focusNode: _focus,
        style: words,
        minLines: 1,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        // Two answers for one box: which one it is comes first.
        readOnly: apart,
        onTap: apart ? choose : null,
        onTapOutside: (_) => _focus.unfocus(),
        onChanged: (_) {
          _knowing ??= ark.records.seen;
          touched();
        },
        decoration: InputDecoration(
          hintText: 'Your answer',
          hintStyle: words.copyWith(color: look.quiet),
          isDense: true,
          filled: true,
          fillColor: look.card,
          contentPadding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          border: edge(look.line),
          enabledBorder: edge(apart ? look.accent : look.line),
          focusedBorder: edge(look.accent, 2),
        ),
      ),
      if (apart)
        InkWell(
          onTap: choose,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Text('Two devices have something else here. Tap to choose.', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: look.accent)),
          ),
        ),
    ]);
  }
}
