import 'dart:io';

import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'bible_looks.dart';
import 'daily_page.dart';
import 'backups.dart';
import 'chapter.dart' show BibleOffer, pickBible;
import 'audio.dart' show megabytes;
import 'library.dart' show addFile, dropFile;
import 'desktop.dart';
import 'history.dart';
import 'joining.dart';
import 'find_setting.dart';
import 'follow.dart';
import 'go.dart' show Go;
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'speed.dart';
import 'update.dart';
import 'window.dart';
import 'reader/article.dart';
import 'reader/words.dart';
import 'reading.dart';
import 'study.dart' show Mark;
import 'version.dart';
import 'welcome.dart';
import 'writing.dart' show ToolOrder, toolsUnder;
import 'zones.dart';


/// Every choice, in groups: a list on a phone, side by side on a wide window.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.ark});
  final Ark ark;
  @override
  State<SettingsPage> createState() => SettingsPageState();
}

class SettingsPageState extends State<SettingsPage> {
  Room _at = Room.jw;
  String? _spot;
  int _turn = 0;
  final _words = TextEditingController(), _scroll = ScrollController();
  Ark get ark => widget.ark;

  /// Something is being looked for.
  bool get deeper => _words.text.isNotEmpty;
  void clear() => setState(_words.clear);

  /// As it's found each time Settings is opened: the list, from its top.
  void home() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _words.clear();
      _at = Room.jw;
      _spot = null;
      _turn++;
    });
  }

  @override
  void dispose() {
    _words.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Widget _page(BuildContext context, Room r) => switch (r) {
        Room.jw => Backups(ark: ark),
        Room.devices => _devices(context),
        Room.safety => Safekeeping(ark: ark, more: _security(context)),
        Room.look => _look(context),
        Room.reading => _reading(context),
        Room.notes => _editor(context),
        Room.downloads => _Kept(ark: ark),
        Room.updates => _updates(context),
        Room.about => _about(context),
      };

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  late final _news = Listenable.merge([ark, ark.steps, ark.words, ark.updates, ark.evening]);
  Widget _group(Room r, [String? spot]) => Spot(title: spot, child: Follow(to: _news, builder: (context, _) => _page(context, r)));

  void _open(Room r, bool wide, [String? spot]) {
    if (!wide) return _push(Scaffold(appBar: AppBar(title: Text(r.title)), body: _group(r, spot)));
    setState(() {
      _at = r;
      _spot = spot;
      _turn++;
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), wide = box.maxWidth >= 800, cramped = box.maxWidth < 420 && MediaQuery.textScalerOf(context).scale(10) > 14, right = wide ? 4.0 : 14.0;
        final list = Scaffold(
          appBar: AppBar(title: const Big('Settings')),
          body: ListenableBuilder(
            listenable: ark.updates,
            builder: (context, _) => ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(0, 2, 0, 24), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
              Padding(
                padding: EdgeInsets.fromLTRB(14, 0, right, 14),
                child: TextField(contextMenuBuilder: wordMenu, 
                  controller: _words,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  onSubmitted: (t) => switch (findSettings(t).firstOrNull) { final s? => _open(s.room, wide, s.title), _ => null },
                  style: TextStyle(fontSize: 16, color: look.ink),
                  decoration: InputDecoration(
                    hintText: 'Search settings',
                    filled: true,
                    fillColor: look.card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    prefixIcon: Icon(Icons.search_rounded, color: look.quiet),
                    suffixIcon: _words.text.isEmpty ? null : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded, size: 20), onPressed: clear),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: look.edged ? BorderSide(color: look.line) : BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: look.edged ? BorderSide(color: look.line) : BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: look.accent, width: 1.5)),
                  ),
                ),
              ),
              if (_words.text.trim().isNotEmpty)
                FoundSettings(typed: _words.text, margin: EdgeInsets.fromLTRB(14, 0, right, 16), onOpen: (s) => _open(s.room, wide, s.title))
              else ...[
                if (ark.updates.newer != null || ark.updates.behind != null) Padding(padding: EdgeInsets.fromLTRB(14, 0, right, 14), child: UpdateCard(updates: ark.updates)),
                for (final part in const [[Room.jw, Room.devices, Room.safety], [Room.look, Room.reading, Room.notes], [Room.downloads, Room.updates, Room.about]])
                  Group(indent: 64, margin: EdgeInsets.fromLTRB(14, 0, right, 14), children: [
                    for (final r in part)
                      ColoredBox(
                        color: wide && _at == r ? look.some : look.some.withValues(alpha: 0),
                        child: Line(
                          icon: r.icon,
                          tone: r.tone,
                          title: r.title,
                          under: cramped ? null : r != Room.updates ? r.under : ark.updates.newer != null ? '${ark.updates.newer!.name} is out' : 'You have Ark $appVersion',
                          end: wide ? null : Icon(Icons.chevron_right_rounded, color: look.quiet.withValues(alpha: .7)),
                          onTap: () => _open(r, wide),
                        ),
                      ),
                  ]),
              ],
            ]),
          ),
        );
        if (!wide) return list;
        return Row(children: [
          SizedBox(width: 330, child: list),
          Expanded(child: Scaffold(appBar: AppBar(title: Text(_at.title)), body: Swap(from: .985, align: Alignment.topCenter, child: KeyedSubtree(key: ValueKey((_at, _turn)), child: _group(_at, _spot))))),
        ]);
      });

  static Widget _panel(List<Widget> children) => Group(margin: const EdgeInsets.fromLTRB(12, 0, 12, 14), children: [for (final c in children) Padding(key: c.key, padding: const EdgeInsets.symmetric(vertical: 3), child: c)]);

  Widget _look(BuildContext context) {
    final look = Look.of(context), now = ark.choice('palette', 'Lilac');
    return Narrow(children: [
      _panel([
        Pick<ThemeMode?>(title: 'Light or dark', under: ark.sunset ? _sun() : 'Automatic does what this device does', chosen: ark.sunset ? null : ark.theme, all: const [(ThemeMode.system, 'Automatic'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark'), (null, 'Sunset')], onPick: (m) => m == null ? ark.followSun() : ark.setTheme(m)),
        _switch('Evening light', 'Less blue. It grows slowly warmer before sunset and goes after sunrise. Only while Ark is light.', 'warm', false),
        if (ark.evening.warms) _Sized(title: 'How warm', under: ark.sunset ? 'At its warmest' : 'At its warmest. ${_sun()}', value: ark.evening.strength, min: .2, max: 1, steps: 8, show: (v) => '${(v * 100).round()}%', onMove: (v) => ark.evening.trying = v, onEnd: (v) async {
          await ark.choose('warmth', v);
          ark.evening.trying = null;
        }),
        if (ark.sunset || ark.evening.warms) Line(icon: Icons.location_city_rounded, title: 'Sunset in', under: ark.evening.city == null || !zones.containsKey(ark.evening.city) ? 'Choose a city near you' : ark.choice('sun city', '').isEmpty ? '${cityName(ark.evening.city!)}, from this device\'s time zone' : cityName(ark.evening.city!), end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => _push(_Cities(ark: ark))),
        _Sized(title: 'Size of the app', under: 'Menus and buttons. The text you read has its own size, in Reading.', value: ark.appSize, min: .85, max: 1.4, steps: 11, show: (v) => '${(v * 100).round()}%', onEnd: (v) => ark.choose('app size', v)),
        Pick(title: 'Movement', chosen: ark.moves, all: const [(true, 'On'), (false, 'Off')], onPick: (v) => ark.choose('moves', v)),
        if (Platform.isAndroid) Pick(title: 'Smoothness', under: '60 spares the battery', chosen: ark.fast, all: const [(true, 'Fastest'), (false, '60 Hz')], onPick: ark.setFast),
        if (ark.native.phone) SpeedLine(ark: ark),
      ]),
      _panel([
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 10), child: Text('Colour', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink))),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            for (final name in Look.tints.keys)
              Semantics(
                button: true,
                selected: ark.tint == name,
                label: name,
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => ark.choose('tint', name),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: Look.named(now, dark: look.dark, tint: name).fill, border: Border.all(width: 3, color: ark.tint == name ? look.ink : Colors.transparent)),
                        child: ark.tint == name ? const Icon(Icons.check_rounded, size: 20, color: Colors.white) : null,
                      ),
                      const SizedBox(height: 4),
                      SizedBox(width: 58, child: Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: look.ink))),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        ]),
      ]),
      _panel([
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 10), child: Text('Style', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink))),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Wrap(spacing: 12, runSpacing: 12, children: [
            for (final name in Look.names)
              () {
                final l = Look.named(name, dark: look.dark, tint: ark.tint), on = now == name;
                return Semantics(
                  button: true,
                  selected: on,
                  label: name,
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => ark.choose('palette', name),
                    child: Container(
                      width: 150,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(width: on ? 2.5 : 1, color: on ? look.accent : look.line)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            height: 84,
                            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Container(width: 24, color: l.rail, alignment: Alignment.topCenter, padding: const EdgeInsets.only(top: 12), child: Container(width: 14, height: 9, decoration: BoxDecoration(color: l.railOn, borderRadius: BorderRadius.circular(5)))),
                              Expanded(
                                child: Container(
                                  color: l.page,
                                  padding: const EdgeInsets.all(10),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                    Row(children: [for (final c in [l.fill, l.some, l.some]) Expanded(child: Container(height: 16, margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(l.shape.$3 / 3))))]),
                                    const SizedBox(height: 8),
                                    Expanded(child: Container(margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(color: l.card, borderRadius: BorderRadius.circular(l.shape.$1 / 3), border: l.edged ? Border.all(color: l.line) : null))),
                                  ]),
                                ),
                              ),
                            ]),
                          ),
                        ),
                        Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 2), child: Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink))),
                      ]),
                    ),
                  ),
                );
              }(),
          ]),
        ),
        ]),
      ]),
    ]);
  }

  /// When the sun sets today where he is.
  String _sun() {
    final t = ark.evening.today;
    if (t == null) return ark.evening.city == null ? 'From seven to seven, until a city is chosen.' : 'The sun doesn\'t rise or set there today.';
    String at(DateTime d) => MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(d), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    return 'Sunset today at ${at(t.set)}, sunrise at ${at(t.rise)}.';
  }

  /// How it will look, right above what changes it.
  Widget _sample(String words, TextStyle style, {List<Mark> marks = const [], Color? colour}) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Panel(colour: colour, child: MarkedText(block: Block(BlockKind.text, runs: [Run(words)]), style: style, marks: marks, count: Count.usual)),
      );

  Widget _reading(BuildContext context) {
    final look = Look.of(context), c = ark.counting, box = ark.boxScale;
    return Narrow(children: [
      _sample('This is how words look while you read, with a highlight on some of them so you can see that too.', TextStyle(fontFamily: ark.face, fontSize: ark.letters, height: ark.spacing, color: look.ink, letterSpacing: 0), marks: const [Mark(2, 0, 0, 0, 9, 15)]),
      _panel([
        _Sized(title: 'Size of the text', under: 'The Bible and publications', value: ark.textSize, min: 14, max: 34, steps: 20, show: (v) => '${v.round()}', onEnd: (v) => ark.choose('letters', v)),
        Pick(title: 'Space between lines', chosen: ark.spacing, all: const [(1.35, 'Snug'), (1.5, 'Normal'), (1.75, 'Airy')], onPick: (v) => ark.choose('spacing', v)),
        Pick(title: 'Letters', chosen: ark.face, all: const [(serif, 'Gentium'), (sans, 'Noto'), (round, 'Nunito')], onPick: (v) => ark.choose('face', v)),
        Line(icon: Icons.wb_sunny_outlined, title: 'Daily reading', under: ark.daily.plan == null ? 'Set a pace, and keep your place' : 'Your plan, and the days you read', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => openDaily(context, ark)),
        Line(icon: Icons.translate_rounded, title: 'Read the Bible in', under: ark.bibleName(ark.bibleCode), end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => pickBible(context, ark)),
        Pick(title: 'Keep the screen on', under: 'While you read or write, after the last touch', chosen: ark.awake.minutes, all: const [(0, 'No'), (10, '10 minutes'), (30, '30 minutes'), (120, '2 hours')], onPick: (v) => ark.choose('awake', v).then((_) => ark.awake.look())),
        if (c.of > 0)
          Line(
            icon: Icons.border_color_rounded,
            title: 'Highlights on the words',
            under: c.placed == c.of ? 'All ${c.of} in the Bible fit its text.' : '${c.placed} of ${c.of} in the Bible fit its text. The rest show as a small bar under the verse.',
          ),
      ]),
      const Heading('The Bible'),
      _panel([
        Pick(title: 'When a book is opened', under: BibleLook.of(ark).under, chosen: BibleLook.of(ark), all: [for (final l in BibleLook.values) (l, l.title)], onPick: (v) => ark.choose('bible look', v.index)),
        ...bibleSwitches(ark, look),
      ]),
      const Heading('Verse and quote boxes'),
      _panel([
        _Sized(title: 'Size of the box', under: 'What opens when you tap a scripture or publication', value: box, min: .75, max: 2, steps: 25, show: (v) => '${(v * 100).round()}%', onEnd: (v) => ark.choose('box scale', (v * 20).round() / 20)),
        Line(icon: Icons.chat_bubble_outline_rounded, title: 'Bible in the box', under: ark.boxCode.isEmpty ? 'The same as you read in' : ark.bibleName(ark.boxCode), end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => pickBible(context, ark, box: true)),
        Line(icon: Icons.open_in_full_rounded, title: 'Try it', under: 'Opens John 3:16', onTap: () => Go.of(context).open(ark.cites('John 3:16').first)),
      ]),
      if (ark.bible == null) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: BibleOffer(ark: ark)),
    ]);
  }

  Widget _editor(BuildContext context) {
    final look = Look.of(context), own = ark.choice('note face', '');
    return Narrow(children: [
      _sample('This is how a note looks beside the text, and how it looks while you write it.', noteWords(ark.noteFace, ark.noteLetters * .9, look), colour: look.paper(3)),
      _panel([
        Pick(title: 'Letters of notes', chosen: own, all: const [('', 'As I read'), (serif, 'Gentium'), (sans, 'Noto'), (round, 'Nunito')], onPick: (v) => ark.choose('note face', v)),
        _Sized(title: 'Size of notes', under: 'Next to the size of the text you read', value: ark.choice('note size', 1.0), min: .8, max: 1.4, steps: 12, show: (v) => '${(v * 100).round()}%', onEnd: (v) => ark.choose('note size', (v * 20).round() / 20)),
      ]),
      const Heading('New ones'),
      _panel([
        _colour('Colour of a new note', 'On highlighted words it has the highlight\'s', 'note colour', 0),
        _colour('Colour of a new sticky note', 'Each can still be changed', 'sticky colour', 1),
      ]),
      const Heading('Where things stand'),
      _panel([
        Line(title: 'Order of the buttons', under: 'Which come first over the keyboard', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => _push(ToolOrder(ark: ark))),
        Pick(title: 'Notes on a verse', under: 'On a wide window', chosen: ark.notesBeside, all: const [(true, 'Beside the text'), (false, 'Under it')], onPick: (v) => ark.choose('beside', v)),
        Pick(title: 'Formatting buttons', chosen: toolsUnder(context, ark), all: const [(false, 'Above'), (true, 'Below')], onPick: (v) => ark.choose('tools below', v)),
        Pick(title: 'Width of a study', under: 'How much of a wide window it takes', chosen: ark.choice('sheet', 'Full'), all: const [('Full', 'Full'), ('Medium', 'Medium'), ('Narrow', 'Narrow')], onPick: (v) => ark.choose('sheet', v)),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text('References under a note', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          subtitle: Text('A list of the scriptures and publications in it. Folded or open, they stay as you last left them.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
          value: ark.bubbles,
          onChanged: ark.setBubbles,
        ),
        if (Platform.isWindows)
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 18),
            title: Text('Quick note from anywhere', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
            subtitle: Text('Ctrl+Alt+A in any program, while Ark is running. It goes to your Inbox.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
            value: ark.choice('quick key', true),
            onChanged: (v) {
              final can = Window.mine.quick(v) || !v;
              ark.choose('quick key', v && can);
              if (!can) say(context, 'Another program has Ctrl+Alt+A already.');
            },
          ),
      ]),
      const Heading('Spelling'),
      _panel([
        _switch('Check spelling', 'A red line. Every English is right: colour and color.', 'spelling', true),
        if (ark.choice('spelling', true)) _switch('Correct it by itself', 'Only where there\'s no doubt. Undo puts it back.', 'fix spelling', false),
        _switch('Check grammar', 'A blue line, for a few plain mistakes', 'grammar', true),
        if (ark.choice('grammar', true)) _switch('Correct that by itself too', 'Such as i to I, and could of to could have', 'fix grammar', false),
        Line(icon: Icons.spellcheck_rounded, title: 'My dictionary', under: '${ark.words.mine.length == 1 ? '1 word' : '${ark.words.mine.length} words'} of your own, ${ark.words.learned} learned from the Bible and publications', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => _push(MyWords(ark: ark))),
      ]),
    ]);
  }

  Widget _colour(String title, String under, String name, int usual) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 6, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.of(context).ink)),
            Text(under, style: TextStyle(fontSize: 14, color: Look.of(context).quiet)),
          ]),
          Dots(chosen: ark.choice(name, usual), none: true, onPick: (c) => ark.choose(name, c)),
        ]),
      );

  Widget _switch(String title, String under, String name, bool usual) => SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18),
        title: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.of(context).ink)),
        subtitle: Text(under, style: TextStyle(fontSize: 14, height: 1.4, color: Look.of(context).quiet)),
        value: ark.choice(name, usual),
        onChanged: (v) => ark.choose(name, v),
      );

  Widget _devices(BuildContext context) {
    final look = Look.of(context), mine = ark.primary == ark.vault.device;
    return Narrow(children: [
      _panel([
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text('Keep them in step', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          subtitle: Text(ark.syncing ? ark.syncState : 'Encrypted before it leaves this device. The server can\'t read any of it.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
          value: ark.syncing,
          onChanged: ark.setSync,
        ),
        Line(icon: Icons.add_to_home_screen_rounded, title: 'Add a device', onTap: () async {
          if (ark.lock && !await confirmOwner('Add a device')) return;
          if (!ark.syncing) await ark.setSync(true);
          if (mounted) _push(AddDevice(ark: ark));
        }),
      ]),
      _panel([
        _Name(ark: ark),
        Line(
          icon: Icons.star_outline_rounded,
          title: 'Main device',
          under: mine ? 'This one. Its JW Library decides the bookmarks.' : '${ark.primary == null ? 'None yet' : ark.nameOf(ark.primary!)}. Its JW Library decides the bookmarks.',
          end: mine ? null : TextButton(onPressed: ark.becomePrimary, child: const Text('Use this one')),
        ),
      ]),
    ]);
  }

  List<Widget> _security(BuildContext context) {
    final look = Look.of(context);
    return [
      const Heading('Lock and key'),
      _panel([
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text('Lock Ark', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          subtitle: Text('Asks for your fingerprint, face or PIN', style: TextStyle(fontSize: 14, color: look.quiet)),
          value: ark.lock,
          onChanged: (on) async {
            // Only on once it's certain it can be opened again.
            if (await confirmOwner(on ? 'Lock Ark with this' : 'Stop locking Ark')) return ark.setLock(on);
            if (context.mounted) say(context, 'Nothing changed. This device needs a PIN, fingerprint or face set up first.');
          },
        ),
        if (ark.lock) Pick(title: 'Lock when I\'ve been away', chosen: ark.lockAfter, all: const [(0, 'At once'), (60, '1 minute'), (300, '5 minutes'), (1800, '30 minutes')], onPick: (v) => ark.choose('lock after', v)),
        Line(icon: Icons.key_rounded, title: 'Recovery key', under: 'Print it or write it down once. It\'s the only way back if this device is lost.', onTap: () async {
          if (ark.lock && !await confirmOwner('Show the key')) return;
          if (mounted) _push(KeyPage(ark: ark));
        }),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 30),
        child: Text('Everything in Ark is encrypted on this device and on its way to your others. The files you make for JW Library are not: JW Library couldn\'t read them. Delete them once they\'re restored.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet)),
      ),
    ];
  }

  Widget _updates(BuildContext context) => Narrow(children: [
        if (ark.updates.newer != null || ark.updates.behind != null) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: UpdateCard(updates: ark.updates)),
        _panel([
          Line(icon: Icons.sailing_rounded, title: 'Ark $appVersion', under: Platform.isWindows ? 'For Windows' : Platform.isIOS ? 'For iPhone and iPad' : 'For Android'),
          UpdateLine(updates: ark.updates),
        ]),
      ]);

  Widget _about(BuildContext context) => Narrow(children: [
        _panel([
          Line(title: 'Not made by or connected with Jehovah\'s Witnesses', under: 'Bible and publication text comes straight from jw.org to this device, for you to read. Ark never passes it on.'),
          if (Platform.isWindows) Line(title: 'What the keyboard does', under: 'Also with F1', end: const Icon(Icons.chevron_right_rounded), onTap: () => showKeys(context)),
          Line(title: 'Licences', end: const Icon(Icons.chevron_right_rounded), onTap: () => showLicensePage(context: context, applicationName: 'Ark', applicationVersion: appVersion)),
        ]),
      ]);
}

