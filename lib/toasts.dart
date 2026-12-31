import 'dart:io';

import 'package:flutter_local_notifications_windows/flutter_local_notifications_windows.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminder.dart';

/// Windows' own notifications. It keeps the ones that are still to come, also
/// while Ark is closed; tapping one opens Ark.
class Toasts {
  static FlutterLocalNotificationsWindows? _them;
  static void Function()? opened;
  static const _payload = 'daily';

  static Future<FlutterLocalNotificationsWindows?> _ready() async {
    if (_them case final t?) return t;
    final t = FlutterLocalNotificationsWindows(), icon = File('${File(Platform.resolvedExecutable).parent.path}\\data\\flutter_assets\\icons\\hub-96.png');
    final ok = await t.initialize(
      settings: WindowsInitializationSettings(appName: 'Ark', appUserModelId: 'DingoDigital.Ark', guid: '6f6a3c52-8a0b-4a55-9d0e-3f1d5f0c7a21', iconPath: await icon.exists() ? icon.path : null, groupName: 'reading'),
      onDidReceiveNotificationResponse: (_) => opened?.call(),
    );
    return ok ? _them = t : null;
  }

  /// Whether one of them started Ark just now.
  static Future<bool> started() async => (await (await _ready())?.getNotificationAppLaunchDetails())?.didNotificationLaunchApp ?? false;

  static Future<bool> can() async => await _ready() != null;

  static Future<void> set(List<Notice> all) async {
    final t = await _ready();
    if (t == null) return;
    await t.cancelAll();
    for (final (i, n) in all.indexed) {
      await t.zonedSchedule(id: i + 1, title: n.title, body: n.text, payload: _payload, scheduledDate: tz.TZDateTime.from(n.when, tz.UTC));
    }
  }
}
