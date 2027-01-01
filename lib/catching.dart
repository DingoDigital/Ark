import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'look.dart';
import 'motion.dart';
import 'rich.dart';
import 'window.dart';
import 'wrong.dart';

/// Where everything lands that's caught in passing: an ordinary folder of
/// studies, sorted later with what Ark has for that.
const inbox = 'Inbox';

/// Something to keep: words or a link from another app, pictures, or nothing
/// yet. [small]: in a little window over the other programs.
class Caught {
  const Caught({this.words = '', this.pictures = const [], this.small = false});
  final String words;
  final List<Uint8List> pictures;
  final bool small;
}

/// Whether these bytes are a picture, whatever its name says.
bool isPicture(Uint8List b) {
  bool at(int i, List<int> what) => b.length >= i + what.length && [for (var k = 0; k < what.length; k++) b[i + k]].toString() == what.toString();
  return at(0, const [0xff, 0xd8, 0xff]) || at(0, const [0x89, 0x50, 0x4e, 0x47]) || at(0, 'GIF8'.codeUnits) || at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits) || at(4, 'ftyphei'.codeUnits) || at(4, 'ftypmif1'.codeUnits) || at(4, 'ftypavif'.codeUnits);
}

/// What the device asked Ark for from outside: the share menu, holding the
/// icon, or Ctrl+Alt+A on Windows.
class Catching extends ChangeNotifier {
  Catching(this._ark);
  final Ark _ark;

  Caught? _now;
  Caught? get now => _now;

  /// "study" or "record": done once Ark is open and not locked.
  String? want;

  /// Pictures are on their way: nothing else is asked meanwhile.
  bool coming = false;

  /// Whether Ark must wait with asking for a finger.
  bool get first => _now != null || coming;

  Future<void>? _looking;

  /// Asks the phone once; who else asks meanwhile waits along.
  Future<void> look() => _looking ??= _look().whenComplete(() => _looking = null);
  Future<void> _look() async {
    final a = await _ark.native.asked().onError((_, _) => null);
    if (a == null) return;
    final words = [a['title'], a['text']].whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().join('\n');
    switch (a['what']) {
      case 'pictures':
        coming = true;
        _words = words;
      case 'share':
        if (words.isNotEmpty) open(Caught(words: words));
      case 'note':
        open(const Caught());
      case final String w:
        want = w;
        notifyListeners();
    }
  }

  String _words = '';

  /// The pictures are here, or couldn't be read.
  void came(List<Uint8List> all) {
    coming = false;
    all.isEmpty ? notifyListeners() : open(Caught(words: _words, pictures: all));
    _words = '';
  }

  /// One that's being written stays: this is added to it.
  void open(Caught c) {
    if (_now case final n?) {
      if (c.words.isEmpty && c.pictures.isEmpty) return;
      c = Caught(words: c.words, pictures: [...n.pictures, ...c.pictures], small: n.small);
    }
    if (c.small) Window.mine.small();
    _now = c;
    notifyListeners();
  }

  Future<void> keep(String words, List<Uint8List> pictures) async {
    final ops = <Map<String, Object?>>[if (words.isNotEmpty) {'insert': '$words\n'}];
    for (final p in pictures) {
      ops.addAll([{'insert': (await _ark.addPicture(p)).op}, const {'insert': '\n'}]);
    }
    if (ops.isEmpty) return;
    final r = Rich.ops(ops);
    await _ark.savePage(Ark.newId(), title: '', text: r.text, rich: r.kept, section: inbox);
  }

  /// Back to what was there before.
  void close() {
    final was = _now;
    _now = null;
    if (was?.small ?? false) Window.mine.large();
    notifyListeners();
    // On a phone back to the other app, unless he's there already.
    if (!const [AppLifecycleState.hidden, AppLifecycleState.paused].contains(WidgetsBinding.instance.lifecycleState)) _ark.native.away().ignore();
  }
}

/// Holds the page under a little window at the size it had, so nothing there
/// closes or moves while the window is small.
class Unmoved extends StatefulWidget {
  const Unmoved({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<Unmoved> createState() => _UnmovedState();
}

class _UnmovedState extends State<Unmoved> {
  MediaQueryData? _was;
  @override
  Widget build(BuildContext context) {
    final now = MediaQuery.of(context);
    if (!widget.on || _was == null) _was = now;
    final size = widget.on ? _was!.size : null;
    return MediaQuery(
      data: _was!,
      child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, minWidth: size?.width, maxWidth: size?.width, minHeight: size?.height, maxHeight: size?.height, child: TickerMode(enabled: !widget.on, child: widget.child))),
    );
  }
}

/// The box to write in. Nothing that's in Ark already is shown, so it's there
/// with the lock on too.
class CatchBox extends StatefulWidget {
  const CatchBox({super.key, required this.ark});
  final Ark ark;
  @override
  State<CatchBox> createState() => _CatchBoxState();
}

