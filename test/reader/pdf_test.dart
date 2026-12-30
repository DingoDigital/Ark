import 'package:ark/reader/article.dart';
import 'package:ark/reader/own.dart';
import 'package:flutter_test/flutter_test.dart';

import '../made_up_pubs.dart' as pubs;

void main() {
  test('a PDF: a part for each page, and its words in the same pieces every time', () async {
    final b = pubs.pdf(), f = await OwnFile.read('Booklet.pdf', b), p = OwnPages('pdf', b);
    expect((f.name, f.jw, f.cover), ('Booklet', false, 'front'));
    expect(f.parts.map((p) => p.title), ['Page 1', 'Page 2: Two columns', 'Page 3']);
    final one = await p.article(f.parts[0].document, '0');
    // Highlights are kept by these numbers: when this fails, people's
    // highlights in PDFs move. Change the reading some other way.
    expect(one.blocks.map((b) => (b.pid, b.kind, b.text)), [
      (1, BlockKind.heading, 'A Made-up Booklet'),
      (2, BlockKind.text, 'Some made-up words stand here, enough to fill the first line of it, and the second line goes on where the first one stopped, (Rom. 12:2) and the last one is short.'),
      (3, BlockKind.text, 'The next paragraph stands a little lower on the page, and it is longer than the line that it began on.'),
      (4, BlockKind.small, 'Page one of the made-up booklet'),
    ]);
    // Every letter has its place on the page, from the top left.
    for (final b in one.blocks) {
      expect(one.plan!.letters[b.pid]!.length, b.text.length);
    }
    final first = one.plan!.letters[1]!.first!;
    expect(first.left, closeTo(60, 2));
    expect(first.bottom, closeTo(72, 2));
    final two = await p.article(f.parts[1].document, '1');
    expect(two.blocks.map((b) => b.text), ['The left column has a few lines of made-up words, and they go on in the right column, up to here.', 'KEEP GOING', 'After the heading comes this.']);
    expect((await p.article(f.parts[2].document, '2')).blocks, isEmpty);
    final front = await p.pdf!.picture(2, 306);
    expect((front.width, front.height), (306, 396));
    p.close();
  });
}
