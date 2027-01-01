import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

/// Sound to AAC and back, with what Android, iOS and Windows have for it.
/// Samples are 16 bits, one channel. Everything is done off the screen's thread.
class SoundCode {
  const SoundCode();
  static const _line = MethodChannel('sound_code');
  static final bool can = Platform.isAndroid || Platform.isIOS || Platform.isWindows;

  /// Starts a file at [path]: AAC in ADTS, which can be read up to wherever it
  /// stops, so nothing is lost if the app is closed in the middle. [rate]: 44100 or 48000.
  Future<int> begin(String path, int rate, {int bits = 64000}) async {
    if (!Platform.isWindows) return (await _line.invokeMethod<int>('begin', {'path': path, 'rate': rate, 'bits': bits}))!;
    return _sure(await Isolate.run(() => _Dll.begin(path, rate, bits)));
  }

  Future<void> add(int file, Uint8List pcm) async {
    if (!Platform.isWindows) return _line.invokeMethod('add', {'id': file, 'pcm': pcm});
    // A few milliseconds of work: not worth a thread of its own.
    _sure(pcm.length < 200000 ? _Dll.add(file, pcm) : await Isolate.run(() => _Dll.add(file, pcm)));
  }

  /// Finishes the file.
  Future<void> end(int file) async => Platform.isWindows ? _sure(await Isolate.run(() => _Dll.end(file))) : await _line.invokeMethod('end', {'id': file});

  /// Opens a sound file of any kind the device knows, from memory. Its rate and
  /// length; [read] gives its samples.
  Future<({int id, int rate, Duration length})> open(Uint8List bytes) async {
    final List<int> got;
    if (Platform.isWindows) {
      got = await Isolate.run(() => _Dll.open(bytes));
      _sure(got[0]);
    } else {
      got = (await _line.invokeListMethod<int>('open', {'bytes': bytes}))!;
    }
    return (id: got[0], rate: got[1], length: Duration(milliseconds: got[2]));
  }

  /// The samples from [from] to [to], fewer at the end of the file.
  Future<Uint8List> read(int id, Duration from, Duration to) async {
    final a = from.inMilliseconds, b = to.inMilliseconds;
    if (!Platform.isWindows) {
      final got = (await _line.invokeMethod<Uint8List>('read', {'id': id, 'from': a, 'to': b}))!;
      // It lies somewhere in the message it came in; samples have to begin at an even place.
      return got.offsetInBytes.isEven ? got : Uint8List.fromList(got);
    }
    return Isolate.run(() => _Dll.read(id, a, b));
  }

  Future<void> close(int id) async => Platform.isWindows ? _Dll.close(id) : await _line.invokeMethod('close', {'id': id});

  static int _sure(int got) => got < 0 ? throw PlatformException(code: 'sound', message: 'Windows said ${(got & 0xffffffff).toRadixString(16)}') : got;
}

/// Windows: Media Foundation, in `windows/sound_code.cpp`. Zero or more is
/// well; anything below is what Windows said.
abstract final class _Dll {
  static final _lib = DynamicLibrary.open('sound_code.dll');
  static final _begin = _lib.lookupFunction<Int32 Function(Pointer<Utf16>, Int32, Int32), int Function(Pointer<Utf16>, int, int)>('sc_begin');
  static final _add = _lib.lookupFunction<Int32 Function(Int32, Pointer<Uint8>, Int32), int Function(int, Pointer<Uint8>, int)>('sc_add');
  static final _end = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>('sc_end');
  static final _open = _lib.lookupFunction<Int32 Function(Pointer<Uint8>, Int32, Pointer<Int32>), int Function(Pointer<Uint8>, int, Pointer<Int32>)>('sc_open');
  static final _read = _lib.lookupFunction<Int32 Function(Int32, Int32, Int32, Pointer<Uint8>, Int32), int Function(int, int, int, Pointer<Uint8>, int)>('sc_read');
  static final _close = _lib.lookupFunction<Void Function(Int32), void Function(int)>('sc_close');
  static final _rate = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>('sc_rate');

  static T _with<T>(Uint8List bytes, T Function(Pointer<Uint8>) work) {
    final p = malloc<Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      p.asTypedList(bytes.length).setAll(0, bytes);
      return work(p);
    } finally {
      malloc.free(p);
    }
  }

  static int begin(String path, int rate, int bits) {
    final p = path.toNativeUtf16();
    try {
      return _begin(p, rate, bits);
    } finally {
      malloc.free(p);
    }
  }

  static int add(int file, Uint8List pcm) => _with(pcm, (p) => _add(file, p, pcm.length));
  static int end(int file) => _end(file);
  static void close(int id) => _close(id);

  static List<int> open(Uint8List bytes) {
    final about = malloc<Int32>(2);
    try {
      final id = _with(bytes, (p) => _open(p, bytes.length, about));
      return [id, about[0], about[1]];
    } finally {
      malloc.free(about);
    }
  }

  static Uint8List read(int id, int from, int to) {
    final room = ((to - from) * _rate(id) ~/ 1000 + 8192) * 2, p = malloc<Uint8>(room);
    try {
      final n = SoundCode._sure(_read(id, from, to, p, room));
      return Uint8List.fromList(p.asTypedList(n));
    } finally {
      malloc.free(p);
    }
  }
}
