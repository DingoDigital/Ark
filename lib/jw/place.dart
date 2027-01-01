import 'names.dart';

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

/// [publication] as JW Library's own catalogue files it. An older issue calls
/// itself by its year, `w79`, in its own file and where others refer to it; in
/// the catalogue, and in JW Library's notes, it's an issue of `w`.
String catalogued(String publication) {
  final m = _yearly.firstMatch(publication);
  if (m == null) return publication;
  final issue = int.parse(m[3]!), year = issue ~/ 10000, first = m[1] == 'w' && issue % 100 == 1 && year > 2007 && year < 2016;
  return '${first ? 'wp' : m[1]}|$issue';
}

final _yearly = RegExp(r'^(wp|ws|w|g|mwb)(\d\d)\|(\d+)$');

/// Where a publication belongs on the shelf.
enum Sort {
  watchtower('Watchtower'),
  workbook('Workbook'),
  book('Books'),
  brochure('Brochures'),
  daily('Daily text'),
  awake('Awake!'),
  tract('Tracts'),
  yearbook('Yearbooks'),
  bible('Bibles'),
  programme('Programmes'),
  series('From jw.org'),
  own('My files'),
  other('Other');

  const Sort(this.label);
  final String label;
}

typedef Known = ({String symbol, String name, Sort sort, int year, bool text});

/// Every publication Ark knows by name, by its symbol.
final Map<String, Known> publications = {
  for (final (s, n, k) in const [('w', 'The Watchtower', Sort.watchtower), ('ws', 'The Watchtower (Simplified)', Sort.watchtower), ('wp', 'The Watchtower (Public)', Sort.watchtower), ('g', 'Awake!', Sort.awake), ('mwb', 'Life and Ministry Workbook', Sort.workbook)]) s: (symbol: s, name: n, sort: k, year: 0, text: true),
  for (final l in catalogue.trim().split('\n'))
    if (l.split('|') case [final s, final k, final y, final n])
      s: (
        symbol: s, name: n, year: int.parse(y), text: k.endsWith('+'), //
        sort: switch (k[0]) { 'k' => Sort.book, 'r' => Sort.brochure, 't' => Sort.tract, 'd' => Sort.daily, 'y' => Sort.yearbook, 's' => Sort.series, 'p' => Sort.programme, 'b' => Sort.bible, _ => Sort.other },
      ),
};

/// Some symbols carry their year, such as `w08` or `g93`.
Known? _known(String symbol) => publications[symbol] ?? publications[symbol.replaceAll(RegExp(r'\d+$'), '')];

/// The issues of a magazine or the workbook that can be read here, newest
/// first, as `Place.publication` writes them.
List<String> issuesOf(String symbol, DateTime now) {
  String key(int year, int month) => '$symbol|$year${'$month'.padLeft(2, '0')}00';
  final wanted = switch (symbol) {
    'w' => [for (var d = DateTime(now.year, now.month + 2); d.year > 2015; d = DateTime(d.year, d.month - 1)) key(d.year, d.month)],
    'mwb' => [for (var d = DateTime(now.year, now.month + 3); d.year > 2015; d = DateTime(d.year, d.month - 1)) if (d.year < 2021 || d.month.isOdd) key(d.year, d.month)],
    'g' => _awake,
    'wp' => _public,
    _ => const [0],
  };
  return [for (final w in wanted) if (w is String) w else if (w is int && w < (now.year * 100 + now.month + 2) * 100) '$symbol|$w'];
}

const _awake = [20261100, 20251100, 20241100, 20231100, 20220700, 20211100, 20210700, 20210300, 20201100, 20200700, 20200300, 20191100, 20190700, 20190300, 20181100, 20180700, 20180300, 20171200, 20171000, 20170800, 20170600, 20170400, 20170200, 20161200, 20161000, 20160800, 20160600, 20160400, 20160200];
const _public = [20260900, 20250900, 20240700, 20230500, 20220500, 20210900, 20210500, 20210100, 20200900, 20200500, 20200100, 20190900, 20190500, 20190100, 20180900, 20180500, 20180100, 20171100, 20170900, 20170700, 20170500, 20170300, 20170100, 20161100, 20160900, 20160700, 20160500, 20160300, 20160100];

/// The files added on this device, and what they're called. Only ever here.
Map<String, String> ownNames = const {};

/// A place in a file JW Library doesn't know. It stays between Ark's devices.
bool isOwnPlace(Object? place) => place is String && place.startsWith('own-');

/// Names jw.org gave for publications that came out after this Ark was made.
Map<String, String> laterNames = const {};

/// Whether there's a name to show, not only letters such as "pdos".
bool hasName(String publication) => ownNames.containsKey(publication) || !isOwnPlace(publication) && (_known(publication.split('|').first) != null || laterNames.containsKey(publication.split('|').first));

Sort sortOf(String publication) => ownNames.containsKey(publication) || isOwnPlace(publication) ? Sort.own : _known(publication.split('|').first)?.sort ?? Sort.other;

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "The Watchtower, January 2026" for `w|20260100`.
String publicationName(String publication) {
  if (ownNames[publication] case final String name) return name;
  if (isOwnPlace(publication)) return 'A file on another device';
  final [symbol, issue] = publication.split('|');
  final name = _known(symbol)?.name ?? laterNames[symbol] ?? (symbol.isEmpty ? 'Other' : 'Publication "$symbol"');
  final i = int.parse(issue);
  if (i == 0) return name;
  final year = i ~/ 10000, month = i ~/ 100 % 100, day = i % 100;
  if (month < 1 || month > 12) return '$name, $i';
  return '$name, ${day == 0 ? '' : '$day '}${_months[month - 1]} $year';
}
