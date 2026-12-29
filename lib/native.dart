import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// What Ark asks of the phone or PC. The Android side is `tool/MainActivity.kt`.
class Native {
  const Native();
  static const _line = MethodChannel('ark');

  /// Calls [ready] whenever something was shared to Ark or opened with it.
  void listen(void Function() ready) => _line.setMethodCallHandler((c) async => c.method == 'incoming' ? ready() : null);

  /// The shared file, once.
  Future<Uint8List?> incoming() async => Platform.isAndroid ? _line.invokeMethod<Uint8List>('take') : null;

  Future<Uint8List?> pick() async {
    // Android doesn't know the .jwlibrary kind, so every file is shown there.
    final f = await openFile(acceptedTypeGroups: [if (!Platform.isAndroid) const XTypeGroup(label: 'JW Library backup', extensions: ['jwlibrary'])]);
    return f?.readAsBytes();
  }

  /// Asks where to put it. False if that was cancelled.
  Future<bool> save(String name, Uint8List bytes) async {
    if (Platform.isAndroid) return await _line.invokeMethod<bool>('save', {'name': name, 'bytes': bytes}) ?? false;
    final to = await getSaveLocation(suggestedName: name, acceptedTypeGroups: const [XTypeGroup(label: 'JW Library backup', extensions: ['jwlibrary'])]);
    if (to == null) return false;
    await File(to.path).writeAsBytes(bytes, flush: true);
    return true;
  }

  /// jw.org's own share link: JW Library opens it where it's installed.
  Future<bool> verse(int book, int chapter, int verse) => _jw('bible=${'$book'.padLeft(2, '0')}${'$chapter'.padLeft(3, '0')}${'$verse'.padLeft(3, '0')}');
  Future<bool> document(int id) => _jw('docid=$id');
  Future<bool> _jw(String what) => launchUrl(Uri.parse('https://www.jw.org/finder?srcid=share&wtlocale=E&$what'), mode: LaunchMode.externalApplication);
}
