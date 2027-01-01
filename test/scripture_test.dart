import 'package:ark/scripture.dart';
import 'package:ark/study.dart';
import 'package:flutter_test/flutter_test.dart';

String cites(String t) => citesIn(t).map((c) => c.name).join(' | ');

void main() {
  test('every way a verse is written', () {
    for (final t in ['Genesis 1:1', 'Ge 1:1', 'Gen 1:1', 'Gen. 1:1', 'ge 1:1', 'GEN. 1:1', 'gen1:1', 'Ge 1: 1']) {
      expect(cites('See $t.'), 'Genesis 1:1', reason: t);
    }
    expect(cites('Gen 1:1-5'), 'Genesis 1:1-5');
    expect(cites('Gen. 1:1–5'), 'Genesis 1:1-5');
    expect(cites('Genesis 1:1, 2'), 'Genesis 1:1, 2');
    expect(cites('Ge 1:1, 3-5, 9'), 'Genesis 1:1, 3-5, 9');
    expect(cites('Ge 1:1, 2; Leviticus 5:2-5'), 'Genesis 1:1, 2 | Leviticus 5:2-5');
    expect(cites('(Matt. 5:3; 6:9, 10; Rom. 12:2)'), 'Matthew 5:3 | Matthew 6:9, 10 | Romans 12:2');
    expect(cites('1 Cor. 13:4-8; 2 Tim. 3:1, 1 John 4:8'), '1 Corinthians 13:4-8 | 2 Timothy 3:1 | 1 John 4:8');
    expect(cites('Ge 1:1, 2 Timothy 1:3'), 'Genesis 1:1 | 2 Timothy 1:3');
    expect(cites('Song of Sol. 8:6, Ps. 83:18, psalm 1:1'), 'Song of Solomon 8:6 | Psalms 83:18 | Psalms 1:1');
    expect(cites('Jude 3, Philem. 6 and Philippians 4:6'), 'Jude 1:3 | Philemon 1:6 | Philippians 4:6');
    expect(cites('Isa. 52:13–53:2'), 'Isaiah 52:13 on');
  });

  test('however it was typed', () {
    for (final t in ['Deuteronomy 12:5', 'deuteronomy 12:5', 'Deuteronomy  12:5', 'Deuteronomy 12 : 5', 'Deut 12:5', 'Deu. 12:5', 'Dt 12:5', 'Deuteronomy 12v5', 'Deuteronomy 12 v. 5', 'Deuteronomy 12 verse 5', 'Deuteronomy chapter 12 verse 5', 'Deuteronomy 12.5', 'read Deuteronomy 12:5.']) {
      expect(cites(t), 'Deuteronomy 12:5', reason: t);
    }
    for (final t in ['I mark 12.5 metres', 'Mark 12.5%', 'Acts 5 volts 3']) {
      expect(cites(t), '', reason: t);
    }
  });

  test('every book, by its name, its short name and as the publications write it', () {
    for (final b in books) {
      for (final n in [b.name, b.short, '${b.short}.', b.name.toLowerCase()]) {
        expect(cites('x $n 1:1'), '${b.name} 1:1', reason: n);
      }
    }
  });

  test('what is no scripture is left alone', () {
    for (final t in ['I am 5:30 late', 'it is 1:15', 'Romans 99:1', 'at 12:30', 'legend 1:1', 'Genesis', 'Mark 5 people']) {
      expect(cites(t), '', reason: t);
    }
    expect(citesIn('Ge 1:99', last: (_, _) => 31), isEmpty);
  });

  test('part a, b or c of a verse', () {
    Cite one(String t) => citesIn(t).single;
    expect(one('See Romans 12:2b.').name, 'Romans 12:2b');
    expect(one('Rom. 12:2b-3a').name, 'Romans 12:2b-3a');
    expect(one('Romans 12:2 a friend').letters, isEmpty);
    expect(one('Romans 12:2ab').said(2, 'x'), 'x');
    // At the strongest pause near the middle.
    const two = 'The boat left the harbour early; but the old sailor stayed at home.', none = 'The boat left the harbour early that day';
    expect(one('Romans 12:2a').said(2, two), 'The boat left the harbour early;');
    expect(one('Romans 12:2b').said(2, two), 'but the old sailor stayed at home.');
    // Not sure: all of it, and the letter stays in the name.
    expect(one('Romans 12:2b').part(2, none), isNull);
    expect(one('Romans 12:2b').said(2, none), none);
    const three = 'The boat left the harbour early. The old sailor stayed at home. His daughter watched the waves.';
    expect(one('Romans 12:2c').said(2, three), 'His daughter watched the waves.');
  });

  test('each knows where it stands, so it can be the link itself', () {
    const t = 'As Gen 1:1, 2; 2:4 says.';
    expect(citesIn(t).map((c) => t.substring(c.start, c.end)), ['Gen 1:1, 2', '2:4']);
  });
}