class _CatchBoxState extends State<CatchBox> with WidgetsBindingObserver {
  final _words = TextEditingController(), _focus = FocusNode();
  Catching get _catching => widget.ark.catching;
  Caught? _had;
  late final bool _small = _catching.now!.small;
  bool _busy = false, _kept = false;
  String? _wrong;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _catching.addListener(_more);
    _more();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _focus.requestFocus() : null);
  }

  void _more() {
    final c = _catching.now;
    if (c == null || identical(c, _had)) return;
    _had = c;
    if (c.words.isNotEmpty) _words.text = [_words.text.trim(), c.words].where((s) => s.isNotEmpty).join('\n\n');
    _words.selection = TextSelection.collapsed(offset: _words.text.length);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _catching.removeListener(_more);
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Left in the middle of it: then it's kept as it is.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _leave();
  }

  bool get _empty => _words.text.trim().isEmpty && (_had?.pictures ?? const []).isEmpty;
  void _leave() => _empty ? _close() : _keep();
  void _close() => _busy ? null : _catching.close();

  Future<void> _keep() async {
    if (_busy || _empty) return;
    setState(() {
      _busy = true;
      _wrong = null;
    });
    try {
      await _catching.keep(_words.text.trim(), _had!.pictures);
      if (!mounted) return;
      setState(() => _kept = true);
      await Future<void>.delayed(const Duration(milliseconds: 650));
      _busy = false;
      _catching.close();
    } catch (e) {
      _busy = false;
      if (mounted) setState(() => _wrong = plainly(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), pictures = _had?.pictures ?? const [], inset = MediaQuery.viewInsetsOf(context).bottom;
    final field = TextField(
      controller: _words,
      focusNode: _focus,
      enabled: !_busy,
      expands: _small,
      minLines: _small ? null : 4,
      maxLines: _small ? null : 9,
      textAlignVertical: TextAlignVertical.top,
      textCapitalization: TextCapitalization.sentences,
      keyboardType: TextInputType.multiline,
      style: TextStyle(fontSize: 17, height: 1.45, color: look.ink),
      decoration: const InputDecoration(hintText: 'What\'s on your mind?', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, contentPadding: EdgeInsets.zero),
      onChanged: (_) => setState(() {}),
    );
    final inside = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: _small ? MainAxisSize.max : MainAxisSize.min, children: [
      // Windows drags the little window by this strip, as it does the large one.
      SizedBox(
        height: _small ? 38 : 32,
        child: Row(children: [
          Icon(Icons.edit_rounded, size: 18, color: look.accent),
          const SizedBox(width: 8),
          Text('Quick note', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink)),
        ]),
      ),
      const SizedBox(height: 8),
      if (_small) Expanded(child: field) else Flexible(child: field),
      if (pictures.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SizedBox(
            height: 72,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final p in pictures) Padding(padding: const EdgeInsets.only(right: 8), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(p, width: 72, height: 72, cacheHeight: 216, fit: BoxFit.cover, errorBuilder: (_, _, _) => SizedBox.square(dimension: 72, child: Icon(Icons.image_outlined, color: look.quiet))))),
            ]),
          ),
        ),
      const SizedBox(height: 10),
      if (_wrong case final w?) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(w, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.error))),
      Row(children: [
        Expanded(
          child: AnimatedSwitcher(
            duration: takes(context, 200),
            child: Align(
              key: ValueKey(_kept),
              alignment: Alignment.centerLeft,
              child: Text(_kept ? 'Kept' : 'Goes to your Inbox', style: TextStyle(fontSize: 13.5, fontWeight: _kept ? FontWeight.w800 : FontWeight.w600, color: _kept ? look.accent : look.quiet)),
            ),
          ),
        ),
        TextButton(onPressed: _busy ? null : _close, child: Text(_empty ? 'Close' : 'Throw away')),
        const SizedBox(width: 6),
        FilledButton(onPressed: _busy || _empty ? null : _keep, child: _kept ? const Icon(Icons.check_rounded) : const Text('Keep')),
      ]),
    ]);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _leave, SingleActivator(LogicalKeyboardKey.enter, control: !Platform.isMacOS, meta: Platform.isMacOS): _keep},
      child: FocusScope(
        child: Material(
          color: _small ? look.card : Colors.black.withValues(alpha: .38),
          child: _small
              ? Padding(padding: const EdgeInsets.fromLTRB(18, 0, 14, 12), child: inside)
              : SafeArea(
                  child: AnimatedPadding(
                    duration: takes(context, 160),
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + inset),
                    child: Center(
                      child: TweenAnimationBuilder(
                        tween: Tween(begin: .96, end: 1.0),
                        duration: takes(context, 200),
                        curve: Curves.easeOutCubic,
                        builder: (context, v, child) => Transform.scale(scale: v, child: child),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Material(color: look.card, shape: Look.bend(26), child: Padding(padding: const EdgeInsets.fromLTRB(20, 14, 16, 14), child: inside)),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
