import 'dart:ffi';
import 'dart:io';

import 'package:ark/window.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// The little window for a quick note, on a real Windows: small over
/// everything and back to what it was; and Ctrl+Alt+A. Run with "sound"
/// ticked (docs/PIPELINE.md).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final user = Platform.isWindows ? DynamicLibrary.open('user32.dll') : DynamicLibrary.process();
  const kind = 'FLUTTER_RUNNER_WIN32_WINDOW', line = MethodChannel('ark');

  (int, int, int, int) rect(int w) => using((a) {
        final r = a<Int32>(4);
        user.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetWindowRect')(w, r);
        return (r[0], r[1], r[2], r[3]);
      });

  testWidgets('the window goes small and comes back', (t) async {
    await t.pumpWidget(const MaterialApp(home: Text('Made up')));
    final w = using((a) => user.lookupFunction<IntPtr Function(Pointer<Utf16>, Pointer<Utf16>), int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW')(kind.toNativeUtf16(allocator: a), nullptr));
    final show = user.lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('ShowWindow'), zoomed = user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsZoomed'), put = user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsIconic');
    Future<void> rest() => Future<void>.delayed(const Duration(milliseconds: 700));
    show(w, 9);
    await rest();
    final was = rect(w);
    // ignore: avoid_print
    print('SOUND window $was');
    for (final (name, how, still) in [('as it is', 9, () => zoomed(w) == 0 && put(w) == 0), ('full', 3, () => zoomed(w) != 0), ('put away', 6, () => put(w) != 0)]) {
      show(w, how);
      await rest();
      Window.mine.small();
      await rest();
      final s = rect(w);
      expect((s.$3 - s.$1) / (s.$4 - s.$2), closeTo(470 / 330, .02), reason: '$name: $s');
      expect((zoomed(w), put(w), Window.mine.isSmall), (0, 0, true), reason: name);
      Window.mine.large();
      await rest();
      expect(still(), isTrue, reason: '$name: back as it was');
      show(w, 9);
      await rest();
      expect(rect(w), was, reason: name);
    }
  }, skip: !Platform.isWindows);

  testWidgets('the keys are heard', (t) async {
    var heard = 0;
    line.setMethodCallHandler((c) async => c.method == 'quick' ? heard++ : null);
    expect(Window.mine.quick(true), isTrue);
    final press = user.lookupFunction<Void Function(Uint8, Uint8, Uint32, IntPtr), void Function(int, int, int, int)>('keybd_event');
    for (final (k, up) in const [(0x11, 0), (0x12, 0), (0x41, 0), (0x41, 2), (0x12, 2), (0x11, 2)]) {
      press(k, 0, up, 0);
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(heard, 1);
    expect(Window.mine.quick(false), isTrue);
  }, skip: !Platform.isWindows);
}
