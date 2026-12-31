import 'dart:math';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'daily.dart';
import 'follow.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'reader/bible.dart';
import 'study.dart';

/// Daily reading: today's chapters, the days it was done, and where it leads.

/// A day that was read is lit, like the sun behind the boat.
const _sun = [Color(0xFFFAD389), Color(0xFFF2A26E)], _onSun = Color(0xFF4A2B1E);
BoxDecoration sunlit({BorderRadius? round}) => BoxDecoration(
      shape: round == null ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: round,
      gradient: const LinearGradient(colors: _sun, begin: Alignment.topCenter, end: Alignment.bottomCenter),
    );

const _week = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'], _weekLong = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
String _date(DateTime d, DateTime now) => '${d.day} ${monthNames[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';
String _count(int n, String one) => n == 1 ? '1 $one' : '$n ${one}s';

/// Today in a few words: what's to be read, or that it's done.
String dailyHead(Daily d, {bool open = false}) => d.finished
    ? 'All of it is read'
    : d.doneToday
        ? 'Done for today'
        : d.resting
            ? switch (d.weekOf(d.today)) { null => 'The meeting\'s Bible reading', [] => 'No reading this week', _ => 'Ready for the meeting' }
            : Chapters.names(open ? d.open : d.portion, d.bible);

/// What comes after it.
String _then(Daily d) => d.resting && d.weekOf(d.today) == null
    ? 'Ark doesn\'t have this week\'s yet'
    : d.next.isEmpty
        ? 'The next week\'s isn\'t out yet'
        : 'Next: ${Chapters.names(d.next, d.bible)}';

void openDaily(BuildContext context, Ark ark) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DailyPage(ark: ark)));

/// Reads on at the first chapter that's still open.
void readOn(BuildContext context, Daily d) {
  final to = d.open.firstOrNull ?? d.next.firstOrNull;
  if (to != null) Go.of(context).verse(Chapters.all[to].$1, Chapters.all[to].$2);
}

Future<void> _finish(BuildContext context, Ark ark, List<int> some) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  await ark.markRead(some);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(ark.daily.finished ? 'You\'ve read all of it.' : ark.daily.doneToday ? 'Done for today.' : 'Marked as read.'),
      duration: const Duration(seconds: 6),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () => ark.markRead(some, on: false)),
    ));
}

/// The last seven days as small suns.
class WeekLights extends StatelessWidget {
  const WeekLights(this.d, {super.key, this.size = 22});
  final Daily d;
  final double size;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      label: '${[for (var i = 0; i < 7; i++) if (d.lit(dayAfter(d.today, -i)) == Lit.whole) i].length} of the last 7 days read',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 6; i >= 0; i--)
          () {
            final day = dayAfter(d.today, -i), lit = d.lit(day);
            return Container(
              width: size,
              height: size,
              margin: EdgeInsets.only(left: i == 6 ? 0 : 5),
              alignment: Alignment.center,
              decoration: lit == Lit.whole ? sunlit() : BoxDecoration(shape: BoxShape.circle, color: lit == Lit.some ? _sun[0].withValues(alpha: .35) : look.some.withValues(alpha: .6), border: i == 0 ? Border.all(color: _sun[1], width: 1.6) : null),
              child: Text(_week[day.weekday - 1][0], textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size * .48, height: 1, fontWeight: FontWeight.w800, color: lit == Lit.whole ? _onSun : look.quiet)),
            );
          }(),
      ]),
    );
  }
}

/// On the front page, once there's a plan.
class DailyCard extends StatelessWidget {
  const DailyCard({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) {
    final d = ark.daily, look = Look.of(context);
    if (d.plan == null) return const SizedBox.shrink();
    final done = d.doneToday || d.finished || d.resting, title = dailyHead(d, open: true);
    return Panel(
      key: const ValueKey('daily card'),
      padding: const EdgeInsets.fromLTRB(20, 16, 14, 14),
      onTap: () => openDaily(context, ark),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(d.weekly ? 'Reading for the meeting' : 'Daily reading', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.quiet)),
          WeekLights(d),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Morph(
              child: Column(key: ValueKey(title), crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 23, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
                Text(d.finished ? 'Begin again, or something else?' : done ? _then(d) : 'About ${d.minutes(d.open)} min', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.5, color: look.quiet)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          if (d.resting && !d.doneToday && !(d.weekOf(d.today)?.isNotEmpty ?? false))
            Icon(Icons.chevron_right_rounded, color: look.quiet)
          else if (done)
            Arrive(child: Container(width: 44, height: 44, decoration: sunlit(), child: const Icon(Icons.check_rounded, color: _onSun)))
          else ...[
            IconButton(tooltip: 'Mark as read', onPressed: () => _finish(context, ark, d.open), icon: Icon(Icons.check_circle_outline_rounded, color: look.accent, size: 27)),
            FilledButton(onPressed: () => readOn(context, d), child: const Text('Read')),
          ],
        ]),
      ]),
    );
  }
}

