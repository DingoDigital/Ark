import 'dart:math';

import 'package:ark/rich.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which words of [r] are bold.
String bold(Rich r) => [for (final l in r.lines) for (final p in l.pieces) if (p.style['bold'] == true) p.text].join('|');

void main() {
  final note = Rich.ops([
    {'insert': 'What I learned'}, {'insert': '\n', 'attributes': {'header': 2}},
    {'insert': 'Wait '}, {'insert': 'three seconds', 'attributes': {'bold': true}}, {'insert': ' before answering.\n'},
    {'insert': 'At work'}, {'insert': '\n', 'attributes': {'list': 'bullet'}},
    {'insert': 'At home'}, {'insert': '\n', 'attributes': {'list': 'bullet'}},
    {'insert': 'Call'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}},
  ]);
  const plain = 'What I learned\nWait three seconds before answering.\n• At work\n• At home\n☐ Call';

  test('JW Library gets clean plain words', () => expect(note.text, plain));

  test('untouched words: the rich version is used exactly as it was', () {
    for (final t in [plain, '$plain\n', plain.replaceAll('\n', '\r\n')]) {
      final r = Rich.on(t, note.kept);
      expect(r.changed, isFalse);
      expect(r.rich.kept, note.kept);
    }
  });

  test('words changed in JW Library keep the formatting around them', () {
    final r = Rich.on('What I learned today\nWait three whole seconds before you answer.\n• At work\n• At school\n• At home\n☑ Call\nA new line', note.kept);
    expect(r.changed, isTrue);
    expect(r.rich.text, 'What I learned today\nWait three whole seconds before you answer.\n• At work\n• At school\n• At home\n☑ Call\nA new line');
    expect(r.rich.lines.first.block, {'header': 2});
    expect(bold(r.rich), 'three whole seconds');
    expect(r.rich.lines[3].block, {'list': 'bullet'});
    expect(r.rich.lines[5].block, {'list': 'checked'});
    expect(r.rich.lines[6].block, isEmpty);
  });

  test('a rewritten note: the new words win, plain', () {
    final r = Rich.on('Something else entirely', note.kept);
    expect(r.rich.text, 'Something else entirely');
    expect(bold(r.rich), '');
  });

  test('numbered lines are counted at each depth, and what was kept before stays as it is', () {
    Map<String, Object?> end([int? deep]) => {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': ?deep}};
    final r = Rich.ops([{'insert': 'A'}, end(), {'insert': 'B', 'attributes': const {'bold': true}}, end(1), {'insert': 'C'}, end(1), {'insert': 'D'}, end()]);
    expect(r.text, '1. A\n1. B\n2. C\n2. D');
    // Older Arks counted on: no change by itself, and nothing lost.
    final old = Rich.on('1. A\n2. B\n3. C\n4. D', r.kept);
    expect((old.changed, old.rich.kept == r.kept, bold(old.rich)), (false, true, 'B'));
    final edited = Rich.on('1. A\n2. B\n3. C more\n4. D', r.kept);
    expect(edited.changed, isTrue);
    expect(edited.rich.text, contains('C more'));
  });

  test('damaged formatting never hides the words', () {
    for (final bad in ['{', '[]', '[{"insert": 5}]', '5', null]) {
      expect(Rich.on('Still here', bad).rich.text, 'Still here');
    }
  });

  test('Ark\'s first pages, with their signs, become rich', () {
    final r = Rich.on('# Opening\nAsk and **wait**.\n- One\n[x] Done', null, signs: true).rich;
    expect(r.text, 'Opening\nAsk and wait.\n• One\n☑ Done');
    expect(bold(r), 'wait');
  });

  test('2,000 random edits elsewhere: always exactly the new words, and the same twice', () {
    final r = Random(5);
    const bits = ['a', ' ', 'word', '\n', '• ', '- ', '1. ', '☐ ', '…', '“', '\n\n', 'é', '12:2', '.', '# '];
    const styles = [<String, Object?>{}, {'bold': true}, {'italic': true, 'color': '#5B3C88'}];
    for (var n = 0; n < 2000; n++) {
      final ops = <Map<String, Object?>>[
        for (var i = r.nextInt(8); i >= 0; i--) ...[
          {'insert': [for (var k = r.nextInt(5); k >= 0; k--) bits[r.nextInt(bits.length)]].join().replaceAll('\n', ' '), 'attributes': styles[r.nextInt(3)]},
          {'insert': '\n', 'attributes': [<String, Object?>{}, {'list': 'bullet'}, {'list': 'ordered'}, {'header': 1}][r.nextInt(4)]},
        ],
      ];
      final was = Rich.ops(ops);
      var t = was.text;
      for (var k = r.nextInt(4); k >= 0; k--) {
        final at = r.nextInt(t.length + 1), to = min(t.length, at + r.nextInt(6));
        t = t.replaceRange(at, to, bits[r.nextInt(bits.length)]);
      }
      final got = Rich.on(t, was.kept).rich, again = Rich.on(t, was.kept).rich;
      expect(got.kept, again.kept);
      // Bullets may be drawn as bullets again and a list renumbered; words may not change.
      String bare(String s) => s.split('\n').map((l) => l.replaceFirst(RegExp(r'^(•|-|☐|☑|\d+\.)( |$)'), '').trimRight()).join('\n').trimRight();
      expect(bare(got.text), bare(t), reason: '$ops\n---\n$t');
    }
  });
}
