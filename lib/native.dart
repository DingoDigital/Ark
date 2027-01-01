import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'reminder.dart' show Notice;
import 'toasts.dart';

/// What Ark asks of the phone or PC. The Android side is `tool/MainActivity.kt`,
/// the iPhone's `tool/AppDelegate.swift`.
class Native {
  const Native();
  static const _line = MethodChannel('ark');

  /// Calls [ready] whenever something was shared to Ark or opened with it, and
  /// [installed] with what became of an update, [reminded] when a reminder was tapped.
  void listen(void Function() ready, {void Function(String)? installed, void Function()? reminded, void Function()? quick}) {
    Toasts.opened = reminded;
    _line.setMethodCallHandler((c) async => switch (c.method) { 'incoming' => ready(), 'install' => installed?.call('${c.arguments}'), 'reminded' => reminded?.call(), 'quick' => quick?.call(), _ => null });
  }

  // Reminders

  bool get notifies => phone || Platform.isWindows;

  /// Asks to be let, where the device wants that. False if Ark isn't.
  Future<bool> mayNotify() async => Platform.isWindows ? Toasts.can() : await _line.invokeMethod<bool>('may notify') ?? false;

  /// What the device says by itself from now on, in place of what it had.
  Future<void> remind(List<Notice> all) async => Platform.isWindows
      ? Toasts.set(all)
      : _line.invokeMethod<void>('remind', [for (final n in all) {'when': [n.when.year, n.when.month, n.when.day, n.when.hour, n.when.minute], 'title': n.title, 'text': n.text}]);

  /// Whether a tap on a reminder started Ark. Says so once.
  Future<bool> wasReminded() async => Platform.isWindows ? Toasts.started() : phone && (await _line.invokeMethod<bool>('was reminded') ?? false);

  /// Has Android take in the newer Ark at [path]: 'asked', or 'allow' when Ark
  /// must be let first.
  Future<String?> install(String path) => _line.invokeMethod<String>('install', path);

  /// Lets Android delete its own copy of an update that was never put in.
  Future<void> forgetInstalls() => _line.invokeMethod<void>('forget installs');

  /// What Android was asked to start Ark for: words that were shared, or what was
  /// chosen where its icon is held. Each comes once.
  Future<Map<String, Object?>?> asked() async => Platform.isAndroid ? _line.invokeMapMethod<String, Object?>('asked') : null;

  /// Back to the app that was there before.
  Future<void> away() async => Platform.isAndroid ? _line.invokeMethod<void>('away') : null;

  /// The next file that was shared, with its name; each comes once.
  Future<(String, Uint8List)?> incoming() async => phone ? _named(await _line.invokeMapMethod<String, Object?>('take')) : null;

  /// The phone's own list of files, with every file in it: it doesn't know kinds
  /// like .jwlibrary and .jwpub, so asked for those it greys them out, and the
  /// usual way of choosing one gives it another ending and leaves a copy behind.
  Future<(String, Uint8List)?> _choose([String? kind]) async => _named(await _line.invokeMapMethod<String, Object?>('pick', kind));
  static (String, Uint8List)? _named(Map<String, Object?>? f) => f == null ? null : (f['name']! as String, f['bytes']! as Uint8List);

