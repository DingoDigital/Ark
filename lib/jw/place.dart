/// Where a note or highlight sits, by what it points at and never by a
/// device's own row number: JW Library's `Location` (docs/FORMAT.md).
class Place {
  const Place({this.symbol, this.issue = 0, this.language, this.book, this.chapter, this.document, this.track, this.type = 0});
  const Place.verse(int this.book, int this.chapter, {String this.symbol = 'nwtsty'})
      : issue = 0,
        language = 0,
        document = null,
        track = null,
        type = 0;

  final String? symbol;
  final int issue, type;
  final int? language, book, chapter, document, track;

  List<Object?> get _all => [symbol, issue, language, book, chapter, document, track, type];
  String get key => _all.map((x) => x ?? '').join('|');

  factory Place.parse(String key) {
    final p = key.split('|');
    if (p.length != 8) throw FormatException('Not a place', key);
    int? n(int i) => p[i].isEmpty ? null : int.parse(p[i]);
    return Place(symbol: p[0].isEmpty ? null : p[0], issue: n(1) ?? 0, language: n(2), book: n(3), chapter: n(4), document: n(5), track: n(6), type: n(7) ?? 0);
  }

  bool get isBible => book != null && book! >= 1 && book! <= 66;

  /// The publication it belongs to, issue and all.
  String get publication => '${symbol ?? ''}|$issue';
}

const _titles = {
  'w': 'The Watchtower', 'ws': 'The Watchtower (Simplified)', 'wp': 'The Watchtower (Public)', 'g': 'Awake!', //
  'mwb': 'Life and Ministry Workbook', 'lff': 'Enjoy Life Forever!', 'lfb': 'Lessons You Can Learn From the Bible',
  'nwtsty': 'Bible (Study Edition)', 'nwt': 'Bible', 'sjj': 'Sing Out Joyfully', 'it': 'Insight on the Scriptures',
  'jy': 'Jesus: The Way, the Truth, the Life', 'od': 'Organized to Do Jehovah’s Will', 'es': 'Examining the Scriptures Daily',
  'bhs': 'What Can the Bible Teach Us?', 'jr': 'God’s Word for Us Through Jeremiah', 'rr': 'Pure Worship of Jehovah', 'cl': 'Draw Close to Jehovah', 'ia': 'Imitate Their Faith', 'lv': 'Keep Yourselves in God’s Love',
  'lvs': 'How to Remain in God’s Love', 'th': 'Apply Yourself to Reading and Teaching', 'be': 'Theocratic Ministry School Education', 'lr': 'Learn From the Great Teacher', 'bt': 'Bearing Thorough Witness',
  'wcg': 'Walk Courageously With God', 'fg': 'Good News From God!', 'hf': 'Your Family Can Be Happy', 'll': 'Listen to God and Live Forever',
};

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "The Watchtower, January 2026" for `w|20260100`.
String publicationName(String publication) {
  final [symbol, issue] = publication.split('|');
  final name = _titles[symbol] ?? _titles[symbol.replaceAll(RegExp(r'\d+$'), '')] ?? (symbol.isEmpty ? 'Other' : symbol);
  final i = int.parse(issue);
  if (i == 0) return name;
  final year = i ~/ 10000, month = i ~/ 100 % 100, day = i % 100;
  if (month < 1 || month > 12) return '$name, $i';
  return '$name, ${day == 0 ? '' : '$day '}${_months[month - 1]} $year';
}