/// At the foot of a chapter that belongs to today's reading.
class DailyFoot extends StatelessWidget {
  const DailyFoot({super.key, required this.ark, required this.book, required this.chapter});
  final Ark ark;
  final int book, chapter;
  @override
  Widget build(BuildContext context) {
    final d = ark.daily, me = Chapters.at(book, chapter), look = Look.of(context), at = d.portion.indexOf(me);
    // Reading ahead, once today's is done.
    final ahead = at < 0 && (d.doneToday || d.resting) && d.next.contains(me);
    if (at < 0 && !ahead) return const SizedBox.shrink();
    final read = d.isRead(me), rest = [for (final c in d.open) if (c != me) c], next = rest.where((c) => c > me).firstOrNull ?? rest.firstOrNull;
    void on() => Go.of(context).verse(Chapters.all[next!].$1, Chapters.all[next].$2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 22, 0, 8),
      child: Panel(
        key: const ValueKey('daily foot'),
        padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 10, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ahead ? 'Reading ahead' : d.doneToday ? 'Done for today' : 'Today\'s reading', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink)),
            Text(ahead ? 'Then it\'s done for next time' : d.doneToday ? _then(d) : d.portion.length == 1 ? 'Only this chapter' : 'Chapter ${at + 1} of ${d.portion.length}', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
          ]),
          if (ahead)
            FilledButton.icon(icon: const Icon(Icons.check_rounded, size: 20), onPressed: () => ark.markRead([me]), label: const Text('Mark as read'))
          else if (d.doneToday)
            Arrive(child: Container(width: 44, height: 44, decoration: sunlit(), child: const Icon(Icons.check_rounded, color: _onSun)))
          else if (read)
            FilledButton(onPressed: on, child: Text('On to ${Chapters.name(next!, d.bible)}'))
          else
            FilledButton.icon(
              icon: const Icon(Icons.check_rounded, size: 20),
              onPressed: () async {
                if (next == null) return _finish(context, ark, [me]);
                on();
                await ark.markRead([me]);
              },
              label: Text(next == null ? 'Done for today' : 'Read, on to ${Chapters.name(next, d.bible)}'),
            ),
        ]),
      ),
    );
  }
}

class DailyPage extends StatelessWidget {
  const DailyPage({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final d = ark.daily, p = d.plan;
          if (p == null) {
            return Scaffold(appBar: AppBar(title: const Whole(Text('Daily reading'))), body: PlanForm(ark: ark, onDone: (p) => ark.setPlan(p)));
          }
          void change() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (context) => Scaffold(appBar: AppBar(title: const Whole(Text('Your plan'))), body: PlanForm(ark: ark, had: p, onDone: (p) {
                ark.setPlan(p);
                Navigator.of(context).pop();
              }))));
          final today = _Today(ark: ark, d: d, onChange: change), days = _Days(ark: ark), ahead = d.finished ? null : d.weekly ? (d.coming.isEmpty ? null : _Coming(d)) : _Ahead(d: d), bell = ark.reminder.possible ? _Bell(ark: ark) : null;
          return Scaffold(
            appBar: AppBar(title: const Whole(Text('Daily reading')), actions: [
              Tops([
                IconButton(tooltip: 'Your plan', icon: const Icon(Icons.tune_rounded), onPressed: change),
                More([(Icons.delete_outline_rounded, 'Stop the plan', () => _stop(context, p))]),
              ]),
            ]),
            body: LayoutBuilder(builder: (context, box) {
              const gap = SizedBox(height: 14, width: 14);
              final wide = box.maxWidth >= 820 && MediaQuery.textScalerOf(context).scale(10) < 14;
              return Narrow(width: wide ? 1080 : 620, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: wide
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [today, gap, ?ahead, if (ahead != null && bell != null) gap, ?bell])),
                          gap,
                          Expanded(child: days),
                        ])
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [today, gap, days, gap, ?ahead, if (ahead != null && bell != null) gap, ?bell]),
                ),
              ]);
            }),
          );
        },
      );

  Future<void> _stop(BuildContext context, Plan p) async {
    final messenger = ScaffoldMessenger.of(context);
    await ark.setPlan(null);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: const Text('The plan is off. The days you read are kept.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => ark.setPlan(p))));
  }
}

