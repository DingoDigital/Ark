import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, ScrollDirection;
import 'package:flutter/services.dart';

import 'ark.dart';
import 'audio.dart' show clock;
import 'bubble.dart' show putInScroll;
import 'clouds.dart' show Whereabouts;
import 'ears.dart';
import 'follow.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'player.dart';
import 'reader/shelf.dart' show ShelfError;
import 'rich.dart';
import 'said.dart';
import 'sound.dart';
import 'vault/vault.dart' show VaultError;

const _red = Color(0xFFD04A52);

/// What one voice said in one go. Each word can be tapped and held.
class _Turn extends StatelessWidget {
  const _Turn({super.key, required this.said, required this.i, required this.now, this.lit = const {}, this.within, this.onWord, this.onHold, this.onVoice});
  final Said said;
  final int i;

  /// The word that's heard.
  final ValueListenable<(int, int)?> now;

  /// The words that were looked for.
  final Set<int> lit;

  /// While cutting: what's in between.
  final (Duration, Duration)? within;
  final ValueChanged<(int, int)>? onWord;
  final void Function((int, int), Offset)? onHold;
  final void Function(int who, Offset)? onVoice;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), t = said.turns[i], first = i == 0 || said.turns[i - 1].who != t.who, many = said.voices.length > 1;
    final starts = <int>[];
    var n = 0;
    for (final w in t.words) {
      starts.add(n);
      n += w.length + 1;
    }
    (int, int)? at(Offset p, BuildContext c) {
      RenderParagraph? find(RenderObject? o) {
        if (o is RenderParagraph) return o;
        RenderParagraph? r;
        o?.visitChildren((x) => r ??= find(x));
        return r;
      }

      final r = find(c.findRenderObject());
      if (r == null) return null;
      final to = r.getPositionForOffset(r.globalToLocal(p)).offset;
      var w = 0;
      while (w + 1 < starts.length && starts[w + 1] <= to) {
        w++;
      }
      return (i, w);
    }

    final tone = look.dot(1 + said.voices.toList().indexOf(t.who) % 6);
    return Padding(
      padding: EdgeInsets.fromLTRB(22, first && many ? 16 : 6, 22, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (first && many || i == 0 || t.at.first - said.turns[i - 1].at.first > 3000)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (first && many)
                Builder(builder: (c) => Tooltip(
                  message: 'Whose voice this is',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: onVoice == null ? null : () => onVoice!(i, (c.findRenderObject()! as RenderBox).localToGlobal(Offset((c.size?.width ?? 0) / 2, c.size?.height ?? 0))),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 5, 10, 5),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 11, height: 11, decoration: BoxDecoration(color: tone, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(said.nameOf(t.who), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: look.ink))),
                      ]),
                    ),
                  ),
                )),
              Text(clock(said.when((i, 0))), style: TextStyle(fontSize: 13, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
        Builder(
          builder: (c) => RawGestureDetector(
            gestures: {
              TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) => g
                ..onTapUp = (onWord == null ? null : (d) {
                  final w = at(d.globalPosition, c);
                  if (w != null) onWord!(w);
                })
                ..onSecondaryTapUp = (onHold == null ? null : (d) {
                  final w = at(d.globalPosition, c);
                  if (w != null) onHold!(w, d.globalPosition);
                })),
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(LongPressGestureRecognizer.new, (g) => g.onLongPressStart = (onHold == null ? null : (d) {
                  final w = at(d.globalPosition, c);
                  if (w == null) return;
                  HapticFeedback.selectionClick().ignore();
                  onHold!(w, d.globalPosition);
                })),
            },
            child: ValueListenableBuilder(
              valueListenable: _Only(now, i),
              builder: (context, int? on, _) => Text.rich(
                TextSpan(
                  style: TextStyle(fontSize: 18, height: 1.5, color: look.ink),
                  children: [
                    for (final (k, w) in t.words.indexed) ...[
                      TextSpan(text: w, style: TextStyle(
                        backgroundColor: k == on ? look.much : lit.contains(k) ? look.dot(1).withValues(alpha: .42) : null,
                        color: within == null || said.when((i, k)) >= within!.$1 && said.when((i, k)) < within!.$2 ? null : look.quiet.withValues(alpha: .45),
                      )),
                      if (k < t.words.length - 1) const TextSpan(text: ' '),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Of the word that's heard only what concerns one turn, so that the others
/// aren't drawn again at every word.
class _Only extends ValueNotifier<int?> {
  _Only(this.of, this.i) : super(_in(of.value, i));
  final ValueListenable<(int, int)?> of;
  final int i;
  static int? _in((int, int)? w, int i) => w?.$1 == i ? w!.$2 : null;
  void _look() => value = _in(of.value, i);
  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      of.addListener(_look);
      _look();
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) of.removeListener(_look);
  }
}

/// One recording: what's said in it, and hearing it.
class RecordingPage extends StatefulWidget {
  const RecordingPage({super.key, required this.ark, required this.id, this.words = ''});
  final Ark ark;
  final String id;

  /// What to look for in it from the start.
  final String words;
  @override
  State<RecordingPage> createState() => _RecordingPageState();
}

class _RecordingPageState extends State<RecordingPage> {
  Ark get ark => widget.ark;
  Player get _p => ark.player;
  late final _find = TextEditingController(text: widget.words);
  late bool _finding = widget.words.isNotEmpty;
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _now = ValueNotifier<(int, int)?>(null);

  /// The words go along with the sound, until somebody reads elsewhere.
  final _along = ValueNotifier(true);
  List<((int, int), int)> _hits = const [];
  int _hit = 0;
  (Duration, Duration)? _cut;
  bool _busy = false;

  Recorded? get _c => ark.clips.where((c) => c.id == widget.id).firstOrNull;
  bool get _open => _p.id == widget.id;
  Said? get _said => ark.scribe.now?.$1 == widget.id ? ark.scribe.now!.$2 : ark.saidIn(widget.id);
  Duration _length(Recorded c) => _open && _p.length > Duration.zero ? _p.length : c.length;

  @override
  void initState() {
    super.initState();
    _p.addListener(_heard);
    if (_finding) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _look() : null);
  }

  @override
  void dispose() {
    _p.removeListener(_heard);
    _find.dispose();
    _focus.dispose();
    _scroll.dispose();
    _now.dispose();
    _along.dispose();
    super.dispose();
  }

  void _heard() {
    final was = _now.value;
    _now.value = !_open || _p.ended ? null : _said?.at(_p.at);
    if (_now.value != null && was?.$1 != _now.value!.$1 && _along.value && _p.playing && _cut == null) _show(_now.value!.$1);
  }

  // Turns are as tall as their words, and only those in sight exist: it's gone
  // nearer in steps until the one that's meant is there.
  final _keys = <int, GlobalKey>{};
  void _show(int i, [int tries = 0]) {
    if (!mounted || !_scroll.hasClients) return;
    final there = _keys[i]?.currentContext;
    if (there != null) {
      Scrollable.ensureVisible(there, alignment: .25, duration: takes(context, 260), curve: Curves.easeOutCubic).ignore();
      return;
    }
    final here = [for (final e in _keys.entries) if (e.value.currentContext != null) e.key];
    if (tries > 24 || here.isEmpty) return;
    final p = _scroll.position, s = _said!;
    final near = here.reduce((a, b) => (a - i).abs() < (b - i).abs() ? a : b);
    var words = 0;
    for (var k = near < i ? near : i; k < (near < i ? i : near); k++) {
      words += s.turns[k].words.length + 8;
    }
    final wide = MediaQuery.sizeOf(context).width.clamp(200, 760) - 44;
    final by = words * 52.0 / wide * 27;
    _scroll.jumpTo((p.pixels + (near < i ? by : -by)).clamp(p.minScrollExtent, p.maxScrollExtent));
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _show(i, tries + 1))
      ..scheduleFrame();
  }

  Future<void> _do(FutureOr<String?> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? wrong;
    try {
      wrong = await work();
    } on VaultError catch (e) {
      wrong = e.message;
    } on ShelfError catch (e) {
      wrong = e.message;
    } catch (_) {
      wrong = 'That didn\'t work.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (wrong != null) say(context, wrong);
  }

  Future<void> _play(Recorded c, [Duration? from]) => _do(() {
        _along.value = true;
        // Before a word, or its beginning is missing.
        return ark.playClip(c, from: from);
      });

  void _look() {
    final s = _said, q = _find.text;
    setState(() {
      _hits = s == null ? const [] : s.find(q);
      // The one that's next after what's in sight would be nicer; the first is clearer.
      _hit = 0;
    });
    if (_hits.isNotEmpty) _to(0);
  }

  void _to(int n) {
    if (_hits.isEmpty) return;
    _along.value = false;
    setState(() => _hit = n % _hits.length);
    _show(_hits[_hit].$1.$1);
  }

  void _finds(bool on) {
    setState(() => _finding = on);
    if (on) {
      _focus.requestFocus();
    } else {
      _find.clear();
      _hits = const [];
    }
  }

  void _word(Recorded c, (int, int) w) {
    final at = _said!.when(w);
    final cut = _cut;
    if (cut == null) return _play(c, at < const Duration(milliseconds: 80) ? Duration.zero : at - const Duration(milliseconds: 80)).ignore();
    // While cutting, the end that's nearer goes there.
    final end = w.$2 + 1 < _said!.turns[w.$1].at.length ? _said!.when((w.$1, w.$2 + 1)) : w.$1 + 1 < _said!.turns.length ? _said!.when((w.$1 + 1, 0)) : _length(c);
    setState(() => _cut = (at - cut.$1).abs() < (end - cut.$2).abs() ? (at, cut.$2) : (cut.$1, end));
  }

  Future<void> _held(Recorded c, (int, int) w, Offset at) async {
    final s = _said!, t = s.turns[w.$1], word = t.words[w.$2];
    if (ark.scribe.going.containsKey(c.id)) return;
    await showOptions(context, at, [
      Opt(Icons.edit_outlined, 'Change "$word"', () async {
        final to = await askWords(context, 'What was said here?', had: word, yes: 'Change');
        if (to != null) await ark.sayIn(c.id, s.write(w, 1, to));
      }),
      if (w.$2 > 0) Opt(Icons.subdirectory_arrow_left_rounded, 'New paragraph from here', () => ark.sayIn(c.id, s.split(w))),
      Opt(Icons.person_outline_rounded, w.$2 == 0 ? 'Somebody else says this' : 'Somebody else, from here on', () async {
        final who = await _whom(s, t.who);
        if (who == null) return;
        final cut = s.split(w);
        await ark.sayIn(c.id, cut.belongs(w.$2 == 0 ? w.$1 : w.$1 + 1, who));
      }),
      null,
      if (_cuts(c)) Opt(Icons.content_cut_rounded, 'Cut from here', () => setState(() => _cut = (s.when(w), _length(c)))),
      Opt(Icons.copy_rounded, 'Copy the paragraph', () => copyWords(context, t.text)),
    ], title: word);
  }

  /// One of the other voices, or a new one.
  Future<int?> _whom(Said s, int not) async {
    final others = [for (final v in s.voices) if (v != not) v];
    if (others.isEmpty) return s.newVoice;
    return lift<int>(
      context: context,
      builder: (context) => SafeArea(child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 14, 8, 12), children: [
        const Padding(padding: EdgeInsets.fromLTRB(10, 0, 10, 8), child: Text('Who says it?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
        for (final v in others) Line(icon: Icons.person_outline_rounded, title: s.nameOf(v), onTap: () => Navigator.pop(context, v)),
        Line(icon: Icons.person_add_alt_rounded, title: 'Somebody new', onTap: () => Navigator.pop(context, s.newVoice)),
      ])),
    );
  }

  Future<void> _voice(Recorded c, int i, Offset at) async {
    final s = _said!, who = s.turns[i].who, name = s.nameOf(who);
    if (ark.scribe.going.containsKey(c.id)) return;
    await showOptions(context, at, [
      Opt(Icons.edit_outlined, 'Give this voice a name', () async {
        final to = await askWords(context, 'Who is this?', had: s.names[who] ?? '', hint: 'Name', yes: 'Keep');
        if (to != null) await ark.sayIn(c.id, s.called(who, to));
      }),
      Opt(Icons.person_outline_rounded, 'Somebody else says this', () async {
        final to = await _whom(s, who);
        if (to != null) await ark.sayIn(c.id, s.belongs(i, to));
      }),
      if (s.voices.length > 1)
        Opt(Icons.group_outlined, '$name is the same as…', () async {
          final to = await _whom(s, who);
          if (to != null) await ark.sayIn(c.id, s.belongs(i, to, all: true));
        }),
    ], title: name, under: true);
  }

  bool _cuts(Recorded c) => ark.sound.code != null && ark.clouds.where(c) == Whereabouts.here && _length(c) > const Duration(seconds: 2);

  Future<void> _keep(Recorded c, {required bool only}) => _do(() async {
        final (a, z) = _cut!;
        final all = _length(c);
        final keep = [if (only) (a, z) else ...[if (a > Duration.zero) (Duration.zero, a), if (z < all) (z, all)]];
        if (keep.isEmpty) return 'Nothing would be left.';
        if (_open && _p.playing) await _p.hold();
        final id = await ark.scribe.cut(c, keep, '${c.title.isEmpty ? 'Recording' : c.title}, cut');
        if (!mounted) return null;
        setState(() => _cut = null);
        final nav = Navigator.of(context);
        say(context, 'Kept as a new recording. This one stays as it was.', action: 'Open', onAction: () => nav.push(MaterialPageRoute<void>(builder: (_) => RecordingPage(ark: ark, id: id))).ignore());
        return null;
      });

  Future<void> _write(Recorded c) async {
    if (ark.clouds.where(c) == Whereabouts.elsewhere) return say(context, 'The sound is only on ${ark.nameOf(c.on)}. Open it there; the words then come here too.');
    if (!await bringEars(context, ark) || !mounted) return;
    if (!ark.vault.holds(c.file)) {
      final wrong = await ark.clouds.fetch(c, now: true);
      if (wrong != null) return mounted ? say(context, wrong) : null;
    }
    await ark.scribe.ask(c.id);
  }

  String _fileName(Recorded c, String type) => '${c.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim().isEmpty ? 'Recording' : c.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim()}.$type';

  Future<void> _study(Recorded c, Said s) => _do(() async {
        final id = Ark.newId(), go = Go.of(context);
        final rich = Rich([
          RichLine([], const {}, part: ClipPart(c.id)),
          for (final line in s.text().split('\n')) RichLine([if (line.isNotEmpty) Piece(line, const {})], const {}),
        ]);
        await ark.savePage(id, title: c.title, text: rich.text, rich: rich.kept, section: '');
        if (mounted) go.page(ark.study.page(id), id: id);
        return null;
      });

  List<Object?> _all(Recorded c) {
    final s = _said, here = ark.clouds.where(c) == Whereabouts.here, busy = ark.scribe.going.containsKey(c.id), words = s != null && !busy;
    return [
      Opt(Icons.edit_outlined, 'Rename', () async {
        final name = await askWords(context, 'Rename recording', had: c.title, hint: s?.title ?? '', yes: 'Rename');
        if (name != null) await ark.save([(kind: 'audio', id: c.id, fields: {'title': name})]);
      }),
      if (s?.title case final t? when words && !c.title.startsWith(t)) Opt(Icons.auto_awesome_outlined, 'Call it "$t"', () => ark.save([(kind: 'audio', id: c.id, fields: {'title': t})])),
      if (_cuts(c)) Opt(Icons.content_cut_rounded, 'Cut', () => setState(() => _cut = (Duration.zero, _length(c)))),
      null,
      Opt(Icons.history_edu_rounded, 'Put it in a study', () => putInScroll(context, ark, ClipPart(c.id))),
      if (words) Opt(Icons.article_outlined, 'Make a study of its words', () => _study(c, s)),
      if (words) Opt(Icons.copy_rounded, 'Copy the words', () => copyWords(context, s.text())),
      null,
      if (here && ark.native.shares) Opt(Icons.ios_share_rounded, 'Share the sound', () => _do(() async {
        await ark.native.share(_fileName(c, c.type), await ark.vault.file(c.file));
        return null;
      })),
      if (words) Opt(ark.native.shares ? Icons.ios_share_rounded : Icons.save_alt_rounded, ark.native.shares ? 'Share the words' : 'Save the words', () => _do(() async {
        final bytes = utf8.encode('${c.title}\n\n${s.text(times: true)}\n');
        ark.native.shares ? await ark.native.share(_fileName(c, 'txt'), bytes) : await ark.native.save(_fileName(c, 'txt'), bytes);
        return null;
      })),
      if (words && ark.ears.can && here) Opt(Icons.refresh_rounded, 'Listen again, afresh', () async {
        if (await ask(context, 'Write it down again?', 'Words you changed are written over. The names of voices stay.', yes: 'Write again')) await _write(c);
      }),
    ];
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: Listenable.merge([ark, ark.clouds, ark.scribe, ark.ears]),
        builder: (context, _) {
          final look = Look.of(context), c = _c, s = _said, far = ark.scribe.going[widget.id];
          if (c == null) return Scaffold(appBar: AppBar(), body: Center(child: Text('That recording was deleted.', style: TextStyle(color: look.quiet))));
          final cutting = _cut != null;
          return Scaffold(
            appBar: _finding
                ? AppBar(
                    automaticallyImplyLeading: false,
                    titleSpacing: 12,
                    title: SearchPill(hint: 'Find in this recording', controller: _find, focus: _focus, onChanged: (_) => _look(), onSubmitted: (_) => _to(_hit + 1)),
                    actions: [
                      if (_hits.isNotEmpty) ...[
                        Text('${_hit + 1}/${_hits.length}', style: TextStyle(fontSize: 14, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()])),
                        IconButton(tooltip: 'The one before', icon: const Icon(Icons.keyboard_arrow_up_rounded), onPressed: () => _to(_hit - 1 + _hits.length)),
                        IconButton(tooltip: 'The next', icon: const Icon(Icons.keyboard_arrow_down_rounded), onPressed: () => _to(_hit + 1)),
                      ] else if (_find.text.trim().isNotEmpty) Text('Not said', style: TextStyle(fontSize: 14, color: look.quiet)),
                      IconButton(tooltip: 'Done', icon: const Icon(Icons.close_rounded), onPressed: () => _finds(false)),
                    ],
                  )
                : AppBar(
                    title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.title.isEmpty ? 'No name' : c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
                      Text([dayName(c.made, DateTime.now()), whereItIs(ark, c)].where((s) => s.isNotEmpty).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: look.quiet)),
                    ]),
                    actions: [
                      if (s != null) IconButton(tooltip: 'Find in this recording', icon: const Icon(Icons.search_rounded), onPressed: () => _finds(true)),
                      IconButton(tooltip: c.star ? 'Not a favourite any more' : 'Favourite', icon: Icon(c.star ? Icons.star_rounded : Icons.star_border_rounded, color: c.star ? look.accent : null), onPressed: () => ark.save([(kind: 'audio', id: c.id, fields: {'star': !c.star})])),
                      OptButton(tooltip: 'More to do', all: () => _all(c)),
                    ],
                  ),
            body: Column(children: [
              if (far != null) _writing(look, c, far),
              Expanded(child: s == null || s.isEmpty ? _silent(look, c, far != null) : _words(look, c, s)),
              cutting ? _cutter(look, c) : _dock(look, c),
            ]),
          );
        },
      );

  Widget _writing(Look look, Recorded c, double far) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 10, 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(ark.scribe.now?.$1 == c.id ? 'Writing down what\'s said, ${(far * 100).round()}%' : 'Waiting for its turn', style: TextStyle(fontSize: 14, color: look.quiet)),
              const SizedBox(height: 6),
              ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: far, minHeight: 5, color: look.accent, backgroundColor: look.much)),
            ]),
          ),
          TextButton(onPressed: () => ark.scribe.cancel(c.id), child: const Text('Stop')),
        ]),
      );

  /// No words yet.
  Widget _silent(Look look, Recorded c, bool going) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(34, 20, 34, 20),
          child: Column(children: [
            const Porthole(),
            if (!going && (ark.ears.can || ark.ears.ready)) ...[
              const SizedBox(height: 16),
              Text(ark.scribe.wrong[c.id] ?? 'Ark can write down what\'s said: to read along, find a word, or make a study of it. It\'s done on this device, and for English.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)),
              const SizedBox(height: 14),
              FilledButton.icon(onPressed: () => _write(c), icon: const Icon(Icons.notes_rounded, size: 20), label: Text(ark.scribe.wrong.containsKey(c.id) ? 'Try again' : 'Write down the words')),
            ],
          ]),
        ),
      );

  Widget _words(Look look, Recorded c, Said s) {
    final lit = <int, Set<int>>{};
    for (final ((i, k), n) in _hits) {
      (lit[i] ??= {}).addAll([for (var j = 0; j < (n == 0 ? 1 : n); j++) k + j]);
    }
    _keys.removeWhere((i, _) => i >= s.turns.length);
    return Stack(children: [
      NotificationListener<UserScrollNotification>(
        onNotification: (n) {
          if (n.direction != ScrollDirection.idle && _p.playing) _along.value = false;
          return false;
        },
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.only(top: 4, bottom: 70),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: s.turns.length,
              itemBuilder: (_, i) => _Turn(key: _keys[i] ??= GlobalKey(), said: s, i: i, now: _now, lit: lit[i] ?? const {}, within: _cut, onWord: (w) => _word(c, w), onHold: (w, at) => _held(c, w, at).ignore(), onVoice: (i, at) => _voice(c, i, at).ignore()),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 12,
        child: ListenableBuilder(
          listenable: Listenable.merge([_along, _p.what]),
          builder: (_, _) => AnimatedSwitcher(
            duration: takes(context, 200),
            child: _along.value || !_open || !_p.playing ? const SizedBox.shrink() : Center(child: FilledButton.icon(style: FilledButton.styleFrom(elevation: 4), onPressed: () {
              _along.value = true;
              if (_now.value case final w?) _show(w.$1);
            }, icon: const Icon(Icons.my_location_rounded, size: 18), label: const Text('To what\'s heard'))),
          ),
        ),
      ),
    ]);
  }

  Widget _foot(Look look, List<Widget> all) => DecoratedBox(
        decoration: BoxDecoration(color: look.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(24)), border: Border(top: BorderSide(color: look.line))),
        child: SafeArea(top: false, child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 10), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: all))))),
      );

  Widget _dock(Look look, Recorded c) => _foot(look, [
        SeekWave(clip: c, player: _p, height: 52, onSeek: (d) => _play(c, d), marks: [if (_said case final s?) for (final (w, _) in _hits) if (w.$1 < s.turns.length && w.$2 < s.turns[w.$1].at.length) s.when(w)]),
        ListenableBuilder(
          listenable: _p,
          builder: (_, _) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final t in [_open && !_p.ended ? _p.at : Duration.zero, _length(c)]) Text(clock(t), style: TextStyle(fontSize: 13, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
        ListenableBuilder(
          listenable: _p.what,
          builder: (_, _) {
            final can = _open && !_p.ended, on = _open && _p.playing, there = ark.clouds.where(c);
            return Fits(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(width: 64, child: Center(child: SpeedPill(_p))),
              IconButton(tooltip: 'Back 10 seconds', iconSize: 30, icon: const Icon(Icons.replay_10_rounded), onPressed: can ? () => _p.seek(_p.at - const Duration(seconds: 10)) : null),
              const SizedBox(width: 10),
              Tooltip(
                message: on ? 'Pause' : 'Play',
                child: OnItsWay(clouds: ark.clouds, id: c.id, child: Material(
                  color: look.fill,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(onTap: () => _play(c), child: SizedBox.square(dimension: 62, child: Icon(there == Whereabouts.elsewhere ? Icons.devices_rounded : there == Whereabouts.cloud ? Icons.cloud_download_outlined : on ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 34, color: Colors.white))),
                )),
              ),
              const SizedBox(width: 10),
              IconButton(tooltip: 'On 10 seconds', iconSize: 30, icon: const Icon(Icons.forward_10_rounded), onPressed: can ? () => _p.seek(_p.at + const Duration(seconds: 10)) : null),
              SizedBox(width: 64, child: _said == null ? null : IconButton(tooltip: _p.skips ? 'Silence is passed over' : 'Pass over silence', isSelected: _p.skips, style: IconButton.styleFrom(backgroundColor: _p.skips ? look.some : null, foregroundColor: _p.skips ? look.accent : null), icon: const Icon(Icons.fast_forward_outlined), onPressed: () {
                _p.skip(!_p.skips);
                say(context, _p.skips ? 'Silence is passed over.' : 'Silence is played too.');
              })),
            ]));
          },
        ),
      ]);

  Widget _cutter(Look look, Recorded c) {
    final (a, z) = _cut!;
    final all = _length(c), whole = a == Duration.zero && z >= all;
    return _foot(look, [
      Row(children: [
        Expanded(child: Text('${clock(a)} to ${clock(z)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()]))),
        ListenableBuilder(listenable: _p.what, builder: (_, _) => IconButton(tooltip: _open && _p.playing ? 'Pause' : 'Hear it from here', icon: Icon(_open && _p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded), onPressed: () => _open && _p.playing ? _play(c) : _play(c, a))),
        IconButton(tooltip: 'Don\'t cut', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _cut = null)),
      ]),
      CutWave(clip: c, length: all, from: a, to: z, onChanged: (a, z) => setState(() => _cut = (a, z))),
      const SizedBox(height: 4),
      Text(_said == null ? 'Drag the two ends.' : 'Drag the two ends, or tap the words where it begins and ends.', style: TextStyle(fontSize: 13, color: look.quiet)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton(onPressed: _busy || whole ? null : () => _keep(c, only: true), child: Text(_busy ? 'Cutting…' : 'Keep only this')),
        OutlinedButton(onPressed: _busy || whole ? null : () => _keep(c, only: false), child: const Text('Take this out')),
      ]),
    ]);
  }
}

