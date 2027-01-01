import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'years.dart';

/// `SEEDS=100-140 DAYS=300 flutter test test/years_test.dart` lives through more.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final asked = Platform.environment['SEEDS']?.split('-').map(int.parse).toList() ?? const [1, 3], days = int.parse(Platform.environment['DAYS'] ?? '90');
  for (var seed = asked.first; seed <= asked.last; seed++) {
    test('years of use, number $seed', () async {
      final y = Years(seed);
      await y.begin();
      for (var i = 0; i < days && y.wrong.isEmpty; i++) {
        await y.day();
        if (i % 30 == 29 && y.wrong.isEmpty) await y.level();
      }
      // ignore: avoid_print
      print('YEARS $seed: ${y.days} days, ${y.came} backups, ${y.files} files, ${y.restored} restored (${y.unsure} unsure, ${y.tags} tags), ${y.twice} kept beside, ${y.asked} asked (${y.needless} needlessly), ${y.wrong.length} wrong');
      await y.end();
      expect(y.wrong, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
