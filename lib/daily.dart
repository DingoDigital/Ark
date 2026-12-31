import 'dart:math';

import 'reader/bible.dart';
import 'scripture.dart' show bookNamed;
import 'study.dart';
import 'vault/change.dart';

/// Daily Bible reading: the plan, what was read on which day, and where it's
/// going. Nothing here is drawn (daily_page.dart does that).
///
/// It's kept in two kinds of `setting`, which every Ark can carry along:
/// `reading` is the plan, and `read 2027-01-31` one day, with a field for each
/// chapter. So two devices that were used on the same day add up. `meetings`
/// has a field for each week, its Monday, with the chapters the workbook gives.

/// Chapters are numbered through, Genesis 1 being 0.
class Chapters {
  static final List<(int, int)> all = [for (final b in books) for (var c = 1; c <= b.chapters; c++) (b.number, c)];
  static final _first = {for (final (i, c) in all.indexed) if (c.$2 == 1) c.$1: i};
  static int at(int book, int chapter) => _first[book]! + chapter - 1;
  static final int greek = at(hebrewBooks + 1, 1);

  static String name(int i, [Bible? bible]) => '${bookName(all[i].$1, bible)} ${all[i].$2}';
  static String bookName(int book, [Bible? bible]) => bible?.name(book) ?? books[book - 1].name;

  /// "Genesis 12 to 14", "Genesis 50, Exodus 1".
  static String names(List<int> some, [Bible? bible]) {
    final parts = <String>[];
    for (var i = 0; i < some.length;) {
      var to = i;
      while (to + 1 < some.length && some[to + 1] == some[to] + 1 && all[some[to + 1]].$1 == all[some[i]].$1) {
        to++;
      }
      final last = all[some[to]].$2;
      parts.add(to == i ? name(some[i], bible) : '${name(some[i], bible)}${to == i + 1 ? ', $last' : ' to $last'}');
      i = to + 1;
    }
    return parts.join('; ');
  }

  /// How many words each chapter has, near enough; all alike without a text.
  static final _sizes = Expando<List<double>>();
  static List<double> words(Bible? bible) => bible == null ? _alike : _sizes[bible] ??= [for (final (b, c) in all) max(60, bible.chapter(b, c).values.fold(0, (n, v) => n + v.length) / 5.4)];
  static final _alike = List.filled(all.length, 640.0);
}

/// The chapters behind what the workbook has over a week: "ISAIAH 17-20",
/// "PSALM 119:1-56", "OBADIAH 1–JONAH 4", "JUDE". Null if it isn't a reading.
List<int>? weekReading(String words) {
  final out = <int>{};
  int? book;
  // Verses don't matter: a chapter is a chapter.
  final plain = words.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r':\d+\s*[-–]\s*\d+(?!\d*:)'), '').replaceAll(RegExp(r':\d+'), '');
  for (final part in plain.split(RegExp('[,;]'))) {
    final ends = part.split(RegExp('[-–—]')).map((e) => RegExp(r'^\s*((?:[1-3] ?)?[\p{L} ]*?\p{L})?\s*(\d+)?\s*$', unicode: true).firstMatch(e)).toList();
    if (ends.isEmpty || ends.length > 2 || ends.contains(null)) return null;
    final at = <(int, int?)>[];
    for (final e in ends) {
      if (e![1] != null) book = bookNamed(e[1]!);
      if (book == null || e[1] == null && e[2] == null) return null;
      final c = e[2] == null ? null : int.parse(e[2]!);
      if (c != null && (c < 1 || c > books[book - 1].chapters)) return null;
      at.add((book, c));
    }
    final from = Chapters.at(at.first.$1, at.first.$2 ?? 1), to = Chapters.at(at.last.$1, at.last.$2 ?? books[at.last.$1 - 1].chapters);
    // More than a week's worth is something else that looks like one.
    if (to < from || to - from > 30) return null;
    out.addAll([for (var i = from; i <= to; i++) i]);
  }
  return out.isEmpty ? null : (out.toList()..sort());
}

