import 'package:ark/jw/place.dart';
import 'package:ark/proof.dart';
import 'package:ark/reader/words.dart';
import 'package:ark/vault/change.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'try_ark.dart';

void main() {
  test('a title says whether the colour is on its words', () {
    const all = 'We do so, not because we must, but because we want to.';
    expect(fits('Not because we must', 'not because we must,', all), Fits.right);
    expect(fits('not because we must', '4:18) We do so', all), Fits.wrong);
    expect(fits('not because we must', null, all), Fits.wrong);
    expect(fits('Think about this again', 'not because', all), Fits.unsure, reason: 'his own title');
    expect(fits('because', 'we want to', all), Fits.unsure, reason: 'one word proves nothing');
    expect(fits('not because we', 'not because we must', all), Fits.unsure);
  });

  testWidgets('highlights in a publication are compared, and old ones of Ark put right first', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    const at = Place(symbol: 'w', issue: 202601, language: 0, document: 101);
    late String text;
    await t.runAsync(() async {
      final a = await ark.shelf.article(await ark.shelf.open(at.publication), 101), b = a.blocks.firstWhere((b) => b.pid == 7);
      text = b.text;
      List<Object?> words(Count c, String s) {
        final f = text.indexOf(s), w = c.touched(text, f, f + s.length, skip: b.skip)!;
        return [1, 7, w.first, w.last];
      }

      var seq = 0;
      Change jw(String kind, String id, Map<String, Object?> f) => Change(device: '${ark.vault.device}.jwtest', seq: ++seq, at: 1000 + seq, kind: kind, id: id, fields: f);
      const said = '1:1) And more';
      await ark.vault.receive([
        jw('mark', 'm1', {'colour': 1, 'place': at.key, 'words': [words(Count.usual, 'stand here')]}), jw('note', 'n1', {'title': 'stand here', 'text': '', 'mark': 'm1', 'place': at.key, 'block': [1, 7]}), //
        jw('mark', 'm2', {'colour': 2, 'place': at.key, 'words': [[1, 7, 0, 0]]}), jw('note', 'n2', {'title': said, 'text': '', 'mark': 'm2', 'place': at.key, 'block': [1, 7]}), //
      ]);
      await ark.save([(kind: 'mark', id: 'old', fields: {'colour': 3, 'place': at.key, 'words': [words(Count.usual.old, said)]})]);
      await ark.recount();
      expect(ark.records['mark/old']!['words'], [words(Count.usual, said)]);
      expect(ark.records['mark/old']!['count'], 2);
      final p = await prove(ark, (_, _) => true);
      expect((p.right, p.wrong.length, p.unread), (1, 1, 0));
      expect(p.wrong.single.title, said);
    });
    Navigator.of(t.element(find.byType(Scaffold).last)).push(MaterialPageRoute<void>(builder: (_) => ProofPage(ark: ark))).ignore();
    await settle(t);
    await t.tap(find.text('Check them'));
    await settle(t, until: () => find.text('Check again').evaluate().isNotEmpty);
    expect(find.textContaining('1 of 2 are on the very words'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
