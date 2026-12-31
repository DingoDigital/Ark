import 'package:ark/jw/place.dart';
import 'package:ark/reader/seek.dart';
import 'package:ark/search.dart';
import 'package:ark/study.dart';
import 'package:ark/topics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Made up, as every text in these tests.
  final ix = Index<String>([
    'The harbour keeper lit a lantern when the storm came',
    'A lantern hung by the door of the old mill',
    'Nebuchadnezzar looked at the great statue in his dream',
    'Children were running along the beach with a kite',
    'The baker forgave his brother and shared the bread',
    'Bread was sold at the market every morning',
    'Everlasting hills stood behind the village',
    for (var i = 0; i < 40; i++) 'Filler line number $i about the boats and nets and rope',
  ], (s) => [(s, 1)]);
  String? first(String q) => ix.find(q).firstOrNull?.item;

  test('finds words out of order, in other forms and misspelt', () {
    expect(first('storm lantern harbour'), startsWith('The harbour'));
    expect(first('harber lantirn'), startsWith('The harbour'));
    expect(first('kid run beach'), startsWith('Children'));
    expect(first('nebuchadnezer dream'), startsWith('Nebuchadnezzar'));
    expect(first('forgive brother'), startsWith('The baker'));
    expect(first('ever lasting hills'), startsWith('Everlasting'));
  });

  test('shows nothing rather than just anything', () {
    expect(ix.find(''), isEmpty);
    expect(ix.find('the'), isEmpty);
    expect(ix.find('helicopter'), isEmpty);
    expect(ix.find('lantern harbour storm').length, lessThan(4));
  });

  test('scriptures are understood however they are typed', () {
    String? at(String s) => switch (spotIn(s)) { null => null, final a => spotName(a) };
    expect(at('jhon 3 16'), 'John 3:16');
    expect(at('3:16 john'), 'John 3:16');
    expect(at('ps 8318'), 'Psalms 83:18');
    expect(at('a quiet morning'), isNull);
  });

  test('every well-known story has a place, and is found by its name', () {
    for (final t in topics.items) {
      expect(t.at, isNotEmpty, reason: t.name);
      for (final c in t.at) {
        expect(c.chapter, inInclusiveRange(1, books[c.book - 1].chapters), reason: t.name);
      }
      expect(topicsFor(t.name).map((h) => h.item), contains(t), reason: t.name);
    }
    expect(topicsFor('good samaratin').first.item.name, 'The good Samaritan');
    expect(topicsFor('rope and nets'), isEmpty);
  });

  test('slips in a magazine or a month are put right', () {
    final a = Asked.read('watchtwoer feburary 2020');
    expect(a.symbols, contains('w'));
    expect((a.month, a.year), (2, 2020));
  });

  test('a ticked box is not something typed, and gives a publication no place', () {
    const at = Place(symbol: 'lff', document: 1);
    const tick = Answer('a', at, 'tt1', '0'), typed = Answer('b', at, 'tt2', '10 nets');
    expect((tick.tick, typed.tick), (true, false));
    expect(Study(notes: const [], marks: const [], answers: const {1: [tick]}).used, isEmpty);
    expect(Study(notes: const [], marks: const [], answers: const {1: [tick, typed]}).used, {at.publication});
  });
}
