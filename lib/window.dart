import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// The window's place and size on Windows, kept in a small file beside the
/// vault. If anything about it fails, Ark simply opens where Windows puts it.

final class _Placement extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int flags;
  @Uint32()
  external int show;
  @Int32()
  external int minX, minY, maxX, maxY, left, top, right, bottom;
}

const _hidden = 0, _normal = 1, _small2 = 2, _max = 3, _min = 6, _back = 9, _closing = 0x10;

/// What the title bar asks of this window. Nothing where there's none.
class Pane {
  const Pane();
  bool get full => Platform.isWindows && Window._zoomed(Window._mine()) != 0;
  void _do(int how) => Platform.isWindows ? Window._show(Window._mine(), how) : null;
  void minimise() => _do(_min);

  /// Over the other windows, also when it was put away.
  void front() {
    if (!Platform.isWindows) return;
    final w = Window._mine();
    if (Window._small(w) != 0) Window._show(w, _back);
    Window._over(w);
  }

  /// A little window over all the others, in the middle of the screen where the
  /// mouse is. Not where Ark is what's being used: it has room enough then.
  void small() {
    if (!Platform.isWindows || _was != null) return;
    final w = Window._mine(), front = Window._front();
    if (w == 0) return;
    using((a) {
      final p = a<_Placement>();
      p.ref.length = sizeOf<_Placement>();
      if (Window._get(w, p) == 0) return;
      final at = a<Int32>(2), about = a<Int32>(10), by = Window._dpi(w) / 96;
      Window._mouse(at);
      about[0] = 40;
      if (Window._about(Window._screen(at[0] & 0xffffffff | at[1] << 32, 2), about) == 0) return;
      final wide = (470 * by).round(), high = (330 * by).round();
      _was = (front == w ? 0 : front, p.ref.show, p.ref.minX, p.ref.minY, p.ref.maxX, p.ref.maxY, p.ref.left, p.ref.top, p.ref.right, p.ref.bottom);
      if (p.ref.show != _normal) Window._show(w, _back);
      if (Window._zoomed(w) != 0) Window._show(w, _back);
      Window._place(w, -1, (about[5] + about[7] - wide) ~/ 2, (about[6] + about[8] - high) ~/ 2, wide, high, 0x40);
    });
    Window._over(w);
  }

  /// Ark as it was, and the program that was used in front again.
  void large() {
    final was = _was;
    if (was == null) return;
    _was = null;
    final w = Window._mine();
    Window._place(w, -2, 0, 0, 0, 0, 0x13);
    using((a) {
      final p = a<_Placement>();
      p.ref
        ..length = sizeOf<_Placement>()
        ..show = was.$2 == _small2 ? _min : was.$2
        ..minX = was.$3
        ..minY = was.$4
        ..maxX = was.$5
        ..maxY = was.$6
        ..left = was.$7
        ..top = was.$8
        ..right = was.$9
        ..bottom = was.$10;
      Window._set(w, p);
    });
    if (was.$1 != 0) Window._over(was.$1);
  }

  static (int, int, int, int, int, int, int, int, int, int)? _was;

  /// Whether that little window is what's there now.
  bool get isSmall => _was != null;

  /// Has Ctrl+Alt+A for Ark, in every program, or lets it go. False if another
  /// program has it. The window does it (tool/titlebar.mjs).
  bool quick(bool on) => Platform.isWindows && Window._ask(Window._mine(), 0x8007, on ? 1 : 0, 0) == 1;

  void turn() => _do(full ? _back : _max);

  /// Asks, as the cross always did: what's open is saved first.
  void shut() => Platform.isWindows ? Window._post(Window._mine(), _closing, 0, 0) : null;
}

class Window {
  Window(String folder) : _file = File('$folder/window.json');
  final File _file;
  static final _user = DynamicLibrary.open('user32.dll');
  static final _find = _user.lookupFunction<IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>), int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)>('FindWindowExW');
  static final _owner = _user.lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>), int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');
  static final _get = _user.lookupFunction<Int32 Function(IntPtr, Pointer<_Placement>), int Function(int, Pointer<_Placement>)>('GetWindowPlacement');
  static final _set = _user.lookupFunction<Int32 Function(IntPtr, Pointer<_Placement>), int Function(int, Pointer<_Placement>)>('SetWindowPlacement');
  static final _show = _user.lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('ShowWindow');

  static final _small = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsIconic');
  static final _over = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('SetForegroundWindow');
  static final _zoomed = _user.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsZoomed');
  static final _post = _user.lookupFunction<Int32 Function(IntPtr, Uint32, IntPtr, IntPtr), int Function(int, int, int, int)>('PostMessageW');
  static final _ask = _user.lookupFunction<IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr), int Function(int, int, int, int)>('SendMessageW');
  static final _front = _user.lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');
  static final _dpi = _user.lookupFunction<Uint32 Function(IntPtr), int Function(int)>('GetDpiForWindow');
  static final _mouse = _user.lookupFunction<Int32 Function(Pointer<Int32>), int Function(Pointer<Int32>)>('GetCursorPos');

  /// The point goes as one number: across in its lower half.
  static final _screen = _user.lookupFunction<IntPtr Function(Int64, Uint32), int Function(int, int)>('MonitorFromPoint');
  static final _about = _user.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetMonitorInfoW');
  static final _place = _user.lookupFunction<Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32), int Function(int, int, int, int, int, int, int)>('SetWindowPos');
  static const mine = Pane();

  String _last = '';
  bool _full = false;

  /// This very program's window; another Ark's is left alone.
  static int _mine() => using((a) {
        final kind = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(allocator: a), who = a<Uint32>();
        for (var w = _find(0, 0, kind, nullptr); w != 0; w = _find(0, w, kind, nullptr)) {
          _owner(w, who);
          if (who.value == pid) return w;
        }
        return 0;
      });

  /// Before the first picture: the window is still hidden then.
  void restore() {
    try {
      final j = jsonDecode(_file.readAsStringSync()) as Map<String, Object?>, w = _mine();
      final [left, top, right, bottom] = (j['at']! as List).cast<int>();
      if (w == 0 || right - left < 300 || bottom - top < 300) return;
      _full = j['full'] == true;
      using((a) {
        final p = a<_Placement>();
        p.ref.length = sizeOf<_Placement>();
        if (_get(w, p) == 0) return;
        // Windows brings it back into sight if that screen is gone.
        p.ref
          ..show = _hidden
          ..flags = 0
          ..left = left
          ..top = top
          ..right = right
          ..bottom = bottom;
        _set(w, p);
      });
    } catch (_) {}
  }

  /// Once it shows.
  void shown() {
    try {
      if (_full) _show(_mine(), _max);
    } catch (_) {}
  }

  void keep() {
    if (mine.isSmall) return;
    try {
      final w = _mine();
      if (w == 0) return;
      using((a) {
        final p = a<_Placement>();
        p.ref.length = sizeOf<_Placement>();
        // Put away in the taskbar or hidden says nothing about its place.
        if (_get(w, p) == 0 || p.ref.show != _normal && p.ref.show != _max) return;
        final now = jsonEncode({'at': [p.ref.left, p.ref.top, p.ref.right, p.ref.bottom], 'full': p.ref.show == _max});
        if (now != _last) _file.writeAsStringSync(_last = now);
      });
    } catch (_) {}
  }
}
