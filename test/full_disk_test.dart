import 'dart:io';
import 'dart:typed_data';

import 'package:ark/vault/change.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

/// A disk that's full for as long as [full] says so, for the vault itself.
var full = false;

base class Disk extends IOOverrides {
  @override
  File createFile(String path) => path.endsWith('.vault') ? _F(super.createFile(path)) : super.createFile(path);
}

class _F implements File {
  _F(this.f);
  final File f;
  @override
  String get path => f.path;
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async => _R(await f.open(mode: mode));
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
  Future<RandomAccessFile> truncate(int n) => r.truncate(n);
  @override
  Future<RandomAccessFile> setPosition(int n) => r.setPosition(n);
  @override
  Future<RandomAccessFile> writeFrom(List<int> b, [int start = 0, int? end]) => full ? throw const FileSystemException('No space left on device') : r.writeFrom(b, start, end);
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
}