/// The city whose sunset Ark goes by.
class _Cities extends StatefulWidget {
  const _Cities({required this.ark});
  final Ark ark;
  @override
  State<_Cities> createState() => _CitiesState();
}

class _CitiesState extends State<_Cities> {
  String _typed = '';
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), e = widget.ark.evening, now = widget.ark.choice('sun city', '');
    final all = [for (final c in cities) if (c.toLowerCase().replaceAll('_', ' ').contains(_typed.trim().toLowerCase())) c];
    void pick(String c) => widget.ark.choose('sun city', c).then((_) => context.mounted ? Navigator.of(context).pop() : null);
    return Scaffold(
      appBar: AppBar(title: const Whole(Text('Sunset in'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView.builder(
            itemCount: all.length + 2,
            itemBuilder: (context, i) => i == 0
                ? Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: TextField(contextMenuBuilder: wordMenu, onChanged: (t) => setState(() => _typed = t), decoration: const InputDecoration(hintText: 'A large city near you', prefixIcon: Icon(Icons.search_rounded))))
                : i == 1
                    ? Line(icon: now.isEmpty ? Icons.check_rounded : Icons.schedule_rounded, title: 'As this device\'s time zone', under: e.zone == null ? null : cityName(e.zone!), onTap: () => pick(''))
                    : Line(title: cityName(all[i - 2]), under: all[i - 2].split('/').first, end: all[i - 2] == now ? Icon(Icons.check_rounded, color: look.accent) : null, onTap: () => pick(all[i - 2])),
          ),
        ),
      ),
    );
  }
}

