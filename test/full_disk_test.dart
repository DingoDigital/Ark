import 'dart:io';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:ark/wrong.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// A disk that's full for as long as [full] says so, for the vault itself.
var full = false;

/// Half of it lands, and then it can't even be taken away again.
var torn = false;

base class Disk extends IOOverrides {
  @override
  File createFile(String path) => path.endsWith('.vault') || path.endsWith('.vault.now.part') ? _F(super.createFile(path)) : super.createFile(path);
}

class _F implements File {
  _F(this.f);
  final File f;
  @override
  String get path => f.path;
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async => _R(await f.open(mode: mode));
  @override
  Future<bool> exists() => f.exists();
  @override
  Future<Uint8List> readAsBytes() => f.readAsBytes();
  @override
  Future<File> rename(String to) => f.rename(to);
  @override
  Future<File> writeAsBytes(List<int> b, {FileMode mode = FileMode.write, bool flush = false}) => full || torn ? throw const FileSystemException('Cannot write', '', OSError('No space left on device', 28)) : f.writeAsBytes(b, mode: mode, flush: flush);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _R implements RandomAccessFile {
  _R(this.r);
  final RandomAccessFile r;
  @override
  Future<RandomAccessFile> lock([FileLock mode = FileLock.exclusive, int start = 0, int end = -1]) => r.lock(mode, start, end);
  @override
  Future<int> length() => r.length();
  @override
  Future<int> position() => r.position();
  @override
  Future<Uint8List> read(int n) => r.read(n);
  @override
  Future<void> close() => r.close();
  @override
  Future<RandomAccessFile> flush() => r.flush();
  @override
  Future<RandomAccessFile> truncate(int n) => torn ? throw const FileSystemException('Cannot cut', '', OSError('No space left on device', 28)) : r.truncate(n);
  @override
  Future<RandomAccessFile> setPosition(int n) => r.setPosition(n);
  @override
  Future<RandomAccessFile> writeFrom(List<int> b, [int start = 0, int? end]) async {
    if (torn) await r.writeFrom(b, 0, b.length ~/ 2);
    return full || torn ? throw const FileSystemException('Cannot write', '', OSError('No space left on device', 28)) : r.writeFrom(b, start, end);
  }
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;
  final secret = Secret(List.generate(20, (i) => i));
  setUp(() => dir = Directory.systemTemp.createTempSync('fresh'));
  tearDown(() => dir.deleteSync(recursive: true));
  Future<Vault> open() => IOOverrides.runWithIOOverrides(() => Vault.open('${dir.path}/a.vault', secret, device: 'a'), Disk());

  for (final crash in [false, true]) {
    test('the disk was full as something came in, then there was room again and it was written on (${crash ? 'stopped' : 'closed'})', () async {
      var v = await open();
      await v.write([(kind: 'note', id: 'n', fields: {'text': 'old'})]);
      full = true;
      await expectLater(v.receive(const [Change(device: 'b', seq: 1, at: 5, kind: 'note', id: 'm', fields: {'text': 'from b'})]), throwsA(isA<FileSystemException>()));
      full = false;
      await v.writeOn((kind: 'note', id: 'n', fields: {'text': 'an hour of writing'})); // said to be saved
      expect(v.records['note/n']!['text'], 'an hour of writing');
      if (crash) {
        final now = File('${dir.path}/a.vault.now').readAsBytesSync(), all = File('${dir.path}/a.vault').readAsBytesSync();
        await v.close();
        File('${dir.path}/a.vault.now').writeAsBytesSync(now);
        File('${dir.path}/a.vault').writeAsBytesSync(all);
      } else {
        await v.close();
      }
      v = await open();
      final text = v.records['note/n']!['text'];
      // Without a connection yet: something else is written first.
      await v.write([(kind: 'note', id: 'x', fields: {'text': 'else'})]);
      await v.receive(const [Change(device: 'b', seq: 1, at: 5, kind: 'note', id: 'm', fields: {'text': 'from b'})]);
      final later = v.records['note/n']!['text'];
      final clashes = v.records.clashes.length, size = v.records.waiting.length;
      await v.close();
      expect((text, later, clashes, size), ('an hour of writing', 'an hour of writing', 0, 0));
    });
  }

  group('Ark itself', () {
    final keys = TestKeys();
    Future<Ark> begin() => IOOverrides.runWithIOOverrides(() async {
          final a = Ark(folder: dir.path, keys: keys, native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9');
          await a.start();
          if (a.stage == Stage.fresh) await a.create();
          await a.setSync(false);
          return a;
        }, Disk());
    setUp(() {
      keys.kept = null;
      full = torn = false;
    });

    for (final half in [false, true]) {
      test('what was done while the disk was full is saved once there\'s room (${half ? 'half of it landed' : 'nothing landed'})', () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        var a = await begin();
        await a.saveNote('n', title: 'Title', text: 'First', colour: 1);
        half ? torn = true : full = true;
        await expectLater(a.saveNote('n', colour: 4), throwsA(isA<Exception>()));
        await expectLater(a.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 2), throwsA(isA<Exception>()));
        await expectLater(a.saveNote('n', text: 'Second'), throwsA(isA<Exception>()));
        expect(a.unsaved.value, 'There\'s no room left on this device.');
        expect(a.study.notes.single.text, 'Second', reason: 'it shows all the same');
        await a.saveStuck();
        expect(a.unsaved.value, isNotEmpty);
        full = torn = false;
        // The newest words, while the older ones still wait: they stay the newest.
        await a.saveNote('n', text: 'Third');
        await a.saveStuck();
        expect(a.unsaved.value, '');
        await a.close();
        a = await begin();
        expect((a.study.notes.single.text, a.study.notes.single.colour, a.records.of('mark').where((m) => '${m['words']}' != '[]').length), ('Third', 4, 1));
        await a.close();
      });
    }

    test('closing Ark saves what still waited', () async {
      var a = await begin();
      full = true;
      await expectLater(a.saveNote('n', title: 'T', text: 'Written and closed'), throwsA(isA<Exception>()));
      full = false;
      await a.close();
      a = await begin();
      expect(a.study.notes.single.text, 'Written and closed');
      await a.close();
    });
  });

  test('what went wrong is said in plain words', () {
    for (final e in [const FileSystemException('x', '/a/b', OSError('No space left on device', 28)), const SocketException('Failed host lookup'), StateError('x'), const FormatException('y')]) {
      expect(plainly(e), allOf(endsWith('.'), isNot(contains('Exception')), isNot(contains('/')), isNot(contains('errno'))));
    }
  });
}
