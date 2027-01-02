import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ark/reader/shelf.dart';
import 'package:ark/ark.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/main.dart';
import 'package:ark/native.dart';
import 'package:ark/reminder.dart';
import 'package:ark/sound.dart';
import 'package:ark/study.dart';
import 'package:ark/vault/join.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';

import 'made_up_pubs.dart';
import 'sample.dart';
import 'vault/join_test.dart' show TestRooms;

class TestKeys extends KeyPlace {
  TestKeys();
  String? kept;
  @override
  Future<String?> read() async => kept;
  @override
  Future<void> write(String v) async => kept = v;
}

class TestNative extends Native {
  TestNative();
  Uint8List? picked, saved, picture;
  (String, Uint8List)? sound, book;
  (String, Uint8List)? copy;
  String? chosen;
  @override
  Future<(String, Uint8List)?> pickCopy() async => copy;
  @override
  Future<String?> pickFolder() async => chosen;
  @override
  Future<Uint8List?> pickPicture() async => picture;

  /// Whether the photo came from the camera, for each that was taken.
  final photos = <bool>[];
  @override
  bool get camera => phone;
  @override
  Future<Uint8List?> photo({required bool camera}) async {
    photos.add(camera);
    return picture;
  }

  String? printed, savedAs;
  @override
  Future<void> tidy() async {}
  @override
  Future<bool> print(String name, Uint8List pdf, {bool brief = false}) async => (printed = name).isNotEmpty;
  @override
  Future<bool> saveFile(String name, String path) async {
    savedAs = name;
    saved = File(path).readAsBytesSync();
    return true;
  }
  @override
  Future<(String, Uint8List)?> pickSound() async => sound;
  @override
  Future<(String, Uint8List)?> pickBook() async => book;
  final opened = <String>[];
  void Function()? ready, quick;

  /// What Android was asked for, once.
  Map<String, Object?>? asks;
  var aways = 0;
  @override
  Future<Map<String, Object?>?> asked() async {
    final a = asks;
    asks = null;
    return a;
  }

  @override
  Future<void> away() async => aways++;
  @override
  void listen(void Function() ready, {void Function(String)? installed, void Function()? reminded, void Function()? quick}) {
    this.ready = ready;
    this.quick = quick;
    this.reminded = reminded;
  }

  void Function()? reminded;
  bool? lets;
  List<Notice> notices = const [];
  @override
  bool get notifies => lets != null;
  @override
  Future<bool> mayNotify() async => lets ?? false;
  @override
  Future<void> remind(List<Notice> all) async => notices = all;
  @override
  Future<bool> wasReminded() async => false;
  final installs = <String>[];
  @override
  Future<void> forgetInstalls() async {}
  @override
  Future<String?> install(String path) async {
    installs.add(path);
    return installs.length == 1 ? 'allow' : 'asked';
  }
  @override
  Future<(String, Uint8List)?> incoming() async {
    if (inbox.isEmpty) return null;
    final f = inbox.removeAt(0);
    return f.$1 == 'broken' ? throw PlatformException(code: 'read', message: 'That file is too large.') : f;
  }

  final inbox = <(String, Uint8List)>[];

  /// As on a phone: a file can go straight to another app.
  @override
  bool phone = false;
  bool picksApp = true;
  Uint8List? sent;
  @override
  bool get shares => phone;
  @override
  Future<bool> share(String name, Uint8List bytes) async {
    if (picksApp) sent = bytes;
    return picksApp;
  }

  @override
  Future<Uint8List?> pick() async => picked;
  @override
  Future<bool> save(String name, Uint8List bytes) async {
    saved = bytes;
    savedAs = name;
    return true;
  }

  @override
  Future<bool> verse(int book, int chapter, int verse) async => (opened..add('$book $chapter $verse')).isNotEmpty;
  @override
  Future<bool> document(int id) async => (opened..add('$id')).isNotEmpty;
}

/// A microphone that writes a few bytes, and a speaker that says nothing.
class TestSound extends Sound {
  String? _path;
  bool may = true;

  /// A microphone that takes its time.
  Completer<void>? slow, ends;
  final did = <String>[];
  @override
  Future<bool> allowed() async => may;
  @override
  Future<void> start(String path) async {
    await slow?.future;
    _path = path;
  }

  @override
  Future<void> pause() async {
    await slow?.future;
    did.add('pause');
  }

  @override
  Future<void> resume() async {
    await slow?.future;
    did.add('resume');
  }

  @override
  Future<void> stop() async {
    await ends?.future;
    File(_path!).writeAsBytesSync([1, 2, 3, 4]);
  }

  @override
  Future<double> level() async => .5;
  @override
  Future<void> play(Uint8List bytes, String type, {required void Function(Duration) at, required void Function(Duration) length, required void Function() done}) async {
    did.add('play ${bytes.length} $type');
    length(const Duration(seconds: 90));
  }