/// Smaller where there's no room, and in the middle.
class Fits extends StatelessWidget {
  const Fits({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(child: FittedBox(fit: BoxFit.scaleDown, child: child));
}

/// Asks once for what it takes to hear words, and fetches it. True once it's here.
Future<bool> bringEars(BuildContext context, Ark ark) async {
  final e = ark.ears;
  if (e.ready) return true;
  if (e.coming == null) {
    if (!await ask(context, 'Words from speech', 'For that Ark needs to fetch ${(Ears.size / 1e6).round()} MB, once. After that it works without a connection: no sound and no word leaves your device for it. It understands English.', yes: 'Fetch it')) return false;
  }
  if (!context.mounted) return false;
  final done = e.fetch();
  final here = await lift<bool>(
    context: context,
    builder: (context) => _Fetching(ark: ark, done: done),
  );
  return here ?? false;
}

class _Fetching extends StatefulWidget {
  const _Fetching({required this.ark, required this.done});
  final Ark ark;
  final Future<bool> done;
  @override
  State<_Fetching> createState() => _FetchingState();
}

class _FetchingState extends State<_Fetching> {
  @override
  void initState() {
    super.initState();
    widget.ark.ears.addListener(_look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted || !widget.ark.ears.ready) return;
    widget.ark.ears.removeListener(_look);
    Navigator.pop(context, true);
  }

  @override
  void dispose() {
    widget.ark.ears.removeListener(_look);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListenableBuilder(
          listenable: widget.ark.ears,
          builder: (context, _) {
            final e = widget.ark.ears, look = Look.of(context), far = e.coming;
            return Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Words from speech', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(far != null ? 'Coming, ${(far * Ears.size / 1e6).round()} of ${(Ears.size / 1e6).round()} MB. You can go on meanwhile; if it breaks off, it goes on from there.' : e.wrong, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)),
                const SizedBox(height: 14),
                if (far != null) ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: far, minHeight: 8, color: look.accent, backgroundColor: look.much)),
                const SizedBox(height: 14),
                Wrap(spacing: 8, children: [
                  if (far == null) FilledButton(onPressed: () => e.fetch().ignore(), child: const Text('Try again')) else OutlinedButton(onPressed: () {
                    e.halt();
                    Navigator.pop(context, false);
                  }, child: const Text('Stop')),
                  TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Close')),
                ]),
              ]),
            );
          },
        ),
      );
}