class _Today extends StatelessWidget {
  const _Today({required this.ark, required this.d, required this.onChange});
  final Ark ark;
  final Daily d;
  final VoidCallback onChange;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), p = d.plan!, quiet = TextStyle(fontSize: 14, height: 1.45, color: look.quiet), rest = !p.on(d.today) && !d.doneToday && !d.resting && !(d.weekly && dayKey(d.meetingAfter(d.today)) == dayKey(d.today));
    final head = dailyHead(d), known = !d.weekly || d.weekOf(d.today) != null, week = d.weekly ? d.weekOf(d.today) ?? const <int>[] : const <int>[];
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(rest ? 'Today is a day off. Read on if you like.' : 'Today, ${_weekLong[d.today.weekday - 1]}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.quiet)),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Morph(child: Text(key: ValueKey(head), head, style: TextStyle(fontFamily: serif, fontSize: 28, height: 1.2, fontWeight: FontWeight.w700, color: look.ink)))),
          if (d.doneToday || d.finished || d.resting && week.isNotEmpty) Arrive(child: Container(width: 46, height: 46, decoration: sunlit(), child: const Icon(Icons.check_rounded, color: _onSun))),
        ]),
        if (d.finished) ...[
          const SizedBox(height: 6),
          Text('From ${Chapters.name(p.from, d.bible)} to ${Chapters.name(p.to, d.bible)}.', style: quiet),
        ] else ...[
          const SizedBox(height: 4),
          Text(!known ? (ark.askingMeetings ? 'Getting this week\'s chapters from jw.org …' : 'Ark needs jw.org once to know this week\'s chapters.') : d.doneToday || d.resting ? _then(d) : 'About ${d.minutes(d.open)} min${d.open.length < d.portion.length ? ' left' : ''}', style: quiet),
          if (p.until case final u? when p.much == Much.until && daysTo(d.today, u) < 0) Text('The date you had set, ${_date(u, d.today)}, is past. It goes on with three chapters a day until you set another.', style: quiet),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final c in d.portion) _Chapter(ark: ark, d: d, chapter: c)]),
        ],
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          if (d.finished)
            FilledButton(onPressed: onChange, child: const Text('Begin again'))
          else if (!known)
            OutlinedButton.icon(onPressed: ark.askingMeetings ? null : () => ark.learnMeetings(now: true), icon: const Icon(Icons.refresh_rounded, size: 19), label: const Text('Try again'))
          else if (d.doneToday || d.resting)
            OutlinedButton.icon(onPressed: d.next.isEmpty ? null : () => readOn(context, d), icon: const Icon(Icons.menu_book_rounded, size: 19), label: const Text('Read ahead'))
          else ...[
            FilledButton.icon(onPressed: () => readOn(context, d), icon: const Icon(Icons.menu_book_rounded, size: 19), label: const Text('Read')),
            OutlinedButton.icon(onPressed: () => _finish(context, ark, d.open), icon: const Icon(Icons.check_rounded, size: 19), label: const Text('I\'ve read it')),
          ],
        ]),
        if (!d.weekly || week.isNotEmpty) ...[const SizedBox(height: 18), Sail(d.part), const SizedBox(height: 4)],
        if (d.weekly) ...[
          if (week.isNotEmpty)
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
              Text('This week: ${Chapters.names(week, d.bible)}', style: quiet),
              Text(dayKey(d.meetingAfter(d.today)) == dayKey(d.today) ? 'Meeting today' : 'Meeting on ${_weekLong[p.meeting! - 1]}', style: quiet),
            ]),
        ] else Row(children: [
          Expanded(child: Text(Chapters.bookName(Chapters.all[p.from].$1, d.bible), style: quiet)),
          Text('${d.part > 0 && d.part < .01 ? 'under 1' : (d.part * 100).floor()}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: look.accent)),
          Expanded(child: Text(Chapters.bookName(Chapters.all[p.to].$1, d.bible), textAlign: TextAlign.end, style: quiet)),
        ]),
      ]),
    );
  }
}

/// A chapter of today's: the circle marks it, the name opens it.
class _Chapter extends StatelessWidget {
  const _Chapter({required this.ark, required this.d, required this.chapter});
  final Ark ark;
  final Daily d;
  final int chapter;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), read = d.isRead(chapter), name = Chapters.name(chapter, d.bible);
    return AnimatedContainer(
      duration: takes(context, 200),
      decoration: BoxDecoration(color: read ? _sun[0].withValues(alpha: look.dark ? .22 : .38) : look.soft, borderRadius: BorderRadius.circular(22)),
      child: Material(
        type: MaterialType.transparency,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
            checked: read,
            label: name,
            child: InkResponse(
              radius: 22,
              onTap: () => ark.markRead([chapter], on: !read),
              child: SizedBox(width: 42, height: 42, child: Swap(child: Icon(read ? Icons.check_circle_rounded : Icons.circle_outlined, key: ValueKey(read), size: 23, color: read ? _sun[1] : look.quiet))),
            ),
          ),
          Flexible(child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => Go.of(context).verse(Chapters.all[chapter].$1, Chapters.all[chapter].$2),
            child: Padding(padding: const EdgeInsets.fromLTRB(2, 10, 16, 10), child: Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink))),
          )),
        ]),
      ),
    );
  }
}

/// The way there: the boat is as far along as the reading.
class Sail extends StatelessWidget {
  const Sail(this.part, {super.key});
  final double part;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: part),
          duration: takes(context, 900),
          curve: Curves.easeInOutCubic,
          builder: (context, v, _) => CustomPaint(size: const Size(double.infinity, 40), painter: _Sailing(v, look.accent, look.line, look.dark ? look.much : Colors.white)),
        ),
      ),
    );
  }
}