/// One choice out of a few, on a line of its own.
class Pick<T> extends StatelessWidget {
  const Pick({super.key, required this.title, this.under, required this.chosen, required this.all, required this.onPick});
  final String title;
  final String? under;
  final T chosen;
  final List<(T, String)> all;
  final ValueChanged<T> onPick;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 16, runSpacing: 8, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          if (under != null) Text(under!, style: TextStyle(fontSize: 14, color: look.quiet)),
        ]),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final (v, name) in all) Pill(name, on: v == chosen, onTap: () => onPick(v))]),
      ]),
    );
  }
}

/// A size, chosen by sliding.
class _Sized extends StatefulWidget {
  // Its own key: it holds a value, and one may come in above another.
  _Sized({required this.title, required this.under, required this.value, required this.min, required this.max, required this.steps, required this.show, required this.onEnd, this.onMove}) : super(key: ValueKey(title));
  final String title, under;
  final double value, min, max;
  final int steps;
  final String Function(double) show;
  final ValueChanged<double> onEnd;
  final ValueChanged<double>? onMove;
  @override
  State<_Sized> createState() => _SizedState();
}

class _SizedState extends State<_Sized> {
  late double _now = widget.value;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(widget.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink))), Text(widget.show(_now), style: TextStyle(fontWeight: FontWeight.w700, color: look.accent))]),
        Text(widget.under, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
        Slider(padding: const EdgeInsets.symmetric(vertical: 14), min: widget.min, max: widget.max, divisions: widget.steps, label: widget.show(_now), semanticFormatterCallback: widget.show, value: _now.clamp(widget.min, widget.max), onChanged: (v) {
          setState(() => _now = v);
          widget.onMove?.call(v);
        }, onChangeEnd: widget.onEnd),
      ]),
    );
  }
}