/// How loud the last few seconds were.
class Levels extends StatelessWidget {
  const Levels(this.tape, {super.key, this.height = 46, this.step = 7});
  final Tape tape;
  final double height, step;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ExcludeSemantics(child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _Levels([...tape.levels], tape.now == Taping.paused ? look.quiet : look.accent, look.much, step))));
  }
}

class _Levels extends CustomPainter {
  const _Levels(this.all, this.ink, this.quiet, this.step);
  final List<double> all;
  final Color ink, quiet;
  final double step;
  @override
  void paint(Canvas canvas, Size size) {
    final n = (size.width / step).floor(), w = step * 4 / 7;
    for (var i = 0; i < n; i++) {
      final at = all.length - n + i, l = at < 0 ? 0.0 : all[at], h = w + l * (size.height - w);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(i * step + step / 2, size.height / 2), width: w, height: h), Radius.circular(w / 2)), Paint()..color = at < 0 ? quiet : ink);
    }
  }

  @override
  bool shouldRepaint(_Levels old) => true;
}

Future<void> _stop(BuildContext context, Ark ark, {void Function(String id)? onKept}) async {
  final id = ark.tape.id, of = ark.tape.of, wrong = await ark.tape.stop();
  if (!context.mounted) return;
  wrong != null ? say(context, wrong) : say(context, of.isEmpty ? 'The recording is kept in Audio.' : 'Kept in "$of", and in Audio.', action: onKept == null ? null : 'Open', onAction: onKept == null ? null : () => onKept(id));
}

