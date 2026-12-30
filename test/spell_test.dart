import 'dart:io';

import 'package:ark/spell.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Speller s;
  late Directory dir;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ark');
    s = Speller();
    await s.open(dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));
  List<String> wrong(String t) => [for (final f in s.line(t)) if (!f.grammar) t.substring(f.from, f.to)];
  List<String> said(String t) => [for (final f in s.line(t)) if (f.grammar) '${t.substring(f.from, f.to)} > ${f.better.first}'];

  test('every English is right', () {
    expect(wrong('The colour and the color of a grey, gray centre or center; to organise and organize, travelling and traveling, honour, labor, judgement and judgment'), isEmpty);
    expect(wrong("Don't you’ll it's o'clock, the prophet's words, Paul’s letters, they've, wouldn't"), isEmpty);
  });

  test('mistakes are found, and what was meant comes first', () {
    expect(wrong('I recieve teh leter becuase it is definately mine'), ['recieve', 'teh', 'leter', 'becuase', 'definately']);
    for (final (a, b) in const [('recieve', 'receive'), ('teh', 'the'), ('becuase', 'because'), ('alot', 'a lot'), ('dont', "don't"), ('Freind', 'Friend')]) {
      expect(s.suggest(a).first, b);
    }
    expect(s.suggest('definately'), contains('definitely'));
  });

  test('names, addresses, numbers and other languages are left alone', () {
    expect(wrong('Met Kowalczyk and Oyelaran at jw.org, me@exampel.com, NWTSTY, 3rd, w21, §4'), isEmpty);
    expect(wrong('Im Anfang erschuf Gott die Himmel und die Erde'), isEmpty);
  });

  test('words are learned from publications, once, and kept', () async {
    expect(wrong('the zorbled made-up frindle'), ['zorbled', 'frindle']);
    await s.learn('a', ['A zorbled thing. Quimbeth had a frindle, and Quimbeth’s frindles.']);
    expect(wrong('the zorbled made-up frindle'), isEmpty);
    expect(s.suggest('Quimbteh').first, 'Quimbeth');
    expect(wrong('In Quimbteh there was'), ['Quimbteh']);
    await s.learn('own 1', ['a private snorfle'], keep: false);
    expect(wrong('a snorfle there'), isEmpty);
    await s.settled();
    final again = Speller();
    await again.open(dir.path);
    expect((again.knows('frindle'), again.knows('snorfle'), again.knowsSource('a'), again.knowsSource('own 1')), (true, false, true, false));
    expect(File('${dir.path}/words.json').readAsStringSync(), isNot(contains('snorfle')));
  });

  test('names with the marks of how they are spoken', () async {
    await s.learn('b', ['Then Zorʹi·quel went up to Aʹi.']);
    expect(wrong('Zoriquel and Zorʹi·quel of Aʹi, i.e. Meʹraʹi was there'), isEmpty);
    expect(said('from Aʹi to Midʹi·an was a way, Me·rarʹi too'), isEmpty);
    expect(wrong('Jehova'), ['Jehova']);
    expect(s.suggest('Zoriqel').first, 'Zoriquel');
  });

  test('a little grammar, and nothing that is right', () {
    expect(said('i think he could of gone to the the hall'), ['i > I', 'could of > could have', 'the the > the']);
    expect(said('It was a apple, an house and a hour'), ['a > an', 'an > a', 'a > an']);
    expect(said('It is more then that'), ['more then > more than']);
    expect(said('We was glad , he don’t know'), ['We was > We were', ' , > ,', 'he don’t > he doesn’t']);
    expect(said('He had had an honest one that that man, by the might of a unanimous few, a European, used at a university for an hour; holy, holy, holy. An X, a uniform, an umbrella. More then came. One of you was there. Does he have it? i.e. this'), isEmpty);
    s.set(spelling: true, grammar: false, fixSpelling: false, fixGrammar: false, mine: const {});
    expect(said('a apple'), isEmpty);
    s.set(spelling: false, grammar: true, fixSpelling: false, fixGrammar: false, mine: const {});
    expect(wrong('teh a apple'), isEmpty);
  });

  test('only what is certain is put right by itself, and only when asked', () {
    String fixed(String t) => switch (s.fix(t, t.length)) { null => t, final f => t.replaceRange(f.from, f.to, f.put) };
    expect(fixed('teh'), 'teh');
    s.set(spelling: true, grammar: true, fixSpelling: true, fixGrammar: false, mine: const {'zog'});
    for (final (a, b) in const [('teh', 'the'), ('I recieve', 'I receive'), ('becuase', 'because'), ('i', 'i'), ('zog', 'zog'), ('Brokne', 'Brokne'), ('colour', 'colour'), ('color', 'color'), ('dont', "don't")]) {
      expect(fixed(a), b);
    }
    s.set(spelling: true, grammar: true, fixSpelling: false, fixGrammar: true, mine: const {});
    expect(fixed('and i'), 'and I');
    expect(fixed('could of'), 'could have');
    expect(fixed('teh'), 'teh');
  });
}