  @override
  Future<void> hold() async => did.add('hold');
  @override
  Future<void> on() async => did.add('on');
  @override
  Future<void> seek(Duration to) async => did.add('seek ${to.inSeconds}');
  @override
  Future<void> speed(double by) async {}
  @override
  Future<void> quiet() async {}
}

/// The made-up notes, as the vault would hold them.
List<Edit> sampleEdits() {
  final s = sampleStudy(DateTime.now());
  var i = 0;
  String at(int b, int c) => Place.verse(b, c).key;
  return [
    for (final m in s.marks) (kind: 'mark', id: 'm${i++}', fields: {'colour': m.colour, 'place': at(m.book, m.chapter), 'words': [[2, m.verse, m.start, m.end]]}),
    for (final n in s.notes) ...[
      if (n.colour > 0) (kind: 'mark', id: 'n$i', fields: {'colour': n.colour, 'place': at(n.book!, n.chapter!), 'words': const <Object>[]}),
      for (final t in n.tags) (kind: 'tagged', id: 'n$i|$t', fields: {'on': true}),
      (kind: 'note', id: 'n${i++}', fields: {
        'title': n.title, 'text': n.text, 'modified': n.changed.toUtc().toIso8601String(), 'created': n.changed.toUtc().toIso8601String(), //
        if (n.colour > 0) 'mark': 'n${i - 1}', if (n.book != null) 'place': at(n.book!, n.chapter!), if (n.verse != null) 'block': [2, n.verse],
      }),
    ],
  ];
}

/// Verses of made-up words, in the shape the real text has.
void madeUpBible(String folder) => File('$folder/bible-E.gz').writeAsBytesSync(gzip.encode(utf8.encode(jsonEncode([
      for (final b in books)
        [
          for (var c = 1; c <= b.chapters; c++)
            {for (var v = 1; v <= 21; v++) '$v': 'Made-up words stand here for verse $v, about as long as a verse often is,${v % 3 == 0 ? '\nwith a second line now and then' : ''} so that the page can be judged.'},
        ],
    ]))));

/// Raised when pictures are taken (shots.dart).
double shotScale = 1;

/// Opens Ark on [size]. With [samples] it holds the made-up notes.
Future<Ark> open(WidgetTester t, Size size, {double text = 1, Brightness mode = Brightness.light, bool samples = true, bool fresh = false, bool bible = false, TestNative? native, Rooms? rooms, TestSound? sound, Shelf Function(String folder)? shelf}) async {
  t.view.devicePixelRatio = shotScale;
  t.view.physicalSize = size * shotScale;
  t.platformDispatcher.textScaleFactorTestValue = text;
  t.platformDispatcher.platformBrightnessTestValue = mode;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  late Ark ark;
  await t.runAsync(() async {
    final dir = Directory.systemTemp.createTempSync('ark');
    if (bible) madeUpBible(dir.path);
    ark = Ark(folder: dir.path, keys: TestKeys(), native: native ?? TestNative(), sound: sound ?? TestSound(), shelf: (shelf ?? madeUpShelf)(dir.path), rooms: rooms ?? TestRooms());
    addTearDown(() async {
      // A save still waiting for the test's own clock never ends; don't wait.
      await ark.close().timeout(const Duration(seconds: 1), onTimeout: () {});
      clear(dir);
    });
    await ark.start();
    if (!fresh) await ark.create();
    if (samples && !fresh) await ark.save(sampleEdits());
    for (var i = 0; bible && ark.bible == null && i < 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  });
  await t.pumpWidget(App(ark: ark));
  await t.pumpAndSettle();
  return ark;
}

/// Draws an [ark] that was opened elsewhere.
Future<void> show(WidgetTester t, Ark ark, Size size) async {
  t.view.devicePixelRatio = shotScale;
  t.view.physicalSize = size * shotScale;
  addTearDown(t.view.reset);
  await t.pumpWidget(App(ark: ark));
  await t.pumpAndSettle();
}

/// Lets real saving happen, however slow the disk, then draws again.
/// [sure]: [until] comes, so it's waited for even while nothing is seen to happen.
Future<void> settle(WidgetTester t, {bool Function()? until, bool sure = false}) async {
  final ark = t.widgetList<App>(find.byType(App)).firstOrNull?.ark;
  bool saving() => ark != null && ark.stage == Stage.open && ark.vault.busy;
  for (var i = 0; i < 1200; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await t.pump(const Duration(milliseconds: 25));
    if (!saving() && (until?.call() ?? i > 3)) break;
    // Something still turning is work that isn't done: a slow PC gets its time.
    if (until != null && !sure && i >= 60 && !saving() && !t.binding.hasScheduledFrame) break;
  }
  await t.pumpAndSettle();
}

/// Windows doesn't let go of a file that's still open: then the system clears
/// its own temporary folder later.
void clear(Directory dir) {
  try {
    dir.deleteSync(recursive: true);
  } on FileSystemException {
    if (!Platform.isWindows) rethrow;
  }
}
