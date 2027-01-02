import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/backups.dart';
import 'package:ark/desktop.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/folder.dart';
import 'package:ark/notes.dart';
import 'package:ark/vault/intake.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import '../app_test.dart' show phone, surface;
import '../try_ark.dart';
import 'made_up.dart';

final sep = Platform.pathSeparator;
const quick = Duration(milliseconds: 20);

/// A made-up Packages folder with a JW Library that's running: its database is
/// open, and what it wrote last is only in the log.
({String packages, Database db, String path}) running({int schema = 16}) {
  final root = Directory.systemTemp.createTempSync('packages'), at = Directory('${root.path}${sep}WatchtowerBibleandTractSo.1234_x${sep}LocalState')..createSync(recursive: true);
  Directory('${root.path}/Another.App_x/LocalState').createSync(recursive: true);
  File('${root.path}/Another.App_x/LocalState/userData.db').writeAsStringSync('not ours');
  final path = '${at.path}${sep}userData.db';
  File(path).writeAsBytesSync(Backup.open(madeUp()).database);
  final db = sqlite3.open(path)..execute('pragma journal_mode = wal; pragma wal_autocheckpoint = 0; pragma user_version = $schema');
  addTearDown(() {
    db.close();
    root.deleteSync(recursive: true);
  });
  return (packages: root.path, db: db, path: path);
}

void note(Database db, String guid, [String title = 'Just now']) => db.execute("insert into Note (Guid, Title, Content) values ('$guid', '$title', 'words')");
Map<String, List<int>> files(String packages) => {for (final f in Directory(packages).listSync(recursive: true).whereType<File>()) f.path: f.readAsBytesSync()};

/// Does it as the app would, and waits for it.
Future<T> does<T>(WidgetTester t, Future<T> Function() work) async {
  T? got;
  var done = false;
  work().then((v) {
    got = v;
    done = true;
  }).ignore();
  await settle(t, until: () => done, sure: true);
  return got as T;
}

