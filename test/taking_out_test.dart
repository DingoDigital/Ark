import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:ark/ark.dart';
import 'package:ark/out/everything.dart';
import 'package:ark/rich.dart';
import 'package:ark/taking_out.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'inside_test.dart' show madeUpPicture;
import 'try_ark.dart';

void main() {
  /// Notes and studies with everything that can trip up a folder.
  Future<void> fill(Ark ark) async {
    final p = await ark.addPicture(madeUpPicture(300, 200));
    await ark.addAudio(utf8.encode('not really a sound'), 'My talk: "first"?', 'm4a');
    final clip = ark.clips.first.id;
    Future<void> leaf(String id, String title, Rich rich, [String section = '']) => ark.save([(kind: 'page', id: id, fields: {'title': title, 'text': rich.text, 'rich': rich.kept, 'section': section, 'modified': '2026-05-01T10:00:00Z'})]);
    await leaf('one', 'Con', Rich.ops([{'insert': 'See '}, {'insert': '\n'}, {'insert': const ScrollPart('two').op}, {'insert': '\n'}, {'insert': ClipPart(clip).op}, {'insert': '\n'}, {'insert': p.op}, {'insert': '\n'}]), 'Talks/Public: talks');
    await leaf('two', 'Same name', Rich.ops([{'insert': 'Second <b> & "quoted" Ελληνικά\n'}, {'insert': p.op}, {'insert': '\n'}]), 'Talks');
    await leaf('three', 'same NAME', Rich.ops([{'insert': 'Third\n'}]), 'Talks');
    await leaf('four', '../../up', Rich.ops([{'insert': 'Fourth\n'}]), '../..');
    await ark.saveNote('n', title: 'A note', text: 'With words');
  }

  testWidgets('everything comes out as files that lead to each other', (t) async {
    final ark = await open(t, phone);
    await t.runAsync(() async {
      await fill(ark);
      final dir = Directory.systemTemp.createTempSync('ark'), box = await FolderBox.fresh(dir.path, 'Ark'), again = await FolderBox.fresh(dir.path, 'Ark');
      expect(again.dir.path, endsWith('Ark (2)'));
      final done = await Everything(ark).into(box, (_) => true);
      expect((done.studies, done.notes, done.pictures, done.recordings), (ark.study.pages.length, ark.study.notes.length, 1, 1));
      final files = {for (final f in box.dir.listSync(recursive: true).whereType<File>()) f.path.substring(box.dir.path.length + 1).replaceAll(r'\', '/')};
      expect(files, containsAll(['index.html', 'Studies/Talks/Public talks/Con_.html', 'Studies/Talks/Same name.html', 'Studies/Talks/same NAME (2).html', 'Notes/On their own/A note.html', 'Recordings/My talk first.m4a', 'Highlights.html']));
      expect(files.where((f) => f.startsWith('.') || f.contains('/.')), isEmpty);
      expect(dir.listSync(), hasLength(2), reason: 'nothing next to its own folder');
      expect(File('${box.dir.path}/Recordings/My talk first.m4a').readAsStringSync(), 'not really a sound');
      // Every link and picture on every page is there.
      final link = RegExp('(?:href|src)="([^"]*)"');
      var n = 0;
      for (final f in files.where((f) => f.endsWith('.html'))) {
        for (final m in link.allMatches(File('${box.dir.path}/$f').readAsStringSync())) {
          if (m[1]!.startsWith('http')) continue;
          final to = Uri.parse('file:///x/${f.split('/').map(Uri.encodeComponent).join('/')}').resolve(m[1]!.replaceAll('&#39;', '\'').replaceAll('&amp;', '&'));
          expect(files, contains(Uri.decodeFull(to.path).substring(3)), reason: 'in $f');
          n++;
        }
      }
      expect(n, greaterThan(files.length));
      final con = File('${box.dir.path}/Studies/Talks/Public talks/Con_.html').readAsStringSync();
      expect(con, contains('../../../Studies/Talks/Same%20name.html'));
      expect(con, contains('Recordings/My%20talk%20first.m4a'));
      // Of a publication only the place.
      expect(File('${box.dir.path}/Highlights.html').readAsStringSync(), contains('yellow'));
      final to = Platform.environment['OUT'];
      if (to != null) Process.runSync('cp', ['-r', box.dir.path, to]);
      clear(dir);
    });
  });

  testWidgets('on a phone it\'s one .zip, and nothing stays behind', (t) async {
    final ark = await open(t, phone), native = ark.native as TestNative;
    await t.runAsync(() => fill(ark));
    await t.pumpWidget(MaterialApp(home: TakeOutPage(ark: ark)));
    await t.ensureVisible(find.text('Make a .zip'));
    await t.pumpAndSettle();
    await t.tap(find.text('Make a .zip'));
    for (var i = 0; i < 8 && find.textContaining('Start with "index"').evaluate().isEmpty; i++) {
      await settle(t, until: () => find.textContaining('Start with "index"').evaluate().isNotEmpty);
    }
    expect(find.textContaining('Start with "index"'), findsOneWidget);
    expect(native.savedAs, matches(RegExp(r'^Ark \d{4}-\d\d-\d\d\.zip$')));
    final zip = ZipDecoder().decodeBytes(native.saved!, verify: true);
    expect(zip.files.map((f) => f.name), containsAll(['index.html', 'Studies/Talks/Same name.html', 'Recordings/My talk first.m4a']));
    expect(utf8.decode(zip.findFile('Studies/Talks/Same name.html')!.content), contains('Second &lt;b&gt; &amp; &quot;quoted&quot; Ελληνικά'));
    expect(TakeOutPage.between(ark).existsSync(), isFalse);
    if (Platform.environment['OUT'] case final to?) File('$to/out.zip').writeAsBytesSync(native.saved!);
  });

  testWidgets('stopped halfway, nothing is left; and what a closed Ark left is cleared', (t) async {
    final ark = await open(t, phone);
    await t.runAsync(() async {
      await fill(ark);
      final zip = TakeOutPage.between(ark), box = ZipBox(zip.path);
      var n = 0;
      await expectLater(Everything(ark).into(box, (_) => ++n < 3), throwsA(isA<Stopped>()));
      await box.close();
      expect(zip.existsSync(), isTrue);
      await clearTakenOut(ark);
      expect(zip.existsSync(), isFalse);
    });
  });
}