class _Sailing extends CustomPainter {
  const _Sailing(this.part, this.colour, this.ahead, this.sail);
  final double part;
  final Color colour, ahead, sail;
  @override
  void paint(Canvas canvas, Size s) {
    // The boat stays whole at either end.
    final at = 15 + (s.width - 30) * part, y = s.height - 8;
    double sea(double x) => y + sin(x / 10) * 1.8;
    void water(double from, double to, Color c, double w) {
      final p = Path()..moveTo(from, sea(from));
      for (var x = from; x < to; x += 2) {
        p.lineTo(x, sea(x));
      }
      canvas.drawPath(
          p..lineTo(to, sea(to)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..color = c);
    }

    water(2, s.width - 2, ahead, 2.5);
    water(2, at, colour, 3);
    canvas
      ..save()
      ..translate(at, sea(at))
      ..rotate((sea(at + 4) - sea(at - 4)) / 9)
      ..scale(1.4);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeJoin = StrokeJoin.round
      ..color = colour;
    for (final (of, fill) in [
      (const [Offset(0, -17), Offset(-8, -5), Offset(0, -3)], Color.lerp(sail, colour, .28)!),
      (const [Offset(0, -17), Offset(8, -5), Offset(0, -3)], sail),
      (const [Offset(-12, -7), Offset(-6, 0), Offset(6, 0), Offset(12, -7), Offset(0, -3)], Color.lerp(sail, colour, .14)!),
    ]) {
      final p = Path()..addPolygon(of, true);
      canvas
        ..drawPath(p, Paint()..color = fill)
        ..drawPath(p, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Sailing old) => old.part != part || old.colour != colour || old.sail != sail || old.ahead != ahead;
}

/// The days that were read, a month at a time.
class _Days extends StatefulWidget {
  const _Days({required this.ark});
  final Ark ark;
  @override
  State<_Days> createState() => _DaysState();
}

class _DaysState extends State<_Days> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int _way = 1;
  void _go(int by) => setState(() {
        _way = by;
        _month = DateTime(_month.year, _month.month + by);
      });

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), d = widget.ark.daily, now = d.today, last = DateTime(now.year, now.month), n = d.inMonth(_month), run = d.run, best = d.longest;
    final first = MaterialLocalizations.of(context).firstDayOfWeekIndex; // 0 is Sunday
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const SizedBox(width: 8),
          Expanded(child: Text('${monthNames[_month.month - 1]}${_month.year == now.year ? '' : ' ${_month.year}'}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink))),
          IconButton(tooltip: 'Month before', icon: const Icon(Icons.chevron_left_rounded), onPressed: () => _go(-1)),
          IconButton(tooltip: 'Next month', icon: const Icon(Icons.chevron_right_rounded), onPressed: _month.isBefore(last) ? () => _go(1) : null),
        ]),
        const SizedBox(height: 4),
        Row(children: [for (var i = 0; i < 7; i++) Expanded(child: Text(_week[(first + 6 + i) % 7][0], textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.quiet)))]),
        const SizedBox(height: 6),
        GestureDetector(
          onHorizontalDragEnd: (e) {
            final v = e.primaryVelocity ?? 0;
            if (v > 200) _go(-1);
            if (v < -200 && _month.isBefore(last)) _go(1);
          },
          child: AnimatedSize(
            duration: grows(context, 220),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: takes(context, 220),
              switchInCurve: Curves.easeOutCubic,
              layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [for (final b in before) Positioned(key: b.key, top: 0, left: 0, right: 0, child: b), ?now]),
              transitionBuilder: (child, a) => FadeTransition(opacity: a, child: SlideTransition(position: a.drive(Tween(begin: Offset(child.key == ValueKey(_month) ? .08 * _way : 0, 0), end: Offset.zero)), child: child)),
              child: Column(key: ValueKey(_month), children: [
                for (final row in _rows(first))
                  Row(children: [for (final (i, day) in row.indexed) Expanded(child: day == null ? const SizedBox(height: 44) : _day(context, look, d, day, i > 0 ? row[i - 1] : null, i < 6 ? row[i + 1] : null))]),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            [
              n == 0 ? 'Days you finish your reading light up' : '${_count(n, 'day')} in ${monthNames[_month.month - 1]}',
              if (run > 1) '$run in a row now',
              if (best > run && best > 1) 'your longest was $best',
            ].join(', '),
            style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet),
          ),
        ),
      ]),
    );
  }

  List<List<DateTime?>> _rows(int first) {
    final lead = (_month.weekday % 7 - first) % 7, many = DateTime(_month.year, _month.month + 1, 0).day;
    return [for (var r = 0; r * 7 < lead + many; r++) [for (var i = 0; i < 7; i++) switch (r * 7 + i - lead + 1) { final n when n >= 1 && n <= many => DateTime(_month.year, _month.month, n), _ => null }]];
  }

  Widget _day(BuildContext context, Look look, Daily d, DateTime day, DateTime? before, DateTime? after) {
    final lit = d.lit(day), today = day == d.today, later = day.isAfter(d.today), full = lit == Lit.whole;
    bool with_(DateTime? o) => full && o != null && d.lit(o) == Lit.whole;
    final band = Color.lerp(look.card, _sun[0], look.dark ? .28 : .45)!, off = later || d.plan != null && !d.plan!.on(day) && lit == Lit.none;
    return Semantics(
      button: !later,
      label: '${day.day} ${monthNames[day.month - 1]}, ${full ? 'read' : lit == Lit.some ? 'partly read' : later ? '' : 'not read'}',
      excludeSemantics: true,
      onTap: later ? null : () => _open(day),
      child: InkResponse(
        onTap: later ? null : () => _open(day),
        radius: 24,
        child: SizedBox(
          height: 44,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            // Days in a row hold together.
            if (with_(before)) Positioned(left: -.5, right: 0, top: 8, bottom: 8, child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: .5, child: ColoredBox(color: band))),
            if (with_(after)) Positioned(left: 0, right: -.5, top: 8, bottom: 8, child: FractionallySizedBox(alignment: Alignment.centerRight, widthFactor: .5, child: ColoredBox(color: band))),
            AnimatedContainer(
              duration: takes(context, 260),
              width: 34,
              height: 34,
              decoration: full ? sunlit() : BoxDecoration(shape: BoxShape.circle, color: lit == Lit.some ? _sun[0].withValues(alpha: .4) : null, border: today ? Border.all(color: _sun[1], width: 2) : null),
            ),
            Text('${day.day}', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3), style: TextStyle(fontSize: 14.5, fontWeight: full || today ? FontWeight.w800 : FontWeight.w600, color: full ? _onSun : off ? look.quiet.withValues(alpha: .55) : look.ink)),
          ]),
        ),
      ),
    );
  }

  Future<void> _open(DateTime day) => lift<void>(
        context: context,
        width: 440,
        builder: (context) => Follow(
          to: widget.ark,
          builder: (context, _) {
            final ark = widget.ark, d = ark.daily, look = Look.of(context), its = d.on(day), full = d.lit(day) == Lit.whole, today = day == d.today, more = today ? d.open : d.plan == null || day.isBefore(d.plan!.begun) ? const <int>[] : d.next;
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${_weekLong[day.weekday - 1]}, ${_date(day, d.today)}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: look.ink)),
                const SizedBox(height: 6),
                Text(its.isEmpty ? 'Nothing marked for this day.' : Chapters.names(its, d.bible), style: TextStyle(fontFamily: its.isEmpty ? round : serif, fontSize: its.isEmpty ? 15 : 19, height: 1.4, color: its.isEmpty ? look.quiet : look.ink)),
                const SizedBox(height: 18),
                if (!full && more.isNotEmpty) ...[
                  Text(today ? 'Still open: ${Chapters.names(more, d.bible)}' : 'Read it on paper, or forgot to mark it? This counts ${Chapters.names(more, d.bible)} for that day.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet)),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      ark.markRead(more, day: day, whole: true);
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: Text(today ? 'I\'ve read it' : 'I read that day'),
                  ),
                ],
                if (its.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      ark.markRead(its, day: day, on: false);
                      Navigator.of(context).pop();
                    },
                    child: const Text('I didn\'t read these after all'),
                  ),
              ]),
            );
          },
        ),
      );
}

