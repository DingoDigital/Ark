import 'dart:math';

import 'package:ark/study.dart';

/// Made-up notes, so the screens can be tried before import exists.
/// Nothing here comes from anyone's real data.
Study sampleStudy(DateTime now) {
  int b(String short) => books.firstWhere((x) => x.short == short).number;
  DateTime ago(int days, int hour, int minute) => DateTime(now.year, now.month, now.day - days, hour, minute);

  final marks = <Mark>[
    Mark(3, b('Ro'), 12, 1, 3, 13), Mark(4, b('Ro'), 12, 2, 2, 16), Mark(1, b('Ro'), 12, 2, 24, 32),
    Mark(2, b('Ro'), 12, 5, 7, 14), Mark(1, b('Ro'), 12, 9, 0, 6), Mark(1, b('Ro'), 12, 10, 8, 17),
    Mark(2, b('Ro'), 12, 12, 0, 11), Mark(3, b('Ro'), 12, 15, 1, 10), Mark(5, b('Ro'), 12, 18, 3, 13),
    Mark(6, b('Ro'), 12, 21, 7, 15), Mark(2, b('Ro'), 8, 38, 4, 20), Mark(3, b('Ro'), 15, 4, 0, 14),
    Mark(1, b('Pr'), 3, 5, 0, 9), Mark(2, b('Php'), 4, 6, 5, 21), Mark(3, b('Mt'), 6, 33, 2, 15),
    Mark(5, b('Ps'), 119, 105, 0, 8), Mark(6, b('Jas'), 1, 19, 6, 19),
  ];
  const often = {'Ps': 34, 'Pr': 26, 'Mt': 30, 'Isa': 17, 'Joh': 15, 'Ge': 13, 'Ac': 13, '1Co': 14, 'Heb': 11, 'Lu': 12, 'Re': 10, 'Jas': 8, 'Eph': 9, 'Php': 7, 'Da': 8, 'Job': 6, '1Pe': 7, 'Ec': 6, 'Ro': 9};
  final r = Random(7);
  for (final book in books) {
    for (var i = often[book.short] ?? r.nextInt(4); i > 0; i--) {
      final start = r.nextInt(14);
      marks.add(Mark(1 + r.nextInt(6), book.number, 1 + r.nextInt(book.chapters), 1 + r.nextInt(12), start, start + 3 + r.nextInt(14)));
    }
  }

  return Study(marks: marks, notes: [
    Note(title: 'What shapes my thinking', text: 'Ask at the end of the day: what did I feed my mind? The change starts there, before anything shows on the outside.', changed: ago(0, 9, 4), device: 'Phone', colour: 4, book: b('Ro'), chapter: 12, verse: 2, tags: const ['Talks']),
    Note(title: 'Pray first, then decide', text: 'Not after the plan is made. Bring it up while it can still change.', changed: ago(0, 8, 31), device: 'Surface', colour: 1, book: b('Pr'), chapter: 3, verse: 5, tags: const ['Decisions']),
    Note(title: 'Three parts', text: 'Asking, thanking, then leaving it there. The third is the hard one.', changed: ago(1, 21, 15), device: 'Phone', colour: 2, book: b('Php'), chapter: 4, verse: 6, tags: const ['Prayer']),
    Note(title: 'Family worship idea', text: 'Each of us names one thing we put first this week.', changed: ago(1, 18, 40), device: 'Surface', colour: 3, book: b('Mt'), chapter: 6, verse: 33, tags: const ['Family']),
    Note(title: 'To ask on Sunday', text: 'Who could use a ride next month?\nWhat helped them most when they were new?', changed: ago(2, 20, 5), device: 'Phone', tags: const ['Family']),
    Note(title: 'A lamp, then a light', text: 'A lamp shows the next step. A light shows the road.', changed: ago(3, 7, 50), device: 'Phone', colour: 5, book: b('Ps'), chapter: 119, verse: 105, tags: const ['Talks']),
    Note(title: 'Quick to listen', text: 'Wait three seconds before answering. Try it at work first.', changed: ago(4, 12, 20), device: 'Phone', colour: 6, book: b('Jas'), chapter: 1, verse: 19, tags: const ['Decisions']),
    Note(title: 'Take the lead', text: 'Be first to greet. Do not wait to be noticed.', changed: ago(17, 19, 0), device: 'Surface', colour: 1, book: b('Ro'), chapter: 12, verse: 10, tags: const ['Family']),
    Note(title: 'Three things that go together', text: 'Joy, holding on, and prayer. Each keeps the other two alive.', changed: ago(18, 19, 0), device: 'Phone', colour: 2, book: b('Ro'), chapter: 12, verse: 12, tags: const ['Prayer']),
    Note(title: 'How to win', text: 'Do the good thing first. It leaves no room for the other.', changed: ago(18, 19, 9), device: 'Phone', colour: 6, book: b('Ro'), chapter: 12, verse: 21, tags: const ['Decisions']),
    Note(title: 'Nothing left off the list', text: 'Read it slowly and put my own worry in the list.', changed: ago(26, 6, 45), device: 'Phone', colour: 2, book: b('Ro'), chapter: 8, verse: 38, tags: const ['Prayer']),
    Note(title: 'Why the old accounts matter', text: 'Comfort comes through what was written long before.', changed: ago(31, 10, 0), device: 'Surface', colour: 3, book: b('Ro'), chapter: 15, verse: 4, tags: const ['Talks']),
  ]);
}