void main() {
  test('finds the notes deeper, under another drive, and of a JW Library beside Packages', () {
    final root = Directory.systemTemp.createTempSync('deep'), far = Directory.systemTemp.createTempSync('far');
    addTearDown(() => root.deleteSync(recursive: true));
    addTearDown(() => far.deleteSync(recursive: true));
    File made(String path) => File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    final packages = '${root.path}/Packages', deep = made('$packages/WatchtowerBible.JWLibrary_x/LocalCache/Local/org.jw/library/data/UserData/userData.db');
    made('$packages/Another.App_x/LocalCache/userData.db');
    String plain(File f) => f.path.replaceAll(r'\', '/'); // as Windows has them too
    expect(jwFolders(packages).map(plain), [plain(deep)]);
    made('${far.path}/LocalState/UserData/userData.db');
    Link('$packages/WatchtowerBible.Moved_x').createSync(far.path);
    expect(jwFolders(packages).length, 2);
    made('${root.path}/JW Library/user_data.sqlite');
    expect(jwFolders(packages, [root.path]).length, 3);
  });

  test('without notes it says what is there, and no publication or person', () {
    final root = Directory.systemTemp.createTempSync('someone'), packages = '${root.path}/Packages', app = '$packages/WatchtowerBible.JWLibrary_x';
    addTearDown(() => root.deleteSync(recursive: true));
    for (var i = 0; i < 20; i++) {
      Directory('$app/LocalState/Publications/abc_$i').createSync(recursive: true);
    }
    File('$app/LocalState/store/main.db')..createSync(recursive: true)..writeAsStringSync('1234');
    final said = jwLook(packages).join('\n').replaceAll(r'\', '/');
    expect(said, allOf(contains('LocalState/Publications: 20 folders'), contains('main.db, 4'), isNot(contains('abc_1')), isNot(contains('someone'))));
    expect(jwLook('${root.path}/nowhere').single, contains('no Packages folder'));
  });

  test('reads it while it\'s open, with what is only in the log, and leaves every byte alone', () async {
    final jw = running();
    note(jw.db, 'LIVE');
    final before = files(jw.packages);
    expect(jwFolders(jw.packages).single.path, jw.path);
    final t = (await readFolder(jw.path, wait: quick))!;
    expect(t.holding['note/LIVE']!['title'], 'Just now');
    expect(t.holding['note/N-1'], Backup.open(madeUp()).read()['note/N-1']);
    expect(t.log, greaterThan(0));
    expect(files(jw.packages), before);
    expect(await readFolder(jw.path, known: t.mark, wait: quick), isNull);
    // The settled database makes a whole backup.
    final whole = Backup.open(Backup.open(madeUp()).fresher(t.database, DateTime.now())!);
    expect(whole.read(), t.holding);
    // JW Library goes on as if nothing had been.
    note(jw.db, 'LATER');
    expect(jw.db.select('pragma integrity_check').first.values.first, 'ok');
    expect((await readFolder(jw.path, known: t.mark, wait: quick))!.holding, contains('note/LATER'));
  });

  test('a half-written log, another version, no database, nothing there', () async {
    final jw = running();
    note(jw.db, 'WHOLE');
    final cut = File('${jw.path}-wal').readAsBytesSync();
    note(jw.db, 'HALF');
    final db = File(jw.path).readAsBytesSync(), log = File('${jw.path}-wal').readAsBytesSync();
    final h = Backup.holdingOf(Backup.settled(db, Uint8List.sublistView(log, 0, cut.length + 700)));
    expect((h.containsKey('note/WHOLE'), h.containsKey('note/HALF')), (true, false));
    expect(() => Backup.settled(Uint8List(4000), Uint8List(0)), throwsA(isA<BackupError>()));
    expect(() => Backup.settled(Uint8List.sublistView(db, 0, db.length ~/ 2), Uint8List(0)), throwsA(anything));
    await expectLater(readFolder(running(schema: 17).path, wait: quick), throwsA(isA<BackupError>().having((e) => e.message, 'says', contains('format 17'))));
    expect(jwFolders('${jw.packages}/nowhere'), isEmpty);
  });

  test('while it\'s being written it waits, and never reads a mixture', () async {
    final jw = running();
    var n = 0, stop = false;
    final writing = Future(() async {
      while (!stop) {
        jw.db.execute('begin');
        note(jw.db, 'A${++n}');
        note(jw.db, 'B$n');
        jw.db.execute('commit');
        if (n % 20 == 0) jw.db.execute('pragma wal_checkpoint(truncate)');
        await Future<void>.delayed(Duration(milliseconds: n % 7 == 0 ? 40 : 2));
      }
    });
    var read = 0;
    for (var i = 0; i < 12; i++) {
      try {
        final h = (await readFolder(jw.path, wait: const Duration(milliseconds: 8)))!.holding;
        read++;
        expect(h.keys.where((k) => k.startsWith('note/A')).length, h.keys.where((k) => k.startsWith('note/B')).length);
      } on BackupError {
        // It was busy: that's the right answer too.
      }
    }
    stop = true;
    await writing;
    expect(read, greaterThan(0));
  });

  testWidgets('it says what is new, and only a tap takes it in', (t) async {
    final jw = running(), ark = await open(t, surface, samples: false);
    final f = ark.folderOfJw = JwFolder(ark, packages: jw.packages, possible: true, host: 'TEST PHONE', wait: quick);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: Backups(ark: ark)))).ignore();
    await settle(t);
    await t.runAsync(() async {
      // A backup came first; then things went on in JW Library.
      await ark.take(await Ark.look(madeUp()), ours: true);
      note(jw.db, 'NEW');
      jw.db.execute("delete from TagMap where NoteId = 2; delete from Note where Guid = 'N-2'; update Note set Title = 'Better' where Guid = 'N-1'");
      await f.due();
    });
    await settle(t);
    expect(f.wrong, '');
    expect(find.text('On this PC: 1 new note, 1 changed, 2 deleted'), findsOneWidget);
    expect(ark.records['note/NEW'], isNull);
    expect(ark.records['note/N-2']!.gone, isFalse);
    // Written in Ark meanwhile: another field of the same note stays.
    await t.runAsync(() => ark.save([(kind: 'note', id: 'N-1', fields: {'text': 'Mine'})]));
    await t.tap(find.text('Take in'));
    await settle(t, until: () => f.news == null && !f.busy);
    await settle(t);
    expect(ark.records['note/NEW']?['title'], 'Just now');
    expect((ark.records['note/N-1']!['title'], ark.records['note/N-1']!['text']), ('Better', 'Mine'));
    expect(ark.records['note/N-2']!.gone, isTrue);
    expect(ark.sources, hasLength(1));
    // The file to restore starts from what's there now.
    final made = await t.runAsync(() => ark.make(ark.sources.single));
    expect(Backup.open(made!.bytes).read()['note/NEW'], isNotNull);

    // Nothing new: nothing said, nothing written.
    final had = ark.records.digest;
    await does(t, () => f.look(again: true));
    expect((f.news, ark.records.digest), (null, had));
    // "Not these" stays quiet until something else changes there.
    note(jw.db, 'UNWANTED');
    await does(t, () => f.look());
    expect(f.news!.notes, 1);
    await does(t, f.leave);
    await does(t, () => f.look());
    expect(f.news, isNull);
    note(jw.db, 'MORE');
    await does(t, () => f.look());
    expect(f.news!.notes, 2);

    // Off is off, and the report names nothing of what's in it.
    await does(t, () => ark.choose('jw folder', 0));
    f.looked = null;
    await does(t, f.due);
    expect(f.looked, isNull);
    final report = await does(t, f.report);
    expect(report, allOf(contains('Notes 6'), contains('same device as a backup you brought in: yes'), isNot(contains('Just now')), isNot(contains(jw.packages))));
    expect(t.takeException(), isNull);
  });

  testWidgets('it is only read whole when something was written there', (t) async {
    final jw = running(), ark = await open(t, surface, samples: false);
    final f = JwFolder(ark, packages: jw.packages, possible: true, host: 'x', wait: quick);
    await t.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await f.look();
      }
      expect(f.reads, 1);
      note(jw.db, 'NEW');
      await f.look();
      expect((f.reads, (f.news?.added ?? 0) > 0), (2, true));
      await f.look();
      expect((f.reads, (f.news?.added ?? 0) > 0), (2, true), reason: 'still told');
      // Over a place in the small file that was there before.
      jw.db.execute("update Note set Title = 'Other' where Guid = 'NEW'");
      await f.look();
      expect(f.reads, 3);
    });
    f.dispose();
  });

  testWidgets('much gone at once is asked about first', (t) async {
    final jw = running(), ark = await open(t, surface, samples: false);
    final f = JwFolder(ark, packages: jw.packages, possible: true, host: 'x', wait: quick);
    await t.runAsync(() async {
      for (var i = 0; i < 30; i++) {
        note(jw.db, 'K$i');
      }
      expect((await f.take()).result, IntakeResult.done);
      jw.db.execute('delete from TagMap; delete from Note');
      expect((await f.take()).result, IntakeResult.askFirst);
      expect(ark.records['note/K1']!.gone, isFalse);
      expect((await f.take(sure: true)).result, IntakeResult.done);
      expect(ark.records['note/K1']!.gone, isTrue);
    });
    f.dispose();
  });

  testWidgets('keys: tabs, search, new note, back, larger, the list', (t) async {
    final ark = await open(t, surface);
    Future<void> press(List<LogicalKeyboardKey> held, LogicalKeyboardKey k) async {
      for (final h in held) {
        await t.sendKeyDownEvent(h);
      }
      await t.sendKeyEvent(k);
      for (final h in held) {
        await t.sendKeyUpEvent(h);
      }
      await settle(t);
    }

    const ctrl = LogicalKeyboardKey.controlLeft, alt = LogicalKeyboardKey.altLeft, shift = LogicalKeyboardKey.shiftLeft;
    await press([alt], LogicalKeyboardKey.digit7);
    expect(find.text('Appearance'), findsWidgets);
    await press([], LogicalKeyboardKey.escape);
    expect(find.text('New note').hitTestable(), findsOneWidget);
    await press([ctrl], LogicalKeyboardKey.equal);
    expect(ark.appSize, 1.1);
    await press([ctrl], LogicalKeyboardKey.digit0);
    expect(ark.appSize, 1.0);
    await press([ctrl], LogicalKeyboardKey.keyN);
    expect(find.byType(NotePage), findsOneWidget);
    await press([alt], LogicalKeyboardKey.arrowLeft);
    expect(find.byType(NotePage), findsNothing);
    await press([], LogicalKeyboardKey.f1);
    expect(find.text('Everything larger'), findsOneWidget);
    // The list has the keys to itself; Esc closes only it.
    await press([ctrl], LogicalKeyboardKey.keyN);
    await press([], LogicalKeyboardKey.escape);
    expect(find.text('Everything larger'), findsNothing);
    expect(find.byType(NotePage).hitTestable(), findsNothing, reason: 'the list was open');
    await press([ctrl], LogicalKeyboardKey.keyF);
    expect(find.byType(TextField).hitTestable(), findsWidgets);
    await press([ctrl, shift], LogicalKeyboardKey.keyN);
    expect(t.takeException(), isNull);
  });

  testWidgets('Take in says it is busy from the press until the card goes, never the button again', (t) async {
    final jw = running(), ark = await open(t, phone, samples: false);
    note(jw.db, 'NEW');
    final f = ark.folderOfJw = JwFolder(ark, packages: jw.packages, possible: true, host: 'x', wait: quick);
    await does(t, f.look);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: FolderCard(ark: ark)))).ignore();
    await settle(t);
    final button = find.widgetWithText(FilledButton, 'Take in').hitTestable();
    await t.tap(button);
    await t.pump();
    expect((button.evaluate().length, find.byType(TakingIn).evaluate().length), (0, 1), reason: 'heard at once');
    for (var i = 0; i < 400 && f.taking; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 16));
      expect(button, findsNothing);
      if (f.taking) expect(find.byType(TakingIn), findsOneWidget);
    }
    await settle(t);
    expect((f.taking, find.byType(TakingIn).evaluate().length, find.text('JW Library has something new').hitTestable().evaluate().length), (false, 0, 0));
    expect(ark.study.notes, isNotEmpty);
  });

  testWidgets('the panel fits a small window', (t) async {
    final jw = running(), ark = await open(t, phone, samples: false);
    ark.folderOfJw = JwFolder(ark, packages: jw.packages, possible: true, host: 'x', wait: quick);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: Backups(ark: ark)))).ignore();
    await settle(t);
    await does(t, ark.folderOfJw.look);
    await t.scrollUntilVisible(find.text('Test it'), 200, scrollable: find.byType(Scrollable).last);
    await t.ensureVisible(find.text('Test it'));
    await settle(t);
    await t.tap(find.text('Test it').hitTestable());
    await settle(t, until: () => find.textContaining('Read and checked').evaluate().isNotEmpty);
    expect(find.textContaining('Read and checked'), findsOneWidget, reason: t.widgetList<SelectableText>(find.byType(SelectableText)).map((s) => s.data).join());
    expect(Press.values, hasLength(12));
    expect(t.takeException(), isNull);
  });
}