/// The days up to the meeting, and what's for each.
class _Coming extends StatelessWidget {
  const _Coming(this.d);
  final Daily d;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), end = d.meetingAfter(d.coming.first.$1), next = dayKey(end) != dayKey(d.meetingAfter(d.today));
    Widget row(String day, String what, {bool last = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: MediaQuery.textScalerOf(context).scale(96), child: Text(day, style: TextStyle(fontSize: 15, height: 1.4, color: look.quiet))),
            Expanded(child: Text(what, style: TextStyle(fontSize: 15.5, height: 1.4, fontWeight: FontWeight.w700, color: last ? look.accent : look.ink))),
          ]),
        );
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(next ? 'For the meeting after' : 'Up to the meeting', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
        const SizedBox(height: 6),
        for (final (day, some) in d.coming) row(dayKey(day) == dayKey(dayAfter(d.today)) ? 'Tomorrow' : _weekLong[day.weekday - 1], Chapters.names(some, d.bible)),
        if (dayKey(d.coming.last.$1) != dayKey(end)) row(_weekLong[end.weekday - 1], 'Meeting, ${_date(end, d.today)}', last: true),
      ]),
    );
  }
}

/// A reminder at a time of the day, on this device.
class _Bell extends StatelessWidget {
  const _Bell({required this.ark});
  final Ark ark;

  Future<void> _set(BuildContext context, int? to) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await ark.reminder.set(to);
    } catch (_) {}
    if (ok) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Ark may not show notifications yet. Allow them for Ark in this device\'s settings, then try again.'), duration: Duration(seconds: 8), persist: false));
  }

  Future<void> _pick(BuildContext context, int now) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: now ~/ 60, minute: now % 60), helpText: 'Remind me at');
    if (t != null && context.mounted) await _set(context, t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), at = ark.reminder.at, time = at ?? 20 * 60;
    final words = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(hour: time ~/ 60, minute: time % 60), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: Text('Remind me', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          subtitle: Text('Only while the day\'s reading is open, and only on this device', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
          value: at != null,
          onChanged: (on) => _set(context, on ? time : null),
        ),
        AnimatedSize(
          duration: grows(context, 220),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: at == null
              ? const SizedBox(width: double.infinity)
              : Line(title: 'At $words', end: TextButton(onPressed: () => _pick(context, time), child: const Text('Change')), onTap: () => _pick(context, time)),
        ),
      ]),
    );
  }
}

