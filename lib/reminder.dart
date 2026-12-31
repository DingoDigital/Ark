import 'dart:async';

import 'ark.dart';
import 'daily.dart';

/// The reminder for the daily reading: on this device only, at one time of the
/// day, and only while that day's part isn't read. The phone or PC keeps the
/// next two weeks of them, so they come with Ark closed; when Ark isn't opened
/// for that long, they stop by themselves.
class Reminder {
  Reminder(this.ark);
  final Ark ark;
  static const ahead = 14;

  /// Minutes after midnight; null when it's off.
  int? get at => switch (ark.choice('remind', -1)) { final int m when m >= 0 && m < 1440 => m, _ => null };

  bool get possible => ark.native.notifies;

  /// Turned on or off. False if the device doesn't let Ark.
  Future<bool> set(int? minutes) async {
    if (minutes != null && !await ark.native.mayNotify()) return false;
    await ark.choose('remind', minutes ?? -1);
    await _hand();
    return true;
  }

  Timer? _soon;
  bool _on = false;

  /// Keeps what the device has in step with what's read.
  void begin() {
    if (_on || !possible) return;
    _on = true;
    ark.addListener(_changed);
    _changed();
  }

  void end() {
    _soon?.cancel();
    if (_on) ark.removeListener(_changed);
    _on = false;
  }

  void _changed() {
    if (at == null && (_given ?? '').isEmpty) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => _hand().ignore());
  }

  /// Now, not in a moment: Ark is being left.
  void leaving() {
    if (_soon?.isActive != true) return;
    _soon!.cancel();
    _hand().ignore();
  }

  String? _given;
  Future<void> _hand() async {
    if (ark.stage != Stage.open) return;
    final all = at == null ? const <Notice>[] : notices(ark.daily, at!, DateTime.now(), hide: ark.lock), sum = '$all';
    if (sum == _given) return;
    await ark.native.remind(all);
    _given = sum;
  }

  /// What the coming days would say, if nothing more is read.
  static List<Notice> notices(Daily d, int at, DateTime now, {bool hide = false}) {
    final out = <Notice>[];
    if (d.plan == null || d.finished) return out;
    for (var i = 0; i < ahead; i++) {
      final day = dayAfter(dayOf(now), i), when = DateTime(day.year, day.month, day.day, at ~/ 60, at % 60);
      if (!when.isAfter(now)) continue;
      final then = i == 0 ? d : d.on_(day), open = then.open;
      // The day of the meeting only if something is left.
      if (open.isEmpty || !then.plan!.on(day) && !(then.weekly && dayKey(then.meetingAfter(day)) == dayKey(day))) continue;
      out.add((when: when, title: then.weekly ? 'Reading for the meeting' : 'Today\'s Bible reading', text: hide ? 'Tap to read on.' : '${Chapters.names(open, d.bible)}, about ${d.minutes(open)} min'));
    }
    return out;
  }
}

/// Something the device says at a given time.
typedef Notice = ({DateTime when, String title, String text});