/// Read without hurry.
const wordsAMinute = 190;

String dayKey(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
DateTime dayAfter(DateTime d, [int n = 1]) => DateTime(d.year, d.month, d.day + n);

/// Days apart, whatever the clocks do in between.
int daysTo(DateTime from, DateTime to) => (DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inHours / 24).round();

enum Much { minutes, chapters, until }

class Plan {
  const Plan({required this.from, required this.to, required this.start, required this.begun, this.much = Much.chapters, this.amount = 3, this.until, this.days = everyDay, this.had = const {}, this.meeting});

  /// The day of the midweek meeting, Monday being 1, when it's that week's
  /// reading that's followed. The rest stays as it is underneath, to go back to.
  final int? meeting;

  /// Read on the day it began, but before that: of the time before.
  final Set<int> had;

  /// The first and last chapter of it, and where it began: what's before that was read earlier.
  final int from, to, start;
  final DateTime begun;
  final Much much;
  final int amount;
  final DateTime? until;

  /// Bit 0 is Monday.
  final int days;
  static const everyDay = 127;

  bool on(DateTime d) => days >> (d.weekday - 1) & 1 == 1;

  /// How many days for reading there are from [a] to [b], both counted.
  int between(DateTime a, DateTime b) {
    final all = daysTo(a, b) + 1;
    if (all <= 0) return 0;
    var n = 0;
    for (var i = 0; i < 7; i++) {
      if (days >> (a.weekday - 1 + i) % 7 & 1 == 1) n += all ~/ 7 + (i < all % 7 ? 1 : 0);
    }
    return n;
  }

  static Plan? of(Map<String, Object?> v) {
    final from = v['from'], to = v['to'], start = v['start'], begun = DateTime.tryParse('${v['begun']}');
    if (from is! int || to is! int || start is! int || begun == null || v['off'] == true || from < 0 || to >= Chapters.all.length || from > to) return null;
    final until = DateTime.tryParse('${v['until']}'), much = Much.values.asNameMap()['${v['much']}'] ?? Much.chapters, days = v['days'] is int ? (v['days']! as int) & everyDay : everyDay;
    return Plan(from: from, to: to, start: start.clamp(from, to), begun: begun, much: much == Much.until && until == null ? Much.chapters : much, amount: max(1, v['amount'] is int ? v['amount']! as int : 3), until: until, meeting: switch (v['meeting']) { final int m when m >= 1 && m <= 7 => m, _ => null }, days: days == 0 ? everyDay : days, had: {if (v['had'] case final List<Object?> l) for (final c in l) if (c is int) c});
  }

  Map<String, Object?> get fields => {'from': from, 'to': to, 'start': start, 'begun': dayKey(begun), 'much': much.name, 'amount': amount, 'until': until == null ? null : dayKey(until!), 'days': days, 'had': had.toList()..sort(), 'meeting': meeting, 'off': false};

  /// The same with the meeting on [day], or without.
  Plan at(int? day) => Plan(from: from, to: to, start: start, begun: begun, much: much, amount: amount, until: until, days: days, had: had, meeting: day);

  /// [some] are read in this round after all.
  Plan again(Iterable<int> some) => Plan(from: from, to: to, start: start, begun: begun, much: much, amount: amount, until: until, days: days, had: had.difference(some.toSet()), meeting: meeting);
}

enum Lit { none, some, whole }

class Daily {
  Daily(this.plan, this.read, this._whole, {this.bible, this.weeks = const {}, DateTime? now}) : today = dayOf(now ?? DateTime.now());

  factory Daily.from(Records all, {Bible? bible, DateTime? now}) {
    final read = <String, Set<int>>{}, whole = <String>{};
    for (final r in all.of('setting')) {
      if (!r.id.startsWith('read ')) continue;
      final day = r.id.substring(5), its = {for (final f in r.names) if (f.startsWith('c') && r[f] == true) ?int.tryParse(f.substring(1))}..removeWhere((c) => c < 0 || c >= Chapters.all.length);
      if (its.isEmpty) continue;
      read[day] = its;
      if (r['whole'] == true) whole.add(day);
    }
    return Daily(Plan.of(all['setting/reading']?.values ?? const {}), read, whole, bible: bible, now: now, weeks: {
      if (all['setting/meetings'] case final r?)
        for (final f in r.names) if (r[f] case final List<Object?> l) f: [for (final c in l) if (c is int && c >= 0 && c < Chapters.all.length) c],
    });
  }

  final Plan? plan;

  /// Chapters by day.
  final Map<String, Set<int>> read;
  final Set<String> _whole;
  final Bible? bible;
  final DateTime today;

  /// What's read for the midweek meeting, by the Monday of its week. Empty for
  /// a week that has none.
  final Map<String, List<int>> weeks;

  /// The same, as it will be on [day] if nothing more is read until then.
  Daily on_(DateTime day) => Daily(plan, read, _whole, bible: bible, weeks: weeks, now: day);

  // For the meeting: its week's chapters, spread over the days up to it. What
  // wasn't read by then stays unread, and the next week's begin.

  bool get weekly => plan?.meeting != null;

  /// The meeting that [d] leads up to, or is the day of.
  DateTime meetingAfter(DateTime d) => dayAfter(d, (plan!.meeting! - d.weekday) % 7);
  static String _monday(DateTime d) => dayKey(dayAfter(d, 1 - d.weekday));

  /// Null as long as Ark doesn't know.
  List<int>? weekOf(DateTime d) => weeks[_monday(meetingAfter(d))];

  /// What of that is still open on [d]; [with_] what was read on the day itself.
  List<int> _toRead(DateTime d, {bool with_ = false}) {
    final m = meetingAfter(d), from = dayKey(dayAfter(m, -14)), to = dayKey(dayAfter(d, with_ ? 1 : 0));
    final done = {for (final e in read.entries) if (e.key.compareTo(from) > 0 && e.key.compareTo(to) < 0) ...e.value};
    return [for (final c in weekOf(d) ?? const <int>[]) if (!done.contains(c)) c];
  }

  List<int> _share(List<int> queue, DateTime d) {
    final m = meetingAfter(d);
    if (queue.isEmpty || dayKey(m) == dayKey(d)) return queue;
    final days = plan!.between(d, dayAfter(m, -1)) + (plan!.on(d) ? 0 : 1);
    return queue.sublist(0, _fill(queue, 0, queue.fold(0.0, (n, c) => n + _words[c]) / max(1, days)));
  }

  /// The days to come up to the meeting with something to read, today not
  /// among them; the week after's once this one's is read.
  late final List<(DateTime, List<int>)> coming = () {
    final out = <(DateTime, List<int>)>[];
    if (!weekly) return out;
    var d = dayAfter(today), end = meetingAfter(today);
    var queue = [for (final c in _toRead(today, with_: true)) if (!portion.contains(c)) c];
    if (queue.isEmpty) {
      d = dayAfter(end);
      end = meetingAfter(d);
      queue = [for (final c in _toRead(d)) if (!portion.contains(c)) c];
    }
    for (; queue.isNotEmpty && daysTo(d, end) >= 0; d = dayAfter(d)) {
      if (!plan!.on(d) && dayKey(d) != dayKey(end)) continue;
      final some = _share(queue, d);
      out.add((d, some));
      queue = queue.sublist(some.length);
    }
    return out;
  }();

  /// Nothing to read today, because this week's is read or there is none.
  bool get resting => weekly && portion.isEmpty;

  /// Whether a reading belonged to [d].
  bool _due(DateTime d) => plan == null || plan!.on(d) && (!weekly || _toRead(d).isNotEmpty);
  late final _words = Chapters.words(bible);

  /// What counts of [day] for this round.
  Set<int> _of(String day) => plan != null && !weekly && plan!.had.isNotEmpty && day == dayKey(plan!.begun) ? {...?read[day]}.difference(plan!.had) : read[day] ?? const {};

  /// Whether it's written down that [d] was a whole day.
  bool kept(DateTime d) => _whole.contains(dayKey(d));

  Lit lit(DateTime d) => kept(d) || dayKey(d) == dayKey(today) && doneToday ? Lit.whole : read.containsKey(dayKey(d)) ? Lit.some : Lit.none;
  List<int> on(DateTime d) => [...?read[dayKey(d)]]..sort();

  int minutes(Iterable<int> some) => max(1, (some.fold(0.0, (n, c) => n + _words[c]) / wordsAMinute).round());

  /// What of the plan was read, [before] a day or by now.
  Set<int> _done([DateTime? before]) {
    final p = plan!, from = dayKey(p.begun), to = before == null ? null : dayKey(before);
    return {
      for (var i = p.from; i < p.start; i++) i,
      for (final e in read.entries) if (e.key.compareTo(from) >= 0 && (to == null || e.key.compareTo(to) < 0)) ..._of(e.key).where((c) => c >= p.from && c <= p.to),
    };
  }

  late final Set<int> done = plan == null ? const {} : weekly ? {...?weekOf(today)}.difference(_toRead(today, with_: true).toSet()) : _done();
  late final List<int> left = plan == null ? const [] : weekly ? _toRead(today, with_: true) : [for (var i = plan!.from; i <= plan!.to; i++) if (!done.contains(i)) i];
  bool get finished => plan != null && !weekly && left.isEmpty;

  /// How far along, by how much there is to read.
  double get part {
    if (plan == null) return 0;
    double sum(Iterable<int> l) => l.fold(0, (n, c) => n + _words[c]);
    final all = sum(weekly ? weekOf(today) ?? const [] : [for (var i = plan!.from; i <= plan!.to; i++) i]);
    return all == 0 ? 0 : (sum(done) / all).clamp(0, 1);
  }

  static final _sums = Expando<List<double>>();

  /// The first of [queue], as many as belong to one day.
  int _portion(List<int> queue, int at, DateTime day) {
    final p = plan!;
    if (p.much == Much.chapters) return min(p.amount, queue.length - at);
    var aim = p.amount * wordsAMinute.toDouble();
    // The day it was to be done by is past: at an ordinary pace from there on,
    // not all that's left at once.
    if (p.much == Much.until && daysTo(day, p.until!) < 0) return min(3, queue.length - at);
    if (p.much == Much.until) {
      final gone = _sums[queue] ??= () {
        final s = <double>[0];
        for (final c in queue) {
          s.add(s.last + _words[c]);
        }
        return s;
      }();
      aim = (gone.last - gone[at]) / max(1, p.between(day, p.until!) + (p.on(day) ? 0 : 1));
    }
    return _fill(queue, at, aim);
  }

  /// A chapter is never cut in two: the nearest to [aim] words.
  int _fill(List<int> queue, int at, double aim) {
    var n = 0;
    for (var sum = 0.0; at + n < queue.length; n++) {
      final w = _words[queue[at + n]];
      if (n > 0 && sum + w / 2 > aim) break;
      sum += w;
    }
    return n;
  }

  /// Today's chapters. The same all day long, also once they're read.
  late final List<int> portion = () {
    if (plan == null) return const <int>[];
    if (weekly) return _share(_toRead(today), today);
    final before = _done(today), queue = [for (var i = plan!.from; i <= plan!.to; i++) if (!before.contains(i)) i];
    return queue.sublist(0, _portion(queue, 0, today));
  }();
  late final Set<int> _now = _of(dayKey(today));
  bool isRead(int c) => _now.contains(c);
  List<int> get open => [for (final c in portion) if (!_now.contains(c)) c];
  bool get doneToday => plan != null && portion.isNotEmpty && open.isEmpty;

  /// What comes after today's, or on a day that's filled in later.
  List<int> get next => plan == null ? const [] : weekly ? (open.isNotEmpty ? open : coming.firstOrNull?.$2 ?? const []) : left.sublist(0, _portion(left, 0, today));

  /// Words a day, days without reading included, over the last four weeks.
  /// Null until there's something to go by.
  late final double? pace = () {
    if (plan == null || weekly) return null;
    final since = max(0, daysTo(plan!.begun, today)), days = min(28, since + (doneToday ? 1 : 0));
    if (days < 3) return null;
    var words = 0.0;
    for (var i = 0; i <= days; i++) {
      for (final c in read[dayKey(dayAfter(today, -i))] ?? const <int>{}) {
        if (c >= plan!.from && c <= plan!.to) words += _words[c];
      }
    }
    return words == 0 ? null : words / days;
  }();

  /// Each day from now with how many of [left] are read by its evening, up to the end.
  List<(DateTime, int)> _ahead({required bool mine}) {
    final out = <(DateTime, int)>[], w = pace;
    if (plan == null || weekly || mine && w == null) return out;
    var at = 0, had = 0.0;
    for (var d = today; at < left.length && out.length < 366 * 40; d = dayAfter(d)) {
      if (mine) {
        if (d != today) had += w!;
        while (at < left.length && had >= _words[left[at]]) {
          had -= _words[left[at++]];
        }
      } else if (d == today) {
        at = open.length;
      } else if (plan!.on(d)) {
        at += _portion(left, at, d);
      }
      out.add((d, at));
    }
    return out;
  }

  late final _plan = _ahead(mine: false), _mine = _ahead(mine: true);
  List<(DateTime, int)> _way(bool mine) => mine ? _mine : _plan;

  /// When it's all read: by the plan, or the way it has really gone.
  DateTime? end({bool mine = false}) => finished ? null : _way(mine).lastOrNull?.$1;

  /// The last chapter read by the evening of [d]; null if none more.
  int? by(DateTime d, {bool mine = false}) {
    final w = _way(mine), i = daysTo(today, d);
    if (w.isEmpty || i < 0) return null;
    final n = i >= w.length ? left.length : w[i].$2;
    return n == 0 ? null : left[n - 1];
  }

  /// Days in a row up to now. A day off in the plan doesn't break it, nor does
  /// today while it isn't over.
  int get run {
    var n = 0;
    for (var d = lit(today) == Lit.whole ? today : dayAfter(today, -1), i = 0; i < 4000; i++, d = dayAfter(d, -1)) {
      if (lit(d) == Lit.whole) {
        n++;
      } else if (_due(d)) {
        break;
      }
    }
    return n;
  }

  /// The most there ever were.
  int get longest {
    final days = {..._whole, if (doneToday) dayKey(today)}.toList()..sort();
    if (days.isEmpty) return 0;
    var best = 0, n = 0;
    for (var d = DateTime.parse(days.first); daysTo(d, today) >= 0; d = dayAfter(d)) {
      if (lit(d) == Lit.whole) {
        best = max(best, ++n);
      } else if (_due(d)) {
        n = 0;
      }
    }
    return best;
  }

  int inMonth(DateTime m) => {..._whole, if (doneToday) dayKey(today)}.where((d) => d.startsWith(dayKey(m).substring(0, 7))).length;

  /// What to write down when [some] are read on [day], or not after all.
  Map<String, Object?> mark(DateTime day, Iterable<int> some, {bool on = true, bool whole = false}) {
    final now = {..._of(dayKey(day))};
    on ? now.addAll(some) : now.removeAll(some);
    final all = whole || dayKey(day) == dayKey(today) && plan != null && (portion.isEmpty ? weekly && now.isNotEmpty : portion.every(now.contains));
    // Only said when it's so, or when it's taken back: another device may have
    // read the rest, and the last word would put its light out.
    return {for (final c in some) 'c$c': on, if (all && on) 'whole': true else if (!on && (now.isEmpty || dayKey(day) == dayKey(today)) && kept(day)) 'whole': false};
  }
}