/// Pick a day, and see how far that is.
class _Ahead extends StatefulWidget {
  const _Ahead({required this.d});
  final Daily d;
  @override
  State<_Ahead> createState() => _AheadState();
}

class _AheadState extends State<_Ahead> {
  bool _mine = false;
  double _at = .12;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), d = widget.d, mine = _mine && d.pace != null, end = d.end(mine: mine);
    if (end == null) return const SizedBox.shrink();
    final days = max(1, daysTo(d.today, end)), day = dayAfter(d.today, (days * _at).round()), to = d.by(day, mine: mine), other = d.pace == null ? null : d.end(mine: !mine);
    final quiet = TextStyle(fontSize: 14, height: 1.45, color: look.quiet);
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Where you\'ll be', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
        if (d.pace != null) ...[
          const SizedBox(height: 12),
          Segments<bool>(all: const [(false, 'By the plan', null), (true, 'At my pace', null)], chosen: mine, onPick: (v) => setState(() => _mine = v)),
        ],
        const SizedBox(height: 14),
        Text(_date(day, d.today), textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.accent)),
        Text(to == null ? 'Just begun' : to == d.left.last ? 'All of it' : Chapters.name(to, d.bible), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 25, height: 1.3, fontWeight: FontWeight.w700, color: look.ink)),
        Slider(value: _at, onChanged: (v) => setState(() => _at = v), semanticFormatterCallback: (_) => _date(day, d.today)),
        Row(children: [
          Text('Today', style: quiet),
          Expanded(child: Text(_date(end, d.today), textAlign: TextAlign.end, style: quiet)),
        ]),
        const SizedBox(height: 10),
        Text(
          mine
              ? 'You read about ${max(1, (d.pace! / wordsAMinute).round())} min a day lately, days off included. ${other == null ? '' : 'The plan would finish on ${_date(other, d.today)}.'}'
              : other == null
                  ? 'After a few days this also shows where your own pace leads.'
                  : 'At your own pace of late it would be ${_date(other, d.today)}.',
          style: quiet,
        ),
      ]),
    );
  }
}

/// Sets a plan, or changes it, and says at once what comes of it.
class PlanForm extends StatefulWidget {
  const PlanForm({super.key, required this.ark, required this.onDone, this.had});
  final Ark ark;
  final Plan? had;
  final ValueChanged<Plan> onDone;
  @override
  State<PlanForm> createState() => _PlanFormState();
}

enum _What { all, hebrew, greek, own, meeting }

class _PlanFormState extends State<PlanForm> {
  late _What _what;
  late int _from, _to, _start, _days;
  late Much _much;
  late int _minutes, _chapters;
  late DateTime _until;

  /// The day of the midweek meeting.
  late int _meeting;
  static final _last = Chapters.all.length - 1;

  Ark get ark => widget.ark;

  /// The way through the Bible as it stands, also while the meeting's is followed.
  late final Daily _under = switch (widget.had) { final p? when p.meeting != null => Daily(p.at(null), ark.daily.read, const {}, bible: _bible), _ => ark.daily };
  Bible? get _bible => ark.bible;
  late final bool _again = _under.finished;

  @override
  void initState() {
    super.initState();
    final p = widget.had, now = dayOf(DateTime.now());
    _from = p?.from ?? 0;
    _to = p?.to ?? _last;
    _what = switch ((_from, _to)) { (0, final t) when t == _last => _What.all, (0, final t) when t == Chapters.greek - 1 => _What.hebrew, (final f, final t) when f == Chapters.greek && t == _last => _What.greek, _ => _What.own };
    // In the middle of a plan it goes on from where it is.
    _meeting = p?.meeting ?? DateTime.thursday;
    _start = p == null || _again ? _from : ark.daily.weekly ? _under.left.firstOrNull ?? _from : ark.daily.left.first;
    if (p?.meeting != null) _what = _What.meeting;
    _days = p?.days ?? Plan.everyDay;
    _much = p?.much ?? Much.minutes;
    _minutes = _much == Much.minutes ? p?.amount ?? 15 : 15;
    _chapters = _much == Much.chapters ? p?.amount ?? 3 : 3;
    _until = p?.until ?? DateTime(now.year + 1, now.month, now.day);
    if (_until.isBefore(now)) _until = DateTime(now.year + 1, now.month, now.day);
  }

  /// Whether the way through is a new one: then nothing read before counts.
  bool get _fresh => widget.had == null || _again || _from != widget.had!.from || _to != widget.had!.to || _start != _under.left.first;