  Future<Uint8List?> pick() async {
    if (phone) return (await _choose())?.$2;
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'JW Library backup', extensions: ['jwlibrary'])]);
    return f?.readAsBytes();
  }

  /// A backup made by Ark, and where it lies if that can be known.
  Future<(String, Uint8List)?> pickCopy() async {
    if (Platform.isIOS) return _choose();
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
    if (Platform.isIOS) return _choose('sound');
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Audio', extensions: ['m4a', 'mp3', 'wav', 'aac', 'ogg', 'opus', 'flac', 'mp4'], mimeTypes: ['audio/*'])]);
    if (f == null) return null;
    if (await f.length() > 300000000) throw PlatformException(code: 'big', message: 'That file is over 300 MB, which is too big for now.');
    return (f.name, await f.readAsBytes());
  }

  /// A file to read, and its name.
  Future<(String, Uint8List)?> pickBook() async {
    if (phone) return _choose();
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Publications', extensions: ['epub', 'docx', 'txt', 'html', 'htm', 'pdf', 'jwpub'], mimeTypes: ['application/epub+zip', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'text/plain', 'text/html', 'application/pdf', 'application/octet-stream']),
    ]);
    if (f == null) return null;
    if (await f.length() > 200000000) throw PlatformException(code: 'big', message: 'That file is over 200 MB, which is too big for now.');
    return (f.name, await f.readAsBytes());
  }

  /// Keeps the microphone on while the phone's screen is off. An iPhone does so by itself.
  Future<void> recording(bool on) async => Platform.isAndroid ? _line.invokeMethod<void>('recording', on) : null;

  static const _kinds = {'jwlibrary': 'JW Library backup', 'arkcopy': 'Ark backup', 'pdf': 'PDF', 'docx': 'Word file', 'html': 'Web page', 'txt': 'Text', 'zip': 'Zip file'};

  /// Asks where to put it. False if that was cancelled.
  Future<bool> save(String name, Uint8List bytes) async {
    if (phone) return await _line.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ?? false;
    final type = name.split('.').last, to = await getSaveLocation(suggestedName: name, acceptedTypeGroups: [XTypeGroup(label: _kinds[type] ?? 'Audio', extensions: [type])]);
    if (to == null) return false;
    await File(to.path).writeAsBytes(bytes, flush: true);
    return true;
  }

  /// The same with a file that's too big to hold at once. Only on a phone.
  Future<bool> saveFile(String name, String path) async => await _line.invokeMethod<bool>('save', {'name': name, 'path': path}) ?? false;

  /// Whether there's a camera app to take a photo with.
  bool get camera => phone;

  /// Whether this is a phone or a tablet, which sleeps when it isn't looked at.
  bool get phone => Platform.isAndroid || Platform.isIOS;

  /// One of the phone's photos, or a new one from its camera.
  Future<Uint8List?> photo({required bool camera}) async => _named(await _line.invokeMapMethod<String, Object?>('photo', camera))?.$2;

  /// Prints a PDF. A phone has a window for it; on Windows it opens in the
  /// program for PDFs, to print from there. False if there's none.
  /// One with a key in it ([brief]) doesn't stay on the disk.
  Future<bool> print(String name, Uint8List pdf, {bool brief = false}) async {
    if (phone) return await _line.invokeMethod<bool>('print', {'name': name, 'bytes': pdf}) ?? false;
    final at = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}ark-print');
    // What was printed before isn't needed any more, unless it's still open.
    if (await at.exists()) await at.delete(recursive: true).catchError((_) => at);
    await at.create(recursive: true);
    final file = File('${at.path}${Platform.pathSeparator}$name ${DateTime.now().millisecondsSinceEpoch % 100000}.pdf');
    await file.writeAsBytes(pdf, flush: true);
    if (brief) Timer(const Duration(minutes: 10), () => file.delete().ignore());
    return launchUrl(Uri.file(file.path));
  }

  /// What was printed from a PC, tidied up at the next start.
  Future<void> tidy() async {
    if (phone) return;
    final at = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}ark-print');
    if (await at.exists()) await at.delete(recursive: true);
  }

  /// Whether a file can go straight to another app.
  bool get shares => phone;

  /// The share menu with this file. True once an app was chosen.
  Future<bool> share(String name, Uint8List bytes) async => await _line.invokeMethod<bool>('share', {'name': name, 'bytes': bytes}) ?? false;

  /// The screen's fastest rate, or 60 a second to spare the battery.
  Future<void> fast(bool on) async => Platform.isAndroid ? _line.invokeMethod<void>('fast', on) : null;

  /// Keeps the screen from going dark by itself.
  Future<void> awake(bool on) async {
    if (phone) return _line.invokeMethod<void>('awake', on);
    if (Platform.isWindows) DynamicLibrary.open('kernel32.dll').lookupFunction<Uint32 Function(Uint32), int Function(int)>('SetThreadExecutionState')(on ? 0x80000002 : 0x80000000);
  }

  /// This device's time zone, such as `Europe/Rome`.
  Future<String?> zone() async {
    if (phone) return _line.invokeMethod<String>('zone');
    if (!Platform.isWindows) return null;
    // Windows has names of its own for them; its own ICU knows the usual one.
    final get = DynamicLibrary.open('icu.dll').lookupFunction<Int32 Function(Pointer<Uint16>, Int32, Pointer<Int32>), int Function(Pointer<Uint16>, int, Pointer<Int32>)>('ucal_getDefaultTimeZone');
    final name = calloc<Uint16>(128), wrong = calloc<Int32>();
    try {
      final n = get(name, 127, wrong);
      return wrong.value > 0 || n <= 0 || n > 127 ? null : String.fromCharCodes(name.asTypedList(n));
    } finally {
      calloc
        ..free(name)
        ..free(wrong);
    }
  }

  /// A page of jw.org in the browser. On a phone in a tab of it over Ark: the
  /// plain way would hand it to JW Library.
  Future<bool> site(Uri page) => launchUrl(page, mode: phone ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication);

  /// What the phone says about the screen's rate, and whether it saves battery.
  Future<({double now, double best, bool saver})?> rate() async {
    final r = phone ? await _line.invokeMapMethod<String, Object?>('rate') : null;
    return r == null ? null : (now: r['now']! as double, best: r['best']! as double, saver: r['saver'] == true);
  }

  /// Whether the device is sparing its battery, or a PC's is nearly empty.
  Future<bool> sparing() async {
    if (!Platform.isWindows) return (await rate())?.saver ?? false;
    final at = calloc<Uint8>(12);
    try {
      final ok = DynamicLibrary.open('kernel32.dll').lookupFunction<Int32 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>('GetSystemPowerStatus')(at);
      // Plugged in or not, how full in percent (255: no battery), its battery saver.
      return ok != 0 && at[0] != 1 && (at[3] == 1 || at[2] < 20);
    } finally {
      calloc.free(at);
    }
  }

  /// Whether Ark's screen is kept out of the recent apps, and on Android out of screenshots.
  Future<void> private(bool on) async => phone ? _line.invokeMethod<void>('private', on) : null;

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
