import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// What Ark asks of the phone or PC. The Android side is `tool/MainActivity.kt`.
class Native {
  const Native();
  static const _line = MethodChannel('ark');

  /// Calls [ready] whenever something was shared to Ark or opened with it, and
  /// [installed] with what became of an update.
  void listen(void Function() ready, {void Function(String)? installed}) => _line.setMethodCallHandler((c) async => switch (c.method) { 'incoming' => ready(), 'install' => installed?.call('${c.arguments}'), _ => null });

  /// Has Android take in the newer Ark at [path]: 'asked', or 'allow' when Ark
  /// must be let first.
  Future<String?> install(String path) => _line.invokeMethod<String>('install', path);

  /// The shared file, once.
  Future<Uint8List?> incoming() async => Platform.isAndroid ? _line.invokeMethod<Uint8List>('take') : null;

  Future<Uint8List?> pick() async {
    // Android doesn't know the .jwlibrary kind, so every file is shown there.
    final f = await openFile(acceptedTypeGroups: [if (!Platform.isAndroid) const XTypeGroup(label: 'JW Library backup', extensions: ['jwlibrary'])]);
    return f?.readAsBytes();
  }

  /// A backup made by Ark, and where it lies if that can be known.
  Future<(String, Uint8List)?> pickCopy() async {
    final f = await openFile(acceptedTypeGroups: [if (!Platform.isAndroid) const XTypeGroup(label: 'Ark backup', extensions: ['arkcopy'])]);
    return f == null ? null : (f.path, await f.readAsBytes());
  }

  Future<String?> pickFolder() => getDirectoryPath();

  Future<Uint8List?> pickPicture() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Pictures', extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic'], mimeTypes: ['image/*'])]);
    if (f == null) return null;
    if (await f.length() > 80000000) throw PlatformException(code: 'big', message: 'That picture is over 80 MB, which is too big.');
    return f.readAsBytes();
  }

  /// A sound file, and its name.
  Future<(String, Uint8List)?> pickSound() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Audio', extensions: ['m4a', 'mp3', 'wav', 'aac', 'ogg', 'opus', 'flac', 'mp4'], mimeTypes: ['audio/*'])]);
    if (f == null) return null;
    if (await f.length() > 300000000) throw PlatformException(code: 'big', message: 'That file is over 300 MB, which is too big for now.');
    return (f.name, await f.readAsBytes());
  }

  /// A file to read, and its name.
  Future<(String, Uint8List)?> pickBook() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Publications', extensions: ['epub', 'docx', 'txt', 'html', 'htm', 'pdf', 'jwpub'], mimeTypes: ['application/epub+zip', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'text/plain', 'text/html', 'application/pdf', 'application/octet-stream']),
    ]);
    if (f == null) return null;
    if (await f.length() > 200000000) throw PlatformException(code: 'big', message: 'That file is over 200 MB, which is too big for now.');
    return (f.name, await f.readAsBytes());
  }

  /// Keeps the microphone on while the phone's screen is off.
  Future<void> recording(bool on) async => Platform.isAndroid ? _line.invokeMethod<void>('recording', on) : null;

  /// Asks where to put it. False if that was cancelled.
  Future<bool> save(String name, Uint8List bytes) async {
    if (Platform.isAndroid) return await _line.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ?? false;
    final to = await getSaveLocation(suggestedName: name, acceptedTypeGroups: [name.endsWith('.jwlibrary') ? const XTypeGroup(label: 'JW Library backup', extensions: ['jwlibrary']) : name.endsWith('.arkcopy') ? const XTypeGroup(label: 'Ark backup', extensions: ['arkcopy']) : XTypeGroup(label: 'Audio', extensions: [name.split('.').last])]);
    if (to == null) return false;
    await File(to.path).writeAsBytes(bytes, flush: true);
    return true;
  }

  /// The screen's fastest rate, or 60 a second to spare the battery.
  Future<void> fast(bool on) async => Platform.isAndroid ? _line.invokeMethod<void>('fast', on) : null;

  /// What Android says about the screen's rate, and whether it saves battery.
  Future<({double now, double best, bool saver})?> rate() async {
    final r = Platform.isAndroid ? await _line.invokeMapMethod<String, Object?>('rate') : null;
    return r == null ? null : (now: r['now']! as double, best: r['best']! as double, saver: r['saver'] == true);
  }

  /// Whether Ark's screen is kept out of the recent apps and screenshots.
  Future<void> private(bool on) async => Platform.isAndroid ? _line.invokeMethod<void>('private', on) : null;

  /// Windows keeps a program's old icon for as long as it likes. This tells it
  /// to look again. True once it's been told.
  bool freshIcon() {
    if (!Platform.isWindows) return false;
    DynamicLibrary.open('shell32.dll').lookupFunction<Void Function(Int32, Uint32, Pointer<Void>, Pointer<Void>), void Function(int, int, Pointer<Void>, Pointer<Void>)>('SHChangeNotify')(0x08000000, 0x1000, nullptr, nullptr);
    return true;
  }

  /// jw.org's own share link: JW Library opens it where it's installed.
  Future<bool> verse(int book, int chapter, int verse) => _jw('bible=${'$book'.padLeft(2, '0')}${'$chapter'.padLeft(3, '0')}${'$verse'.padLeft(3, '0')}');
  Future<bool> document(int id) => _jw('docid=$id');
  Future<bool> _jw(String what) => launchUrl(Uri.parse('https://www.jw.org/finder?srcid=share&wtlocale=E&$what'), mode: LaunchMode.externalApplication);
}