  Plan get _plan {
    // The way through stays as it was underneath, to go back to.
    if (_what == _What.meeting && widget.had != null) return Plan.of({...widget.had!.fields, 'meeting': _meeting, 'days': _days})!;
    return _way.at(_what == _What.meeting ? _meeting : null);
  }

  Plan get _way => Plan(
        from: _from,
        to: _to,
        start: _fresh ? _start : widget.had!.start,
        begun: _fresh ? dayOf(DateTime.now()) : widget.had!.begun,
        had: _fresh ? {...ark.daily.on(dayOf(DateTime.now()))} : widget.had!.had,
        much: _much,
        amount: _much == Much.chapters ? _chapters : _minutes,
        until: _much == Much.until ? _until : null,
        days: _days,
      );

  void _pick(_What w) => setState(() {
        _what = w;
        final (from, to) = switch (w) { _What.all => (0, _last), _What.hebrew => (0, Chapters.greek - 1), _What.greek => (Chapters.greek, _last), _What.own || _What.meeting => (_from, _to) };
        if (w == _What.meeting) return;
        _from = from;
        _to = to;
        final had = widget.had;
        // The same as it was: then it goes on from where he is.
        if (had != null && !_again && from == had.from && to == had.to) {
          _start = _under.left.first;
        } else {
          _start = w == _What.own ? _start.clamp(_from, _to) : _from;
        }
      });

