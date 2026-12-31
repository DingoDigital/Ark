import 'package:ark/daily.dart';
import 'package:ark/daily_page.dart';
import 'package:ark/go.dart';
import 'package:ark/reminder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'try_ark.dart';

void main() {
  final now = DateTime(2027, 3, 10), last = Chapters.all.length - 1; // a Wednesday
  Plan plan({int start = 0, int from = 0, int? to, Much much = Much.chapters, int amount = 3, DateTime? until, int days = Plan.everyDay, int ago = 10}) => Plan(from: from, to: to ?? last, start: start, begun: dayAfter(now, -ago), much: much, amount: amount, until: until, days: days);
  Daily at(Plan? p, [Map<int, Set<int>> read = const {}, Set<int> whole = const {}, DateTime? day]) => Daily(p, {for (final e in read.entries) dayKey(dayAfter(now, -e.key)): e.value}, {for (final w in whole) dayKey(dayAfter(now, -w))}, now: day ?? now);

  test('the chapters are numbered through', () {
    expect(Chapters.all, hasLength(1189));
    expect(Chapters.name(0), 'Genesis 1');
    expect(Chapters.name(last), 'Revelation 22');
    expect(Chapters.name(Chapters.greek), 'Matthew 1');
    expect(Chapters.names([49, 50, 51]), 'Genesis 50; Exodus 1, 2');
    expect(Chapters.names([0, 1, 2, 3]), 'Genesis 1 to 4');
  });

  test('today\'s portion stays the same while it\'s read, and moves along the next day', () {
    var d = at(plan(), {1: {0, 1, 2}}, {1});
    expect(d.portion, [3, 4, 5]);
    expect(d.open, [3, 4, 5]);
    expect(d.doneToday, false);
    d = at(plan(), {1: {0, 1, 2}, 0: {3}}, {1});
    expect(d.portion, [3, 4, 5]);
    expect(d.open, [4, 5]);
    expect(d.mark(now, [4]), {'c4': true}, reason: 'another device may have read the rest');
    expect(d.mark(now, [4, 5])['whole'], true);
    d = at(plan(), {1: {0, 1, 2}, 0: {3, 4, 5}}, {0, 1});
    expect(d.doneToday, true);
    expect(d.next, [6, 7, 8]);
    // A missed day piles nothing up.
    expect(at(plan(), {1: {0, 1, 2}}, {1}, dayAfter(now, 4)).portion, [3, 4, 5]);
    expect(d.mark(now, [5], on: false), {'c5': false, 'whole': false});
  });

  test('two devices on one day light it up together', () {
    // Each marked its own part, and neither knew of the other.
    final d = at(plan(), {0: {0, 1, 2}});
    expect((d.doneToday, d.lit(now), d.kept(now), d.run), (true, Lit.whole, false, 1));
    // A part marked later doesn't put a light out.
    expect(at(plan(), {0: {0, 1, 2}}, {0}).mark(now, [7]).containsKey('whole') && at(plan(), {0: {0, 1, 2}}, {0}).mark(now, [7])['whole'] == false, false);
  });

  test('what the workbook writes over a week, as chapters', () {
    String? of(String s) => switch (weekReading(s)) { null => null, final l => Chapters.names(l) };
    expect(of('ISAIAH 17-20'), 'Isaiah 17 to 20');
    expect(of('PSALM\u00a018'), 'Psalms 18');
    expect(of('SONG OF SOLOMON 1-2'), 'Song of Solomon 1, 2');
    expect(of('2\u00a0CHRONICLES 17-19'), '2 Chronicles 17 to 19');
    expect(of('PSALM 119:57-120'), 'Psalms 119');
    expect(of('1 KINGS 1:1–2:9'), '1 Kings 1, 2');
    expect(of('OBADIAH 1–JONAH 4'), 'Obadiah 1; Jonah 1 to 4');
    expect(of('2 JOHN 1–JUDE'), '2 John 1; 3 John 1; Jude 1');
    expect(of('JUDE'), 'Jude 1');
    expect([of('MONDAY, MARCH 18'), of('INITIAL CALL'), of(''), of('ISAIAH 99')], [null, null, null, null]);
  });

  group('for the midweek meeting', () {
    // The meeting is on Thursday the 11th; the one before was on the 4th.
    final isaiah = Chapters.at(23, 17), mine = Plan(from: 0, to: last, start: 0, begun: now, amount: 3, meeting: DateTime.thursday, days: 127);
    Daily on(int day, {Map<int, Set<int>> read = const {}, Plan? plan, Map<String, List<int>>? weeks}) => Daily(plan ?? mine, {for (final e in read.entries) '2027-03-${'${e.key}'.padLeft(2, '0')}': {for (final c in e.value) isaiah + c}}, const {}, now: DateTime(2027, 3, day), weeks: weeks ?? {'2027-03-08': [for (var i = 0; i < 4; i++) isaiah + i], '2027-03-15': [isaiah + 4, isaiah + 5]});
    List<int> its(Iterable<int> l) => [for (final c in l) c - isaiah];

    test('the chapters are spread over the days up to it', () {
      expect(its(on(5).portion), [0]);
      expect([for (final (d, l) in on(5).coming) [d.day, its(l)]], [[6, [1]], [7, [2]], [8, [3]]]);
      // Two days left, nothing read: two each.
      expect(its(on(9).portion), [0, 1]);
      expect(its(on(10).portion), [0, 1, 2, 3]);
      expect(its(on(11).portion), [0, 1, 2, 3], reason: 'what is left on the day itself');
      // A new week begins, and what wasn't read isn't carried along.
      expect(its(on(12).portion), [4]);
    });

    test('once it is read it rests, and the days in a row hold', () {
      final read = {5: {0, 1}, 6: {2}, 7: {3}};
      final d = on(9, read: read);
      expect((d.resting, d.doneToday, d.finished, d.part), (true, false, false, 1.0));
      expect(its(d.next), [4]);
      expect([for (final (day, l) in d.coming) [day.day, its(l)]], [[12, [4]], [13, [5]]]);
      expect(Daily(mine, d.read, {'2027-03-05', '2027-03-06', '2027-03-07'}, now: DateTime(2027, 3, 9), weeks: d.weeks).run, 3);
      // Read ahead on a free day: that lights up, and counts next week.
      expect(d.mark(d.today, [isaiah + 4]), {'c${isaiah + 4}': true, 'whole': true});
      expect(its(on(12, read: {...read, 9: {4}}).portion), [5]);
    });

    test('only on the days chosen, and a week without one', () {
      final p = Plan(from: 0, to: last, start: 0, begun: now, meeting: 4, days: 1 | 4); // Monday and Wednesday
      expect(its(on(8, plan: p).portion), [0, 1]);
      expect([for (final (d, l) in on(8, plan: p).coming) [d.day, its(l)]], [[10, [2, 3]]]);
      final none = on(8, weeks: {'2027-03-08': []}), unknown = on(8, weeks: {});
      expect([none.resting, none.weekOf(none.today)], [true, isEmpty]);
      expect((unknown.resting, unknown.weekOf(unknown.today)), (true, null));
      expect([none.end(), none.pace, none.next], [null, null, isEmpty]);
    });

    test('the own plan stays underneath', () {
      final back = Plan.of(mine.fields)!;
      expect((back.meeting, back.at(null).meeting, back.amount), (4, null, 3));
    });
  });

  test('reminders: only for days with something open, two weeks ahead', () {
    final d = at(plan(days: 31), {0: {0, 1, 2}});
    final all = Reminder.notices(d, 19 * 60, DateTime(2027, 3, 10, 12));
    expect(d.doneToday, true);
    expect(all.first.when, DateTime(2027, 3, 11, 19), reason: 'today is read');
    expect(all.first.text, startsWith('Genesis 4 to 6, about '));
    expect(all.map((n) => n.when.weekday).toSet(), {1, 2, 3, 4, 5});
    expect(all.last.text, all.first.text, reason: 'nothing was read meanwhile');
    final open = at(plan());
    expect(Reminder.notices(open, 11 * 60, DateTime(2027, 3, 10, 12)).first.when.day, 11, reason: 'that time is past');
    expect(Reminder.notices(open, 13 * 60, DateTime(2027, 3, 10, 12)).first.when.day, 10);
    expect(Reminder.notices(open, 13 * 60, DateTime(2027, 3, 10, 12), hide: true).first.text, 'Tap to read on.');
    expect(Reminder.notices(at(null), 1, now), isEmpty);
  });

  test('begun again on the day it was finished: nothing counts yet, until it\'s read again', () {
    final p = Plan(from: 0, to: 4, start: 0, begun: now, had: const {0, 1, 2, 3, 4});
    final d = at(p, {0: {0, 1, 2, 3, 4}}, {0});
    expect(d.finished, false);
    expect(d.portion, [0, 1, 2]);
    expect(d.open, [0, 1, 2]);
    expect(Plan.of(p.again(const [0]).fields)!.had, {1, 2, 3, 4});
    expect(at(p.again(const [0]), {0: {0, 1, 2, 3, 4}}, {0}).open, [1, 2]);
  });

  test('read out of order, or read before the plan', () {
    expect(at(plan(start: 100), {1: {101}}).portion, [100, 102, 103]);
    expect(at(plan(ago: 2), {5: {0, 1, 2}}).portion, [0, 1, 2]); // from an earlier plan
  });

  test('by a date: exactly done on it, also after days were missed', () {
    for (final (from, to) in [(0, last), (Chapters.greek, last), (0, 49)]) {
      for (final ahead in [30, 200, 365, 730]) {
        for (final days in [Plan.everyDay, 31, 64]) {
          final until = dayAfter(now, ahead), d = at(plan(from: from, start: from, to: to, much: Much.until, until: until, days: days));
          expect(daysTo(d.end()!, until), greaterThanOrEqualTo(0), reason: '$from $to $ahead $days');
        }
      }
    }
    expect(at(plan(much: Much.until, until: dayAfter(now, -3))).portion, [0, 1, 2]); // the day has passed: on at an ordinary pace
  });

  test('days off are left out, and don\'t break a row', () {
    // Monday to Friday; the 6th and 7th were a weekend.
    final d = at(plan(days: 31), {for (final i in [1, 2, 5, 6]) i: {i}}, {1, 2, 5, 6});
    expect(d.run, 4);
    expect(d.longest, 4);
    expect(at(plan(), {for (final i in [1, 2, 5, 6]) i: {i}}, {1, 2, 5, 6}).run, 2);
    expect(daysTo(now, at(plan(to: 14, amount: 1, days: 31)).end()!), 20); // 15 weekdays
  });

  test('where it leads, by the plan and by what was really read', () {
    // Three a day planned, three every other day read.
    final d = at(plan(ago: 20, amount: 3), {for (var i = 0; i < 10; i++) 20 - 2 * i: {3 * i, 3 * i + 1, 3 * i + 2}}, {for (var i = 0; i < 10; i++) 20 - 2 * i});
    expect(d.left.first, 30);
    expect(d.by(now), 32);
    expect(d.by(dayAfter(now, 10)), 62);
    expect(d.by(dayAfter(now, 10), mine: true), inInclusiveRange(43, 45));
    expect(d.end(mine: true)!.isAfter(d.end()!), true);
    expect(at(plan(ago: 1), {1: {0}}).pace, null); // too early to say
  });

  test('a plan from elsewhere that makes no sense is no plan', () {
    expect(Plan.of(const {}), null);
    expect(Plan.of({...plan().fields, 'to': 5000}), null);
    expect(Plan.of({...plan().fields, 'from': 'x'}), null);
    expect(Plan.of({...plan().fields, 'days': 0})!.days, Plan.everyDay);
    expect(Plan.of({...plan().fields, 'amount': -4})!.amount, 1);
    expect(Plan.of({...plan().fields, 'much': 'later'})!.much, Much.chapters);
    expect(Plan.of(plan(much: Much.until, until: now).fields)!.until, now);
  });

  test('days for reading are counted as one would on a calendar', () {
    for (final days in [Plan.everyDay, 31, 64, 5]) {
      final p = plan(days: days);
      for (var n = -2; n < 30; n++) {
        for (var s = 0; s < 7; s++) {
          final a = dayAfter(now, s);
          expect(p.between(a, dayAfter(a, n)), [for (var i = 0; i <= n; i++) if (p.on(dayAfter(a, i))) i].length);
        }
      }
    }
  });

  test('across the change of the clocks a day is a day', () {
    for (var d = DateTime(2027); d.year == 2027; d = dayAfter(d)) {
      expect(daysTo(d, dayAfter(d)), 1);
      expect(dayAfter(d).hour, 0);
    }
  });

  testWidgets('set a plan, read it chapter by chapter, and today lights up', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await settle(t);
    await t.tap(find.text('Bible').hitTestable().last);
    await settle(t);
    await t.tap(find.text('Daily reading'));
    await settle(t);
    await t.ensureVisible(find.text('Chapters'));
    await settle(t);
    await t.tap(find.text('Chapters').hitTestable());
    await settle(t);
    await t.ensureVisible(find.byTooltip('Less'));
    await settle(t);
    await t.tap(find.byTooltip('Less'));
    await settle(t);
    await t.tap(find.text('Start'));
    await settle(t, until: () => ark.daily.plan != null);
    expect(ark.daily.portion, [0, 1]);
    expect(find.text('Genesis 1, 2'), findsOneWidget);
    await t.ensureVisible(find.text('Read'));
    await t.tap(find.text('Read'));
    await settle(t);
    await t.scrollUntilVisible(find.byKey(const ValueKey('daily foot')), 400, scrollable: find.byType(Scrollable).hitTestable().last);
    await settle(t);
    await t.tap(find.text('Read, on to Genesis 2'));
    await settle(t, until: () => ark.daily.isRead(0));
    expect(ark.daily.doneToday, false);
    await t.scrollUntilVisible(find.byKey(const ValueKey('daily foot')), 400, scrollable: find.byType(Scrollable).hitTestable().last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Done for today'));
    await settle(t, until: () => ark.daily.doneToday);
    expect(ark.daily.lit(ark.daily.today), Lit.whole);
    // And back again.
    await t.tap(find.text('Undo'));
    await settle(t, until: () => !ark.daily.doneToday);
    expect(ark.daily.open, [1]);
    expect(ark.daily.lit(ark.daily.today), Lit.some);
  });

  testWidgets('reading ahead can be marked too', (t) async {
    final ark = await open(t, phone, samples: false, bible: true), today = dayOf(DateTime.now());
    await t.runAsync(() async {
      await ark.setPlan(Plan(from: 0, to: last, start: 0, begun: today, amount: 1));
      await ark.markRead(const [0]);
    });
    await settle(t);
    Go.of(t.element(find.byType(Scaffold).last)).verse(1, 2);
    await settle(t);
    await t.scrollUntilVisible(find.byKey(const ValueKey('daily foot')), 400, scrollable: find.byType(Scrollable).hitTestable().last);
    await settle(t);
    await t.tap(find.text('Mark as read'));
    await settle(t, until: () => ark.daily.isRead(1));
    expect((ark.daily.doneToday, ark.daily.left.first), (true, 2));
  });

  testWidgets('nothing runs over, with large letters on a narrow phone', (t) async {
    final ark = await open(t, const Size(320, 640), samples: false, bible: true);
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    nav.push(MaterialPageRoute<void>(builder: (_) => DailyPage(ark: ark))).ignore();
    await settle(t);
    await t.runAsync(() async {
      await ark.setPlan(Plan(from: 0, to: last, start: 0, begun: dayAfter(dayOf(DateTime.now()), -5)));
      for (var i = 5; i > 0; i--) {
        await ark.markRead([15 - 3 * i, 16 - 3 * i, 17 - 3 * i], day: dayAfter(dayOf(DateTime.now()), -i), whole: true);
      }
    });
    await settle(t);
    await t.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, -700));
    await settle(t);
    expect(find.text('At my pace'), findsOneWidget);
    expect(t.takeException(), null);
  });

  testWidgets('the meeting plan is chosen, learned and gone back from; the reminder follows', (t) async {
    final native = TestNative()..lets = true, ark = await open(t, phone, samples: false, bible: true, native: native);
    final today = dayOf(DateTime.now());
    await t.runAsync(() => ark.setPlan(Plan(from: 0, to: last, start: 0, begun: today, amount: 3)));
    openDaily(t.element(find.byType(Scaffold).first), ark);
    await settle(t);
    await t.tap(find.byTooltip('Your plan'));
    await settle(t);
    await t.tap(find.text('For the midweek meeting'));
    await settle(t);
    expect(find.text('How much?'), findsNothing);
    await t.tap(find.text('Save'));
    await settle(t, until: () => ark.noMeetings);
    expect((ark.daily.weekly, ark.noMeetings), (true, true));
    expect(find.text('Try again'), findsOneWidget);
    final to = ark.daily.meetingAfter(today);
    await t.runAsync(() => ark.save([(kind: 'setting', id: 'meetings', fields: {for (var i = 0; i < 3; i++) dayKey(dayAfter(to, 1 - to.weekday + 7 * i)): [700 + i * 3, 701 + i * 3, 702 + i * 3]})]));
    await settle(t);
    expect(find.text('Try again'), findsNothing);
    expect(ark.daily.portion.first, 700);
    await t.scrollUntilVisible(find.text('Remind me'), 200, scrollable: find.byType(Scrollable).last);
    await settle(t);
    await t.ensureVisible(find.text('Remind me'));
    await settle(t);
    await t.tap(find.text('Remind me'));
    await settle(t, until: () => native.notices.isNotEmpty);
    expect(ark.reminder.at, 1200);
    expect(native.notices, isNotEmpty);
    expect(native.notices.first.title, 'Reading for the meeting');
    native.lets = false;
    await t.runAsync(() => ark.reminder.set(null));
    expect(native.notices, isEmpty);
    expect(await t.runAsync(() => ark.reminder.set(600)), false);
    // Back to the own plan: where it was.
    await t.runAsync(() => ark.setPlan(ark.daily.plan!.at(null)));
    expect([ark.daily.weekly, ark.daily.portion], [false, [0, 1, 2]]);
  });
}
