import 'scripture.dart' show citesIn;

// How long something takes, out of what somebody wrote: "(3 min)", "(6:45)",
// "(6 mins 45 secs)", "[1½ minutes]", "(5-6 min.)", "- 90 seconds".

const _hour = r'h|hrs?|hours?', _minute = r"m|mins?|minutes?|′|’|'", _second = r"s|secs?|seconds?|″|”|''|" '"';
const _parts = {'½': .5, '¼': .25, '¾': .75};
final _bracket = RegExp(r'\s*[(\[{]([^()\[\]{}]{1,40})[)\]}]\s*');
final _clock = RegExp('^(\\d{1,2}):(\\d{2})(?::(\\d{2}))?\\s*(?:$_hour|$_minute)?\\.?\$', caseSensitive: false);
final _said = RegExp(
  '^(?:(\\d{1,2})\\s*(?:$_hour)\\.?(?:\\s*(?:,|and|&)?\\s*))?'
  '(?:(\\d{1,3}(?:[.,]\\d{1,2})?\\s?[½¼¾]?|[½¼¾])\\s*(?:$_minute)\\.?(?:\\s*(?:,|and|&)?\\s*))?'
  '(?:(\\d{1,4})\\s*(?:$_second)\\.?)?\$',
  caseSensitive: false,
);
final _about = RegExp(r'^(?:(?:time|length)\s*:\s*)?(?:about|approx(?:imately)?\.?|around|circa|ca?\.|max(?:imum|\.)?:?|up to|at most|no more than|not more than|less than|under|~|≈)?\s*', caseSensitive: false);
final _orLess = RegExp(r'\s*,?\s*(?:or (?:less|fewer|under)|at (?:the )?most|max(?:imum|\.)?|in all|in total|total|each)\s*$', caseSensitive: false);
final _range = RegExp(r'^\d{1,3}\s*(?:-|–|—|to)\s*(?=\d)');

/// The same without brackets: only at the end, and with its unit, so "Matthew
/// 6:45" and "Psalm 23" stay what they are.
final _bare = RegExp(
  '(?:^|\\s*[-–—:,|]\\s*|\\s+)((?:(?:\\d{1,2}\\s*(?:hrs?|hours?)|\\d{1,3}(?:[.,]\\d{1,2})?\\s?[½¼¾]?\\s*(?:mins?|minutes?)|\\d{1,3}:\\d{2}\\s*(?:mins?|minutes?)|\\d{1,4}\\s*(?:secs?|seconds?))\\.?\\s*(?:,|and|&)?\\s*)+)\$',
  caseSensitive: false,
);

/// What [said] comes to in minutes, or null if it isn't a length of time.
double? minutesIn(String said) {
  final t = said.trim().replaceFirst(_about, '').replaceFirst(_orLess, '').replaceFirst(_range, '').trim();
  if (_clock.firstMatch(t) case final m?) {
    final a = int.parse(m[1]!), b = int.parse(m[2]!), c = m[3] == null ? null : int.parse(m[3]!);
    if (b > 59 || (c ?? 0) > 59) return null;
    final n = c == null ? a + b / 60 : a * 60 + b + c / 60;
    return n > 0 ? n : null;
  }
  final m = t.isEmpty ? null : _said.firstMatch(t);
  if (m == null) return null;
  var n = (int.tryParse(m[1] ?? '') ?? 0) * 60.0 + (int.tryParse(m[3] ?? '') ?? 0) / 60;
  if (m[2] case var x?) {
    for (final p in _parts.entries) {
      if (x.contains(p.key)) n += p.value;
      x = x.replaceAll(p.key, '');
    }
    n += double.tryParse(x.trim().replaceAll(',', '.')) ?? 0;
  }
  return n > 0 ? n : null;
}

/// The time a line gives, the line without it, and whether it stood at its end.
({String name, double minutes, bool last})? timeOf(String line) {
  for (final m in _bracket.allMatches(line).toList().reversed) {
    final n = minutesIn(m[1]!);
    if (n == null) continue;
    // "Matthew (6:45)" is a scripture.
    final before = line.substring(0, m.start).trimRight();
    if (m[1]!.contains(':') && citesIn('$before ${m[1]}').any((c) => c.end > before.length)) continue;
    return (name: '$before ${line.substring(m.end).trimLeft()}'.trim(), minutes: n, last: m.end >= line.trimRight().length);
  }
  final m = _bare.firstMatch(line.trimRight()), n = m == null ? null : minutesIn(m[1]!);
  return n == null ? null : (name: line.substring(0, m!.start).trim(), minutes: n, last: true);
}
