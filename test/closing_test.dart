// Ark closes while it's still learning words: nothing is written after that.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'safe_test.dart' show fresh;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('closed is closed: no file comes after it', () async {
    final late = <String>[];
    for (var i = 0; i < 25; i++) {
      final dir = Directory.systemTemp.createTempSync('closing');
      final ark = await fresh(dir, 'a');
      final learning = ark.learnFrom('w', i + 1, [for (var n = 0; n < 300; n++) 'Zorbel$n and Quendrix$n walked']);
      await Future<void>.delayed(Duration(milliseconds: i % 5));
      await ark.close();
      String files() => [for (final f in dir.listSync(recursive: true)) f.path].join(' ');
      final before = files();
      await learning;
      await Future<void>.delayed(const Duration(milliseconds: 40));
      if (files() != before) late.add('$i ${files().split(' ').toSet().difference(before.split(' ').toSet())} gone ${before.split(' ').toSet().difference(files().split(' ').toSet())}'.replaceAll(dir.path, ''));
      dir.deleteSync(recursive: true);
    }
    expect(late, isEmpty);
  });
}