/// All of the recording that's being made, with the words as they're said.
class RecorderPage extends StatefulWidget {
  const RecorderPage({super.key, required this.ark});
  final Ark ark;
  @override
  State<RecorderPage> createState() => _RecorderPageState();
}

class _RecorderPageState extends State<RecorderPage> {
  final _scroll = ScrollController(), _none = ValueNotifier<(int, int)?>(null);
  Ark get ark => widget.ark;
  bool _down = true;

  @override
  void initState() {
    super.initState();
    final full = ark.tape.full;
    WidgetsBinding.instance.addPostFrameCallback((_) => full.value++);
    ark.tape.addListener(_gone);
  }

  /// It was stopped elsewhere, or by itself.
  void _gone() {
    if (ark.tape.going || _left || !mounted) return;
    _left = true;
    Navigator.maybePop(context);
  }

  bool _left = false;

  @override
  void dispose() {
    ark.tape.removeListener(_gone);
    final full = ark.tape.full;
    WidgetsBinding.instance.addPostFrameCallback((_) => full.value--);
    _scroll.dispose();
    _none.dispose();
    super.dispose();
  }

  void _toEnd() {
    if (_down && _scroll.hasClients && mounted) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: 'Smaller, and go on with something else', icon: const Icon(Icons.close_fullscreen_rounded, size: 21), onPressed: () => Navigator.maybePop(context)),
          title: ListenableBuilder(listenable: ark.tape, builder: (_, _) => Text(ark.tape.of.isEmpty ? 'Recording' : ark.tape.of, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ),
        body: ListenableBuilder(
          listenable: ark.tape,
          builder: (context, _) {
            final look = Look.of(context), t = ark.tape, held = t.now == Taping.paused, saving = t.now == Taping.saving || !t.going, s = t.said, low = MediaQuery.sizeOf(context).height < 480;
            WidgetsBinding.instance.addPostFrameCallback((_) => _toEnd());
            final soon = t.soon;
            return SafeArea(
              top: false,
              child: Column(children: [
                Semantics(
                  label: held ? 'Paused' : saving ? 'Saving' : 'Recording',
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(held ? Icons.pause_rounded : Icons.fiber_manual_record_rounded, size: 20, color: held ? look.quiet : _red),
                    const SizedBox(width: 10),
                    Text(clock(t.length), style: TextStyle(fontSize: low ? 28 : 46, height: 1.2, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()])),
                  ]),
                ),
                Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: Padding(padding: const EdgeInsets.fromLTRB(22, 6, 22, 10), child: Levels(t, height: low ? 30 : 64)))),
                Expanded(
                  child: s.isEmpty && soon.isEmpty
                      ? Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 34), child: _noWords(look, t)))
                      : NotificationListener<UserScrollNotification>(
                          onNotification: (n) {
                            _down = _scroll.position.pixels > _scroll.position.maxScrollExtent - 40;
                            return false;
                          },
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: ListView.builder(
                                controller: _scroll,
                                padding: const EdgeInsets.only(bottom: 24),
                                itemCount: s.turns.length + (soon.isEmpty ? 0 : 1),
                                itemBuilder: (_, i) => i < s.turns.length ? _Turn(said: s, i: i, now: _none) : Padding(padding: const EdgeInsets.fromLTRB(22, 6, 22, 4), child: Text(soon, style: TextStyle(fontSize: 18, height: 1.5, color: look.quiet))),
                              ),
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(22, 8, 22, low ? 8 : 20),
                  child: Fits(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox(width: 120, child: Center(child: TextButton(onPressed: saving ? null : () => throwAway(context, ark), child: const Text('Throw away')))),
                    Tooltip(
                      message: held ? 'Go on' : 'Pause',
                      child: Material(
                        color: held ? _red : look.some,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(onTap: saving ? null : () => (held ? t.on() : t.hold()).ignore(), child: SizedBox.square(dimension: 76, child: Icon(held ? Icons.mic_rounded : Icons.pause_rounded, size: 36, color: held ? Colors.white : look.accent))),
                      ),
                    ),
                    SizedBox(width: 120, child: Center(child: FilledButton(onPressed: saving ? null : () => _stop(context, ark).ignore(), child: Text(saving ? 'Saving…' : 'Keep')))),
                  ])),
                ),
              ]),
            );
          },
        ),
      );

  Widget _noWords(Look look, Tape t) {
    final style = TextStyle(fontSize: 15, height: 1.45, color: look.quiet);
    if (t.writes) return Text('What\'s said appears here.', textAlign: TextAlign.center, style: style);
    if (!ark.ears.can || ark.ears.ready) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ark.ears,
      builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(ark.ears.coming != null ? 'What it takes to write down words is coming, ${(ark.ears.coming! * 100).round()}%. This recording can be written down once it\'s kept.' : 'Ark can also write down what\'s said, on this device.', textAlign: TextAlign.center, style: style),
        if (ark.ears.coming == null) TextButton(onPressed: () => bringEars(context, ark).ignore(), child: const Text('Turn that on')),
      ]),
    );
  }
}