/// This device's name, changed right where it's shown.
class _Name extends StatefulWidget {
  const _Name({required this.ark});
  final Ark ark;
  @override
  State<_Name> createState() => _NameState();
}

class _NameState extends State<_Name> {
  late final _words = TextEditingController(text: widget.ark.deviceName);
  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _save() {
    final t = _words.text.trim();
    if (t.isNotEmpty && t != widget.ark.deviceName) widget.ark.rename(t);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
      child: Focus(
        onFocusChange: (on) => on ? null : _save(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('This device\'s name', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          const SizedBox(height: 8),
          TextField(contextMenuBuilder: wordMenu, 
          controller: _words,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (_) => _save(),
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink),
          decoration: InputDecoration(isDense: true, filled: true, fillColor: look.soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
          ),
        ]),
      ),
    );
  }
}

/// How much of jw.org's text is kept here.
class _Kept extends StatefulWidget {
  const _Kept({required this.ark});
  final Ark ark;
  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  int? _bytes;
  @override
  void initState() {
    super.initState();
    _look();
  }

  void _look() => widget.ark.shelf.kept().then((n) => mounted ? setState(() => _bytes = n) : null, onError: (_) {});

  @override
  Widget build(BuildContext context) {
    final ark = widget.ark, look = Look.of(context);
    return Narrow(children: [
      const Heading('Bibles'),
      SettingsPageState._panel([
        for (final c in ark.keptBibles) Line(icon: Icons.menu_book_rounded, title: ark.bibleName(c), under: c == ark.bibleCode ? 'You read in this one' : c == ark.boxCode ? 'In the verse box' : 'On this device', end: TextButton(onPressed: () => ark.dropBible(c), child: const Text('Remove'))),
        if (ark.keptBibles.isEmpty) Line(title: 'None yet', under: 'About 16 MB each, from jw.org'),
        Line(icon: Icons.add_rounded, title: 'Get another', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => pickBible(context, ark)),
      ]),
      const Heading('My files'),
      SettingsPageState._panel([
        for (final f in ark.own) Line(icon: Icons.description_outlined, title: f.name, under: megabytes(f.size), end: TextButton(onPressed: () => dropFile(context, ark, f), child: const Text('Remove'))),
        if (ark.own.isEmpty) const Line(title: 'None yet', under: 'What jw.org doesn\'t offer. Encrypted, only on this device, and never cleared.'),
        Line(icon: Icons.upload_file_rounded, title: 'Add a file', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => addFile(context, ark)),
      ]),
      const Heading('Publications'),
      SettingsPageState._panel([
        Line(
          title: _bytes == null ? 'Looking…' : '${(_bytes! / 1e6).toStringAsFixed(1)} MB kept',
          under: 'What you open is kept, so it opens again without a connection.',
          end: TextButton(
            onPressed: () async {
              ark.delve.stop(); // or it would all come again
              await ark.shelf.clear();
              _look();
            },
            child: const Text('Clear'),
          ),
        ),
        Pick(title: 'Room for it', under: 'What was read longest ago goes first', chosen: ark.room, all: const [(100, '100 MB'), (300, '300 MB'), (1000, '1 GB')], onPick: (v) => ark.setRoom(v).then((_) => _look())),
      ]),
    ]);
  }
}