  Future<int?> _book(String title, int now, {bool chapter = false, int from = 0, int? to}) => lift<int>(context: context, builder: (_) => _Books(title: title, bible: _bible, now: now, chapter: chapter, from: from, to: to ?? _last));

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), quiet = TextStyle(fontSize: 14, height: 1.45, color: look.quiet), head = TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: look.ink);
    // Today counts with what's read already only if the way goes on.
    final weekly = _what == _What.meeting, d = Daily(_plan, _fresh && !weekly ? const {} : ark.daily.read, const {}, bible: _bible, weeks: ark.daily.weeks), end = d.end(), now = d.today;
    final each = d.portion.isEmpty ? 0 : d.minutes(d.portion);
    Widget section(String title, List<Widget> all) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Panel(padding: const EdgeInsets.fromLTRB(20, 16, 20, 18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Semantics(header: true, child: Text(title, style: head)), const SizedBox(height: 12), ...all])),
        );
    Widget place(String name, String value, VoidCallback tap) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: tap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(16, 6, 10, 6),
            decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Text(name, style: quiet),
              const SizedBox(width: 12),
              Expanded(child: Text(value, textAlign: TextAlign.end, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink))),
              Icon(Icons.chevron_right_rounded, color: look.quiet),
            ]),
          ),
        );
    Widget steps(int now, String one, int by, int most, ValueChanged<int> to) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filledTonal(tooltip: 'Less', onPressed: now > by ? () => to(now - by) : null, icon: const Icon(Icons.remove_rounded)),
          SizedBox(
            width: 132,
            child: Column(children: [
              Text('$now', style: TextStyle(fontSize: 32, height: 1.1, fontWeight: FontWeight.w800, color: look.ink)),
              Text('${now == 1 ? one : '${one}s'} a day', style: quiet),
            ]),
          ),
          IconButton.filledTonal(tooltip: 'More', onPressed: now < most ? () => to(now + by) : null, icon: const Icon(Icons.add_rounded)),
        ]);
    return Column(children: [
      Expanded(
        child: Narrow(width: 620, bottom: 8, children: [
          if (widget.had == null) Padding(padding: const EdgeInsets.fromLTRB(26, 2, 26, 16), child: Text('A little of the Bible every day. Ark keeps your place, and nothing piles up: a day you miss just moves everything along.', style: TextStyle(fontSize: 15.5, height: 1.5, color: look.ink))),
          section('What do you want to read?', [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (w, n) in const [(_What.all, 'The whole Bible'), (_What.hebrew, 'Hebrew Scriptures'), (_What.greek, 'Greek Scriptures'), (_What.own, 'Some books'), (_What.meeting, 'For the midweek meeting')]) Pill(n, on: _what == w, onTap: () => _pick(w)),
            ]),
            if (_what == _What.own) ...[
              const SizedBox(height: 12),
              place('From', Chapters.bookName(Chapters.all[_from].$1, _bible), () async {
                final b = await _book('From which book?', _from);
                if (b != null && mounted) {
                  setState(() {
                    _from = _start = b;
                    if (_to < _from) _to = _end(b);
                  });
                }
              }),
              const SizedBox(height: 8),
              place('Up to and with', Chapters.bookName(Chapters.all[_to].$1, _bible), () async {
                final b = await _book('Up to and with which book?', _to, from: _from);
                if (b != null && mounted) {
                  setState(() {
                    _to = _end(b);
                    _start = _start.clamp(_from, _to);
                  });
                }
              }),
            ],
            if (weekly) ...[
              const SizedBox(height: 14),
              Text('The week\'s chapters from the Meeting Workbook, spread over the days before the meeting.${widget.had != null && widget.had!.meeting == null ? ' Your own plan waits where it is.' : ''}', style: quiet),
            ] else ...[
            const SizedBox(height: 12),
            place(widget.had == null ? 'Begin at' : 'Go on at', Chapters.name(_start, _bible), () async {
              final c = await _book('Where are you now?', _start, chapter: true, from: _from, to: _to);
              if (c != null && mounted) setState(() => _start = c);
            }),
            ],
          ]),
          if (weekly) section('When is the meeting?', [
            _DayRow(on: (i) => i == _meeting - 1, onTap: (i) => setState(() => _meeting = i + 1)),
          ]) else section('How much?', [
            Segments<Much>(all: const [(Much.minutes, 'Time', null), (Much.chapters, 'Chapters', null), (Much.until, 'Finish by', null)], chosen: _much, onPick: (m) => setState(() => _much = m)),
            const SizedBox(height: 16),
            switch (_much) {
              Much.minutes => steps(_minutes, 'minute', 5, 120, (n) => setState(() => _minutes = n)),
              Much.chapters => steps(_chapters, 'chapter', 1, 40, (n) => setState(() => _chapters = n)),
              Much.until => place('Read by', _date(_until, now), () async {
                  final t = await showDatePicker(context: context, initialDate: _until, firstDate: dayAfter(now), lastDate: DateTime(now.year + 20));
                  if (t != null && mounted) setState(() => _until = dayOf(t));
                }),
            },
          ]),
          section(weekly ? 'On which days do you read?' : 'On which days?', [
            _DayRow(on: (i) => _days >> i & 1 == 1, onTap: (i) => setState(() => _days ^ 1 << i == 0 ? null : _days ^= 1 << i)),
          ]),
        ]),
      ),
      // What comes of it stays in sight while it's changed.
      Material(
        color: look.card,
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 20, 14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(weekly ? 'Every week, ready by ${_weekLong[_meeting - 1]}' : end == null ? 'Nothing left to read' : 'Read by ${_date(end, now)}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink)),
                      Text(d.portion.isEmpty ? (weekly ? 'Ark gets the chapters from jw.org' : '') : 'First ${Chapters.names(d.portion, _bible)}, about $each min', style: quiet),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(onPressed: end == null && !weekly ? null : () => widget.onDone(_plan), child: Text(widget.had == null || _again ? 'Start' : 'Save')),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  static int _end(int chapter) => Chapters.at(Chapters.all[chapter].$1, books[Chapters.all[chapter].$1 - 1].chapters);
}

/// The seven days, to tap.
class _DayRow extends StatelessWidget {
  const _DayRow({required this.on, required this.onTap});
  final bool Function(int) on;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Row(children: [
      for (var i = 0; i < 7; i++)
        Expanded(
          child: Semantics(
            button: true,
            selected: on(i),
            label: _weekLong[i],
            excludeSemantics: true,
            child: InkResponse(
              radius: 24,
              onTap: () => onTap(i),
              child: Center(
                child: AnimatedContainer(
                  duration: takes(context, 180),
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: on(i) ? sunlit() : BoxDecoration(shape: BoxShape.circle, color: look.soft),
                  child: Text(_week[i][0], textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: on(i) ? _onSun : look.quiet)),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// Picks a book, and then a chapter in it if [chapter].
class _Books extends StatefulWidget {
  const _Books({required this.title, required this.bible, required this.now, required this.chapter, required this.from, required this.to});
  final String title;
  final Bible? bible;
  final int now, from, to;
  final bool chapter;
  @override
  State<_Books> createState() => _BooksState();
}

class _BooksState extends State<_Books> {
  int? _book;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), now = Chapters.all[widget.now], b = _book;
    Widget tile(String name, bool on, VoidCallback tap) => Material(
          color: on ? look.fill : look.soft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(borderRadius: BorderRadius.circular(14), onTap: tap, child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: on ? Colors.white : look.ink))))),
        );
    bool inside(int c) => c >= widget.from && c <= widget.to;
    final high = MediaQuery.textScalerOf(context).scale(16) + 28;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 20, 8),
        child: Row(children: [
          if (b != null) IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => setState(() => _book = null)) else const SizedBox(width: 10),
          Expanded(child: Text(b == null ? widget.title : Chapters.bookName(b, widget.bible), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: look.ink))),
        ]),
      ),
      Flexible(
        child: GridView(
          key: ValueKey(b),
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: b == null ? 140 : 62, mainAxisExtent: high, mainAxisSpacing: 7, crossAxisSpacing: 7),
          children: b == null
              ? [
                  for (final k in books)
                    if (inside(Chapters.at(k.number, 1)) || inside(Chapters.at(k.number, k.chapters)))
                      tile(Chapters.bookName(k.number, widget.bible), k.number == now.$1, () => widget.chapter && k.chapters > 1 ? setState(() => _book = k.number) : Navigator.of(context).pop(Chapters.at(k.number, 1))),
                ]
              : [
                  for (var c = 1; c <= books[b - 1].chapters; c++)
                    if (inside(Chapters.at(b, c))) tile('$c', (b, c) == now, () => Navigator.of(context).pop(Chapters.at(b, c))),
                ],
        ),
      ),
    ]);
  }
}