Future<void> throwAway(BuildContext context, Ark ark) async {
  if (await ask(context, 'Throw this recording away?', 'What was recorded so far is lost.', yes: 'Throw away', no: 'Go on recording')) await ark.tape.drop();
}

/// The recording that's being made, in a small window over whatever else is
/// done meanwhile. It can be dragged out of the way; tapped it's the whole screen.
class TapeBox extends StatefulWidget {
  const TapeBox({super.key, required this.ark, required this.away, required this.onFull, required this.onKept});
  final Ark ark;

  /// The page that's open shows it already.
  final bool away;
  final VoidCallback onFull;
  final ValueChanged<String> onKept;
  @override
  State<TapeBox> createState() => _TapeBoxState();
}

class _TapeBoxState extends State<TapeBox> {
  /// From the corner at the bottom right; over the bar an editor has there.
  static const _rest = Offset(12, 78);
  Offset _at = _rest;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([widget.ark.tape.full, GoingNow(widget.ark.tape)]),
        builder: (context, _) {
          final t = widget.ark.tape, show = t.going && !widget.away && t.full.value == 0;
          return AnimatedSwitcher(
            duration: takes(context, 220),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .9, end: 1.0).animate(a), alignment: Alignment.bottomRight, child: child)),
            child: !show ? const SizedBox.shrink() : LayoutBuilder(key: const ValueKey('tape'), builder: (context, box) => Stack(children: [
              Positioned(
                right: _at.dx.clamp(6, (box.maxWidth - 240).clamp(6, 9999)),
                bottom: _at.dy.clamp(6, (box.maxHeight - 64).clamp(6, 9999)),
                child: GestureDetector(
                  dragStartBehavior: DragStartBehavior.down,
                  onPanUpdate: (d) => setState(() => _at = Offset((_at.dx - d.delta.dx).clamp(6, (box.maxWidth - 240).clamp(6, 9999)), (_at.dy - d.delta.dy).clamp(6, (box.maxHeight - 64).clamp(6, 9999)))),
                  child: RepaintBoundary(child: _pill(context, t)),
                ),
              ),
            ])),
          );
        },
      );

  Widget _pill(BuildContext context, Tape t) {
    final look = Look.of(context);
    return Material(
      color: look.card,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: look.dark ? .7 : .35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28), side: BorderSide(color: look.much)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onFull,
        child: ListenableBuilder(
          listenable: t,
          builder: (context, _) {
            final held = t.now == Taping.paused, saving = t.now == Taping.saving || !t.going;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Semantics(
                  button: true,
                  label: '${held ? 'Paused' : 'Recording'}, ${clock(t.length)}. Show all of it',
                  excludeSemantics: true,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(held ? Icons.pause_rounded : Icons.fiber_manual_record_rounded, size: 14, color: held ? look.quiet : _red),
                    const SizedBox(width: 7),
                    Text(saving ? 'Saving…' : clock(t.length), textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()])),
                    const SizedBox(width: 10),
                    SizedBox(width: 48, child: Levels(t, height: 26, step: 6)),
                  ]),
                ),
                IconButton(tooltip: held ? 'Go on' : 'Pause', icon: Icon(held ? Icons.mic_rounded : Icons.pause_rounded, color: held ? _red : null), onPressed: saving ? null : () => (held ? t.on() : t.hold()).ignore()),
                IconButton(tooltip: 'Stop and keep', icon: const Icon(Icons.stop_rounded), onPressed: saving ? null : () => _stop(context, widget.ark, onKept: widget.onKept).ignore()),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// Only whether it's going, not how loud it is.
class GoingNow extends ValueNotifier<bool> {
  GoingNow(this.tape) : super(tape.going);
  final Tape tape;
  void _look() => value = tape.going;
  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) tape.addListener(_look);
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) tape.removeListener(_look);
  }
}