/// Words that are right because he says so, the same on every device.
class MyWords extends StatefulWidget {
  const MyWords({super.key, required this.ark});
  final Ark ark;
  @override
  State<MyWords> createState() => _MyWordsState();
}

class _MyWordsState extends State<MyWords> {
  final _word = TextEditingController();
  Ark get ark => widget.ark;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  void _add() {
    final all = [for (final w in _word.text.split(RegExp(r'[\s,;]+'))) if (RegExp(r"^[\p{L}'’-]{2,}$", unicode: true).hasMatch(w)) w];
    if (all.isEmpty) return say(context, 'That isn\'t a word.');
    _word.clear();
    for (final w in all) {
      ark.ownWord(w);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Whole(Text('My dictionary'))),
        body: SafeArea(
          top: false,
          child: Follow(
            to: ark.words,
            builder: (context, _) {
              final look = Look.of(context), mine = ark.words.mine;
              return Narrow(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                  child: TextField(contextMenuBuilder: wordMenu, 
                    controller: _word,
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    decoration: InputDecoration(hintText: 'Add a word', suffixIcon: IconButton(tooltip: 'Add', icon: const Icon(Icons.add_rounded), onPressed: _add)),
                  ),
                ),
                if (mine.isEmpty && ark.words.ignored.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: Text('Nothing here yet. While writing, tap a word with a red line to add it.', style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)))
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final w in mine)
                        Pill(w, onClose: () {
                          ark.ownWord(w, on: false);
                          say(context, '"$w" taken out.', action: 'Undo', onAction: () => ark.ownWord(w));
                        }),
                    ]),
                  ),
                if (ark.words.ignored case final left when left.isNotEmpty) ...[
                  Padding(padding: const EdgeInsets.fromLTRB(16, 20, 16, 8), child: Text('Ignored on this device', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final w in left)
                        Pill(w, onClose: () {
                          ark.ignoreWord(w, on: false);
                          say(context, '"$w" is checked again.', action: 'Undo', onAction: () => ark.ignoreWord(w));
                        }),
                    ]),
                  ),
                ],
              ]);
            },
          ),
        ),
      );
}
