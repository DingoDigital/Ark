import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ark/ark.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/vault/change.dart' show Change, Conflict, canonical;
import 'package:ark/vault/intake.dart';
import 'package:ark/vault/keys.dart' show randomBytes;
import 'package:ark/vault/sync.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

import 'jw/made_up.dart';
import 'try_ark.dart';

/// Years of made-up use on three devices, each with its JW Library, and beside
/// it an outside record of what should be there. The record knows nothing of how
/// Ark works: it remembers every version of everything, which version was made
/// knowing which, and which device has come to know what. Ark has to show the
/// newest; where two were made apart, one of them, and lose neither.
/// The same number always gives the same years.

/// One version of one thing, with every version before it.
class Ver {
  Ver(this.n, this.value, this.past);
  final int n;
  final String value;
  final Set<int> past;

  /// For a deletion: every version of the thing it was made knowing.
  Set<int>? aware;

  /// What it was really made from, where Ark can't know that.
  Set<int> really = const {};
}

typedef Known = Map<String, Set<int>>;

class Outside {
  final all = <int, Ver>{};

  /// Those of a second note that was kept beside the first.
  final beside = <int>{};

  /// Written in a JW Library and replaced there by a file made before them.
  final replaced = <int>{};

  /// Whose each one is.
  final by = <int, Known>{};
  int _n = 0;

  /// Where things are happening, for the trail of one thing.
  String where = '';
  final trail = <String, List<String>>{};
  Ver make(Known by, String what, String value, {bool alone = false}) {
    final past = alone ? <int>{} : {...?by[what]}, v = Ver(++_n, value, past);
    if (what.endsWith(' here')) v.aware = {for (final e in by.entries) if (e.key.startsWith(what.substring(0, what.length - 4))) ...e.value};
    all[v.n] = v;
    this.by[v.n] = by;
    (trail[what] ??= []).add('$where: ${v.n} "$value" after ${heads(by[what]).map((h) => h.n).toList()}');
    (by[what] ??= {}).addAll({...past, v.n});
    return v;
  }

  /// The versions nothing newer was made from.
  List<Ver> heads(Set<int>? known) => known == null ? const [] : [
        for (final n in known)
          if (!known.any((m) => m != n && all[m]!.past.contains(n))) all[n]!,
      ];

  /// Known and written over by another of [heads]: no version of its own.
  bool old(Ver h, List<Ver> heads) => heads.any((o) => o.value != h.value && o.past.followedBy(o.really).any((n) => all[n]!.value == h.value));

  void tell(Known to, Known from) {
    for (final e in from.entries) {
      (to[e.key] ??= {}).addAll(e.value);
    }
  }
}

Known copyOf(Known k) => {for (final e in k.entries) e.key: {...e.value}};

/// JW Library, as far as its file goes: its own tables and plain SQL.
class Library {
  Library(this.name, String dir) : path = '$dir/$name.db';
  final String name, path;
  late sql.Database db;
  final known = <String, Set<int>>{};
  String favourites = '', marks = '';

  void begin() {
    final f = ZipDecoder().decodeBytes(madeUp()).findFile('userData.db')!.readBytes()!;
    File(path).writeAsBytesSync(f);
    db = sql.sqlite3.open(path);
    for (final t in ['TagMap', 'Note', 'BlockRange', 'UserMark', 'Bookmark', 'InputField', 'PlaylistItem', 'IndependentMedia']) {
      db.execute('delete from $t');
    }
    db.execute('delete from Tag where Type <> 0; delete from Location');
    db.execute("insert into Location values (900,40,1,null,null,0,'nwtsty',0,0,'Mine')");
    db.execute("insert into TagMap values (1,null,900,null,1,0)");
  }

  Uint8List file(DateTime at, Map<String, List<int>> media) {
    db.execute('pragma wal_checkpoint(truncate)');
    return zipUp(File(path).readAsBytesSync(), device: name, made: at, files: media);
  }

  void restore(Uint8List file) {
    db.close();
    for (final x in ['-wal', '-shm']) {
      if (File('$path$x').existsSync()) File('$path$x').deleteSync();
    }
    final zip = ZipDecoder().decodeBytes(file), m = jsonDecode(utf8.decode(zip.findFile('manifest.json')!.readBytes()!)) as Map;
    File(path).writeAsBytesSync(zip.findFile((m['userDataBackup'] as Map)['databaseName'] as String)!.readBytes()!);
    db = sql.sqlite3.open(path);
  }

  List<Map<String, Object?>> ask(String q, [List<Object?> v = const []]) => [for (final r in db.select(q, v)) {...r}];

  int place(Place p) {
    final l = ask('select LocationId from Location where KeySymbol is ? and IssueTagNumber = ? and MepsLanguage is ? and BookNumber is ? and ChapterNumber is ? and DocumentId is ? and Type = ?', [p.symbol, p.issue, p.language, p.book, p.chapter, p.document, p.type]);
    if (l.isNotEmpty) return l.first['LocationId']! as int;
    db.execute('insert into Location (BookNumber, ChapterNumber, DocumentId, IssueTagNumber, KeySymbol, MepsLanguage, Type, Title) values (?,?,?,?,?,?,?,?)', [p.book, p.chapter, p.document, p.issue, p.symbol, p.language, p.type, 'A title']);
    return db.lastInsertRowId;
  }

  /// It tidies places nothing uses any more.
  void tidy() => db.execute('''delete from Location where LocationId not in (select LocationId from UserMark) and LocationId not in (select LocationId from Note where LocationId is not null)
    and LocationId not in (select LocationId from TagMap where LocationId is not null) and LocationId not in (select LocationId from Bookmark) and LocationId not in (select PublicationLocationId from Bookmark)
    and LocationId not in (select LocationId from InputField) and LocationId not in (select LocationId from PlaylistItemLocationMap)''');

  /// What it shows, thing by thing, for the record.
  Map<String, String> shows() {
    String at(Object? id) => id == null ? '-' : ask('select * from Location where LocationId = ?', [id]).map(spot).first;
    final out = <String, String>{}, words = {for (final m in ask('select * from UserMark')) m['UserMarkId']: m};
    for (final m in words.values) {
      final w = ask('select * from BlockRange where UserMarkId = ? order by BlockType, Identifier, StartToken', [m['UserMarkId']]);
      if (w.isEmpty) continue; // only the colour of a note
      final id = m['UserMarkGuid'];
      out['m $id here'] = 'yes';
      out['m $id colour'] = '${m['ColorIndex']}';
      out['m $id words'] = '${at(m['LocationId'])} ${[for (final x in w) '${x['BlockType']}:${x['Identifier']}:${x['StartToken']}-${x['EndToken']}'].join(',')}';
    }
    for (final n in ask('select * from Note')) {
      final id = n['Guid'];
      out['n $id here'] = 'yes';
      out['n $id title'] = '${n['Title'] ?? ''}';
      out['n $id text'] = '${n['Content'] ?? ''}';
      out['n $id spot'] = '${at(n['LocationId'])} ${n['BlockType'] == 0 ? '-' : '${n['BlockType']}:${n['BlockIdentifier']}'}';
      for (final t in ask('select Name from TagMap join Tag using (TagId) where NoteId = ?', [n['NoteId']])) {
        out['t $id|${t['Name']}'] = 'on';
      }
    }
    for (final f in ask('select * from InputField')) {
      out['a ${at(f['LocationId'])} ${f['TextTag']}'] = '${f['Value']}';
    }
    for (final t in ask('select * from Tag where Type = 2')) {
      for (final i in ask('select * from TagMap join PlaylistItem using (PlaylistItemId) where TagId = ?', [t['TagId']])) {
        out['p ${t['Name']}|${i['Label']}'] = 'on';
      }
    }
    return out;
  }

  /// What's nobody's business but its own.
  String own() => canonical([
        [for (final b in ask('select b.Slot, b.Title, b.Snippet, b.BlockType, b.BlockIdentifier, l.ChapterNumber, p.KeySymbol from Bookmark b join Location l on l.LocationId = b.LocationId join Location p on p.LocationId = b.PublicationLocationId order by p.KeySymbol, b.Slot')) b],
        [for (final b in ask('select l.ChapterNumber, l.DocumentId from TagMap m join Tag t on t.TagId = m.TagId join Location l on l.LocationId = m.LocationId where t.Type = 0 order by Position')) b],
      ]);
}

String spot(Map<String, Object?> l) => l['Type'] != 0 ? 'type' : l['BookNumber'] != null ? 'b${l['BookNumber']}.${l['ChapterNumber']}' : 'd${l['DocumentId']}';

/// The mailbox, with a bad line.
class Box implements Mailbox {
  Box(this.r);
  final Random r;
  final all = <Uint8List>[];
  int epoch = 1;
  bool bad = false;
  void _line(double p) {
    if (bad && r.nextDouble() < p) throw const SocketException('dropped');
  }

  @override
  Future<Letters> after(int number) async {
    _line(.06);
    final to = min(all.length, number + 4);
    return (epoch: '$epoch', newest: all.length, letters: [for (var i = number; i < to; i++) (number: i + 1, sealed: all[i])]);
  }

  @override
  Future<({String epoch, int newest})> post(List<Uint8List> sealed) async {
    _line(.06);
    all.addAll(sealed);
    _line(.06);
    return (epoch: '$epoch', newest: all.length);
  }
}

class Device {
  Device(this.n, this.library, this.folder);
  final int n;
  final Library library;
  final String folder;
  late Ark ark;
  Known known = {};

  /// What was known with its last change.
  List<Known> last = const [];

  /// Made for its JW Library, and not yet restored there.
  ({Uint8List file, Known known})? made;
  Map<String, String> brought = const {};
  bool fresh = false; // its JW Library was given a file since its last backup
  Duration off = Duration.zero; // how wrong its clock is
}

class Years {
  Years(this.seed, {this.skewed = true, this.log});
  final int seed;
  final bool skewed;
  final void Function(String)? log;
  late final r = Random(seed);
  final out = Outside();
  final wrong = <String>[];

  /// Kept as two although only one was wanted.
  int twice = 0, asked = 0, needless = 0, came = 0, restored = 0, files = 0, days = 0, unsure = 0, tags = 0;
  late Directory dir;
  late Box box;
  final devices = <Device>[];
  var now = DateTime.utc(2027, 1, 2, 8);
  int _word = 0;
  static const _odd = ['a\u2019s “quoted”', 'naïve\u00a0café', 'two\nlines', 'well-known 1:6', 'x\u2014y', '…', '  spaced ', 'été', '\u{1F642}', "it's *5", '"', r'\'];
  String words() => 'w${++_word}w ${_odd[r.nextInt(_odd.length)]} ${r.nextInt(99)}';
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  bool chance(double p) => r.nextDouble() < p;
  static final _places = [
    for (final (b, c) in const [(40, 5), (45, 12), (19, 83)]) Place.verse(b, c),
    const Place(symbol: 'w', issue: 20260100, language: 0, document: 2026242),
    const Place(symbol: 'lff', language: 0, document: 1102021201),
  ];

  Future<void> begin() async {
    dir = Directory.systemTemp.createTempSync('years');
    final names = Random(seed * 7919);
    Ark.ids = (n) => Uint8List.fromList([for (var i = 0; i < n; i++) names.nextInt(256)]);
    box = Box(r);
    for (var i = 0; i < 3; i++) {
      final l = Library('JW $i', dir.path)..begin(), d = Device(i, l, '${dir.path}/ark$i');
      if (skewed) d.off = Duration(minutes: pick([0, 0, 3, -7, 60 * 24 * 2, -60 * 24 * 9]));
      await openArk(d);
      if (i == 0) {
        await d.ark.create();
      } else {
        final wrong = await d.ark.useKey(devices.first.ark.recoveryKey);
        if (wrong != null) throw StateError(wrong);
        await d.ark.setSync(false);
      }
      d.ark.vault.now = () => now.add(d.off);
      devices.add(d);
    }
    await devices.first.ark.becomePrimary();
    if (seed.isEven) return;
    // Every other time they all began from one backup, as with a new phone.
    final l = devices.first.library;
    for (var i = 0; i < 25; i++) {
      inLibrary(l);
      now = now.add(const Duration(minutes: 7));
    }
    final file = l.file(now, const {});
    for (final d in devices.skip(1)) {
      d.library.restore(file);
      d.library.known.addAll(copyOf(l.known));
    }
  }

  Future<void> openArk(Device d) async {
    d.ark = Ark(folder: d.folder, keys: d.n < devices.length ? d.ark.keys : TestKeys(), native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9');
    await d.ark.start();
    if (d.ark.stage == Stage.open) d.ark.vault.now = () => now.add(d.off);
  }

  Future<void> end() async {
    for (final d in devices) {
      await d.ark.close();
      d.library.db.close();
    }
    clear(dir);
    Ark.ids = randomBytes;
  }

  String _said(Device d, String what) {
    final k = what.split(' '), id = k[1], n = id.split('|').first;
    bool about(Change c) => k[0] == 'a' ? c.kind == 'answer' && c.id.endsWith(' ${k[2]}') : k[0] == 't' ? c.id == id || c.id == n && c.fields.containsKey('gone') || c.kind == 'tag' && c.id == id.split('|').last : c.id == id && (c.fields.containsKey('gone') || c.fields.containsKey(k[2]) || k[2] == 'here');
    String brief(Change c) => '${c.device}:${c.seq} ${c.kind} ${{for (final e in c.fields.entries) if (!const {'created', 'modified', 'place', 'version', 'style'}.contains(e.key)) e.key: e.value}} t${DateTime.fromMillisecondsSinceEpoch(c.at, isUtc: true).day}.${DateTime.fromMillisecondsSinceEpoch(c.at, isUtc: true).hour} knowing ${c.seen}';
    return '\n      = Ark ${d.n} (${d.ark.vault.device}) has:${[for (final c in d.ark.records.since(const {})) if (about(c)) '\n          ${brief(c)}'].join()}';
  }

  void bad(String what) {
    final about = out.trail.keys.where((k) => what.contains(k)).fold('', (a, b) => b.length > a.length ? b : a);
    wrong.add('#$seed day $days: $what${[for (final t in out.trail[about] ?? const <String>[]) '\n      $t', if (about.isNotEmpty) for (final d in devices) _said(d, about)].join()}');
    log?.call(wrong.last);
  }

  // What happens

  Future<void> day() async {
    days++;
    now = DateTime.utc(now.year, now.month, now.day + 1, 7 + r.nextInt(12), r.nextInt(60));
    for (var i = r.nextInt(5); i >= 0; i--) {
      final d = pick(devices);
      chance(.5) ? inLibrary(d.library) : await inArk(d);
      now = now.add(Duration(minutes: 1 + r.nextInt(50), seconds: r.nextInt(60)));
      if (wrong.isNotEmpty) return;
    }
    for (final d in devices) {
      if (chance(.45)) await sync(d);
      if (chance(.08)) await reopen(d);
      if (chance(.16)) await backUp(d);
      if (d.made != null && chance(.4)) await restore(d);
      if (wrong.isNotEmpty) return;
    }
  }

  void inLibrary(Library l) {
    out.where = 'day $days ${l.name}';
    final before = l.shows(), k = l.known, db = l.db, stamp = '${now.toIso8601String().split('.').first}Z';
    final marks = l.ask('select UserMarkId id, UserMarkGuid g from UserMark where UserMarkId in (select UserMarkId from BlockRange)'), notes = l.ask('select NoteId id, Guid g from Note');
    switch (r.nextInt(13)) {
      case 0 || 1: // a highlight, often with a note
        final p = pick(_places), id = 'm${seed}j${++_word}', bible = p.isBible, block = 1 + r.nextInt(20), a = r.nextInt(9), b = a + r.nextInt(9);
        db.execute('insert into UserMark (ColorIndex, LocationId, StyleIndex, UserMarkGuid, Version) values (?,?,0,?,1)', [1 + r.nextInt(6), l.place(p), id]);
        final m = db.lastInsertRowId;
        for (var i = 0; i < 1 + r.nextInt(2); i++) {
          db.execute('insert into BlockRange (BlockType, Identifier, StartToken, EndToken, UserMarkId) values (?,?,?,?,?)', [bible ? 2 : 1, block + i, i == 0 ? a : 0, b, m]);
        }
        if (chance(.5)) _noteIn(l, p, [bible ? 2 : 1, block], m, stamp);
      case 2: // a note of its own
        final p = pick(_places);
        chance(.25) ? _noteIn(l, null, null, null, stamp) : _noteIn(l, p, p.isBible || chance(.5) ? [p.isBible ? 2 : 1, 1 + r.nextInt(20)] : null, null, stamp);
      case 3 || 4 || 5 when notes.isNotEmpty:
        final n = pick(notes), title = chance(.3);
        db.execute('update Note set ${title ? 'Title' : 'Content'} = ?, LastModified = ? where NoteId = ?', [words(), stamp, n['id']]);
      case 6 when marks.isNotEmpty:
        db.execute('update UserMark set ColorIndex = ? where UserMarkId = ?', [1 + r.nextInt(6), pick(marks)['id']]);
      case 7 when notes.isNotEmpty && chance(.6):
        final n = pick(notes);
        db.execute('delete from TagMap where NoteId = ?', [n['id']]);
        db.execute('delete from Note where NoteId = ?', [n['id']]);
      case 8 when marks.isNotEmpty && chance(.6):
        final m = pick(marks);
        db.execute('update Note set UserMarkId = null where UserMarkId = ?', [m['id']]);
        db.execute('delete from BlockRange where UserMarkId = ?', [m['id']]);
        db.execute('delete from UserMark where UserMarkId = ?', [m['id']]);
      case 9 || 10 when notes.isNotEmpty:
        final n = pick(notes), name = pick(['Talks', 'Família', 'A b']), on = l.ask('select TagMapId id from TagMap join Tag using (TagId) where NoteId = ? and Name = ?', [n['id'], name]);
        if (on.isNotEmpty) {
          db.execute('delete from TagMap where TagMapId = ?', [on.first['id']]);
        } else {
          db.execute('insert or ignore into Tag (Type, Name) values (1, ?)', [name]);
          final t = l.ask('select TagId id from Tag where Type = 1 and Name = ?', [name]).first['id'];
          db.execute('insert into TagMap (NoteId, TagId, Position) values (?,?,(select coalesce(max(Position),-1)+1 from TagMap where TagId = ?))', [n['id'], t, t]);
        }
      case 11: // a typed answer
        final p = _places.last, box = 'tt${r.nextInt(4)}';
        chance(.2) ? db.execute('delete from InputField where LocationId = ? and TextTag = ?', [l.place(p), box]) : db.execute('insert or replace into InputField values (?,?,?)', [l.place(p), box, words()]);
      case _: // a bookmark: its own business
        final p = _places[r.nextInt(3)];
        final pub = l.place(const Place(symbol: 'nwtsty', language: 0, type: 1)), slot = r.nextInt(3);
        db.execute('delete from Bookmark where PublicationLocationId = ? and Slot = ?', [pub, slot]);
        db.execute('insert into Bookmark (LocationId, PublicationLocationId, Slot, Title, BlockType, BlockIdentifier) values (?,?,?,?,2,?)', [l.place(p), pub, slot, words(), 1 + r.nextInt(9)]);
    }
    if (chance(.3)) l.tidy();
    notice(before, l.shows(), k);
  }

  void _noteIn(Library l, Place? p, List<int>? block, int? mark, String stamp) => l.db.execute('insert into Note (Guid, UserMarkId, LocationId, Title, Content, LastModified, Created, BlockType, BlockIdentifier) values (?,?,?,?,?,?,?,?,?)',
      ['n${seed}j${++_word}', mark, p == null ? null : l.place(p), chance(.2) ? '' : words(), words(), stamp, stamp, block?[0] ?? 0, block?[1]]);

  /// Something was done there: whatever shows otherwise than what was known there
  /// is a new version, made knowing that.
  void notice(Map<String, String> was, Map<String, String> shows, Known k) {
    for (final what in {...was.keys, ...shows.keys}) {
      if (was[what] == shows[what]) continue;
      if (!alive(what, shows)) continue; // it went with what it was on
      final v = shows[what] ?? '', had = out.heads(k[what]);
      if (had.isEmpty ? v.isNotEmpty : had.length > 1 || had.single.value != v) out.make(k, what, v);
    }
  }

  static bool alive(String what, Map<String, String> shows) {
    final id = what.split(' ')[1];
    return what.endsWith(' here') || (what[0] == 'n' || what[0] == 'm' ? shows['${what[0]} $id here'] == 'yes' : what[0] != 't' || shows['n ${id.split('|').first} here'] == 'yes');
  }

  Map<String, String> arkShows(Ark ark) {
    final all = <String, String>{}, rec = ark.records;
    String at(Object? key) => key == null ? '-' : () {
          final p = Place.parse('$key');
          return p.type != 0 ? 'type' : p.book != null ? 'b${p.book}.${p.chapter}' : 'd${p.document}';
        }();
    for (final m in rec.of('mark')) {
      final w = (m['words']! as List).cast<List<Object?>>();
      if (w.isEmpty) continue;
      all['m ${m.id} here'] = 'yes';
      all['m ${m.id} colour'] = '${m['colour']}';
      all['m ${m.id} words'] = '${at(m['place'])} ${(w.map((x) => '${x[0]}:${x[1]}:${x[2]}-${x[3]}').toList()).join(',')}';
    }
    for (final n in rec.of('note')) {
      final b = n['block'] as List?;
      all['n ${n.id} here'] = 'yes';
      all['n ${n.id} title'] = '${n['title'] ?? ''}';
      all['n ${n.id} text'] = '${n['text'] ?? ''}';
      all['n ${n.id} spot'] = '${at(n['place'])} ${b == null ? '-' : b.join(':')}';
    }
    for (final t in rec.of('tagged')) {
      final i = t.id.indexOf('|');
      if (!(rec['note/${t.id.substring(0, i)}']?.gone ?? true) && !(rec['tag/${t.id.substring(i + 1)}']?.gone ?? true)) all['t ${t.id}'] = 'on';
    }
    for (final a in rec.of('answer')) {
      final i = a.id.lastIndexOf(' '), text = '${a['text'] ?? ''}';
      if (text.isNotEmpty) all['a ${at(a.id.substring(0, i))} ${a.id.substring(i + 1)}'] = text;
    }
    return all;
  }

  Future<void> inArk(Device d) async {
    final a = d.ark, before = arkShows(a), notes = a.records.of('note').toList(), marks = [for (final m in a.records.of('mark')) if ((m['words']! as List).isNotEmpty) m];

    switch (r.nextInt(12)) {
      case 0 || 1:
        final p = pick(_places), b = 1 + r.nextInt(20), from = r.nextInt(9);
        await a.highlight(Put(p), [[p.isBible ? 2 : 1, b, from, from + r.nextInt(9)]], 1 + r.nextInt(6), keep: false);
      case 2:
        final p = pick(_places);
        await a.saveNote('n${seed}a${++_word}', title: words(), text: words(), colour: r.nextInt(3), put: chance(.2) ? null : Put(p, block: [p.isBible ? 2 : 1, 1 + r.nextInt(20)]), add: {if (chance(.3)) 'Talks'});
      case 3 || 4 || 5 when notes.isNotEmpty:
        final n = pick(notes);
        for (var i = 0; i < 1 + r.nextInt(3); i++) {
          chance(.3) ? await a.saveNote(n.id, title: words()) : await a.saveNote(n.id, text: words());
        }
      case 6 when marks.isNotEmpty:
        await a.recolour(pick(marks).id, 1 + r.nextInt(6));
      case 7 when notes.isNotEmpty && chance(.6):
        final n = pick(notes);
        await a.delete('note', n.id);
        if (chance(.2)) {
          await a.restore('note', n.id);
          out.make(d.known, 'n ${n.id} here', 'yes');
        }
      case 8 when marks.isNotEmpty && chance(.6):
        await a.unmark(pick(marks).id);
      case 9 when notes.isNotEmpty:
        final n = pick(notes), t = pick(['Talks', 'Família', 'New']), on = a.records['tagged/${n.id}|$t'];
        await a.saveNote(n.id, add: {if (on?.gone ?? true) t}, drop: {if (!(on?.gone ?? true)) t});
      case 10 when notes.isNotEmpty && chance(.5):
        final p = pick(_places);
        await a.saveNote(pick(notes).id, put: Put(p, block: [p.isBible ? 2 : 1, 1 + r.nextInt(20)]));
      case _:
        await a.saveAnswer(_places.last, 'tt${r.nextInt(4)}', chance(.2) ? '' : words());
    }
    out.where = 'day $days Ark ${d.n} by hand';
    notice(before, arkShows(a), d.known);
    check(d, 'after writing in Ark');
  }

  Future<void> reopen(Device d) async {
    await d.ark.close();
    await openArk(d);
    check(d, 'opened again');
  }

  Future<void> sync(Device d) async {
    box.bad = chance(.3);
    try {
      final round = await Sync(d.ark.vault, box, d.ark.secret, now: () => now.add(d.off)).round();
      if (round.disagree) bad('${d.n}: two devices don\'t agree');
      if (round.unreadable > 0) bad('${d.n}: a letter that can\'t be read');
      for (final c in _mail.entries) {
        if (d.ark.records.seen.entries.any((e) => e.key == c.key)) {}
      }
    } on SocketException {
      // As far as it came.
    }
    box.bad = false;
    learn(d);
    await settle(d, 'synced');
  }

  // Which versions went along with which change: a device that has a change knows
  // what its writer knew then.
  final _mail = <String, Map<int, Known>>{};
  void remember(Device d) {
    final k = copyOf(d.known), mine = [for (final e in d.ark.records.seen.entries) if (e.key.startsWith(d.ark.vault.device)) e], grown = [for (final e in mine) if (!(_mail[e.key]?.containsKey(e.value) ?? false)) e];
    if (grown.isNotEmpty) d.last = [for (final e in grown) (_mail[e.key] ??= {})[e.value] = copyOf(k)];
    if (grown.isNotEmpty) return;
    // Known here without a change of its own: only what was made here.
    for (final had in d.last) {
      for (final w in k.entries) {
        (had[w.key] ??= {}).addAll(w.value.where((n) => identical(out.by[n], d.known)));
      }
    }
  }

  void learn(Device d) {
    for (final e in d.ark.records.seen.entries) {
      if (e.key.startsWith(d.ark.vault.device)) continue;
      final all = _mail[e.key], upTo = (all?.keys.where((n) => n <= e.value).toList()?..sort())?.lastOrNull;
      if (upTo != null) out.tell(d.known, all![upTo]!);
    }
  }

  /// The questions are answered by someone who knows what's newest.
  Future<void> settle(Device d, String when, {bool sure = false}) async {
    final a = d.ark;
    await a.keepBoth();
    for (var i = 0; (sure || answers(d)) && a.records.conflicts.isNotEmpty && i < 200; i++) {
      final c = a.records.conflicts.first, k = _what(c);
      asked++;
      final heads = out.heads(d.known[k]), live = [for (final h in heads) if (h.value.isNotEmpty && !out.old(h, heads)) h.value];
      if (c.record.kind == 'answer' && c.field == 'gone') {
        if (!live.every((v) => c.record.stands('text', v))) bad('${d.n}: asked about the answer $k, but one of $live is nowhere');
      }
      if (heads.length == 1) needless++;
      if (c.field == 'gone') {
        final away = live.isEmpty || chance(.3);
        await a.settle(c, away);
        if (k.endsWith(' here')) {
          out.make(d.known, k, away ? '' : 'yes');
        } else if (away) {
          out.make(d.known, k, '');
        }
      } else {
        final good = [for (final x in c.choices) if (live.contains('${x.value}')) x.value];
        final choice = good.isEmpty ? pick(c.choices).value : pick(good);
        await a.settle(c, choice);
        // Chosen one way here and the other way there: then this choice counts.
        if (good.isEmpty && choice is! List) out.make(d.known, k, '$choice');
      }
    }
    check(d, when);
  }

  /// Not every question is answered at once, nor on every device.
  bool answers(Device d) => level2 ? false : level1 ? d.n == 0 : chance(.4);
  bool level1 = false, level2 = false;

  String _what(Conflict c) {
    final id = c.record.id;
    if (c.record.kind != 'answer') return '${c.record.kind[0]} $id ${c.field == 'gone' ? 'here' : c.field}';
    final i = id.lastIndexOf(' ');
    return 'a d${Place.parse(id.substring(0, i)).document} ${id.substring(i + 1)}';
  }

  /// Ark on [d] shows the newest of everything it can know of.
  void check(Device d, String when) {
    out.where = 'day $days Ark ${d.n} $when';
    final shows = arkShows(d.ark), texts = {for (final e in shows.entries) if (e.key.endsWith(' text') || e.key.endsWith(' title')) e.value, for (final e in d.known.entries) if (e.key.startsWith('n ')) for (final n in e.value) if (out.beside.contains(n)) out.all[n]!.value};
    final open = {for (final c in d.ark.records.conflicts) ...[_what(c), if (c.field == 'gone') '${_what(c).replaceAll(' here', '')} ${c.record.kind == 'note' ? 'text' : 'colour'}', if (c.record.kind == 'note' && c.field == 'gone') ...['n ${c.record.id} title', 'n ${c.record.id} spot']]};
    // The same words highlighted twice, apart: one stays, in the last colour.
    final one = {for (final e in shows.entries) if (e.key.startsWith('m ') && e.key.endsWith(' words')) e.value: e.key.split(' ')[1]};
    for (final what in [...d.known.keys]) {
      if (!what.startsWith('m ') || !what.endsWith(' here') || shows[what] != null || !out.heads(d.known[what]).any((h) => h.value.isNotEmpty)) continue;
      final twin = out.heads(d.known['m ${what.split(' ')[1]} words']).map((h) => one[h.value]).nonNulls.firstOrNull;
      if (twin == null) continue;
      out.make(d.known, what, '');
      if (!out.heads(d.known['m $twin colour']).any((h) => h.value == shows['m $twin colour'])) out.make(d.known, 'm $twin colour', shows['m $twin colour']!);
    }
    for (final what in {...d.known.keys, ...shows.keys}) {
      final heads = out.heads(d.known[what]), v = shows[what] ?? '', kind = what[0];
      if (heads.isEmpty) {
        // A second version that was kept beside the first.
        if (v.isNotEmpty) out.beside.add(out.make(d.known, what, v).n);
        if (kind == 'n' && what.endsWith(' here')) twice++;
        continue;
      }
      final id = what.split(' ')[1];
      if (!alive(what, shows) || open.contains(what)) continue;
      // A tag goes along with a note that's deleted, and stays with one that's kept.
      if (kind == 't' && (d.known['n ${id.split('|').first} here'] ?? const <int>{}).any((n) => out.all[n]!.value.isEmpty)) continue;
      if (what.endsWith(' here')) {
        final gone = heads.every((h) => h.value.isEmpty);
        if (gone && v.isNotEmpty || !gone && v.isEmpty && heads.length == 1) {
          // Deleted in one place and changed in another is a question, and its answer.
          final others = [for (final f in kind == 'n' ? const ['title', 'text'] : const ['colour', 'words']) ...out.heads(d.known['$kind $id $f'])];
          final apart = heads.any((h) => h.value.isEmpty && others.any((o) => !(h.aware?.contains(o.n) ?? true)));
          if (!(gone && apart)) bad('${d.n} $when: $what is "${v.isEmpty ? 'gone' : 'there'}", should be ${[for (final h in heads) h.value.isEmpty ? 'gone' : 'there']}');
        }
      } else if (!heads.any((h) => h.value == v) && !(heads.any((h) => h.value.isEmpty) && d.known[what]!.any((n) => out.all[n]!.value == v))) {
        // With a clock that's days off the older one can stay in front, as long
        // as the newer ones are kept beside it.
        final beside = (what.endsWith(' text') || what.endsWith(' title')) && heads.every((h) => texts.contains(h.value)) && d.known[what]!.any((n) => out.all[n]!.value == v);
        if (!beside) bad('${d.n} $when: $what is "$v", should be ${[for (final h in heads) h.value]}');
      } else if (heads.length > 1 && (what.endsWith(' text') || what.endsWith(' title')) && !open.contains('n $id here')) {
        for (final h in heads) {
          // One that was known and written over elsewhere is no second version.
          // Nor is what was deleted, when what another wrote keeps the note.
          if (d.known['n $id here']?.any((n) => out.all[n]!.aware!.contains(h.n) && out.all[n]!.value.isEmpty) ?? false) continue;
          if (out.old(h, heads) || out.beside.any((n) => out.all[n]!.value == h.value)) continue;
          // Then it's at least among the note's earlier versions.
          if (out.replaced.contains(h.n) || h.past.any(out.replaced.contains)) {
            if (d.ark.records.since(const {}).any((c) => c.id == id && (c.fields['text'] == h.value || c.fields['title'] == h.value))) continue;
          }
          if (h.value.trim().isNotEmpty && !texts.contains(h.value)) bad('${d.n} $when: "${h.value}" of $what was lost');
        }
      }
      if (open.contains(what)) continue;
      // Settled: one version from here on.
      // A place isn't asked about: of two it shows the one chosen last, and which that is can
      // change until it has heard of everything.
      if (what.endsWith(' spot') && heads.length > 1) continue;
      if (!open.contains(what) && (heads.length > 1 || heads.single.value != v)) out.make(d.known, what, v);
      if (wrong.length > 4) return;
    }
    remember(d);
  }

  Future<void> backUp(Device d) async {
    // Now and then through another device. `OWN=1`: never, as it should be
    // (docs/SYNC.md says what can't be told when it happens before they meet).
    final to = chance(Platform.environment['OWN'] == '1' ? 0 : .12) ? pick(devices) : d, l = d.library, bytes = l.file(now, const {});
    final got = await Ark.look(bytes), know = copyOf(l.known);
    // What was deleted there before its first backup, nobody can tell either.
    final first = to.ark.vault.local('source ${got.source}') == null;
    var done = await to.ark.take(got, ours: to == d);
    if (done.result == IntakeResult.askFirst) done = await to.ark.take(got, ours: to == d, sure: true);
    came++;
    if (done.result == IntakeResult.older) return bad('${to.n}: a new backup was called an old one');
    if (chance(.3)) {
      final again = await to.ark.take(got, ours: to == d);
      if (again.result != IntakeResult.older && again.added + again.changed + again.missing.length > 0) bad('${to.n}: the same backup brought something twice');
    }
    // Through another Ark nobody can tell what was deleted there, nor what it
    // had seen: a question may come of that, but nothing gets lost.
    // The same when all that a restored file brought is gone again: then
    // nothing in the backup tells that it ever was restored.
    final blind = first || to == d && d.fresh && d.ark.vault.local('handed ${got.source}') != null && _fewLeft(d);
    if (blind && !first && d.brought.isNotEmpty) unsure++;
    if (to == d && !blind) d.fresh = false;
    if (to != d || blind) {
      final shows = d.library.shows(), there = arkShows(to.ark);
      // Nor whether a tag was taken off there, or came off with an old file.
      for (final k in to.known.keys.where((k) => k[0] == 't').toList()) {
        if (!alive(k, shows) || !alive(k, there) || shows[k] != null || there[k] != null || out.heads(to.known[k]).every((h) => h.value.isEmpty)) continue;
        out.make(to.known, k, '');
        tags++;
      }
      for (final e in know.entries) {
        // Unless it had seen it there before, and now it isn't.
        if (to.known.containsKey(e.key) && (shows[e.key] ?? '').isEmpty && (there[e.key] ?? '').isEmpty && alive(e.key, there)) (to.known[e.key] ??= {}).addAll(e.value);
      }
      know.removeWhere((k, v) => (shows[k] ?? '').isEmpty || k[0] == 't' && (to.known[k]?.any((n) => out.all[n]!.value.isEmpty) ?? false));
      for (final k in know.keys) {
        if (!out.heads(know[k]).every((h) => to.known[k]?.contains(h.n) ?? false)) out.make(to.known, k, shows[k]!, alone: true).really = {...?know[k]};
      }
      know.clear();
    }
    out.tell(to.known, know);
    await settle(to, 'took in JW ${d.n}');
    if (to != d || wrong.isNotEmpty || !chance(.7)) return;
    while (to.ark.records.conflicts.isNotEmpty) {
      await settle(to, 'answered', sure: true);
    }
    final s = to.ark.sources.firstWhere((s) => s.name == l.name);
    try {
      final f = await to.ark.make(s);
      files++;
      await f.given(); // the app says so as soon as it's shared
      d.made = (file: f.bytes, known: copyOf(d.known));
    } on BackupError catch (e) {
      bad('${d.n}: no file: ${e.message}');
    }
    if (d.made != null && chance(.6)) await restore(d);
  }

  /// Less than half of what it brought is still there: Ark rather thinks it was
  /// never restored, since thinking it was would delete things.
  bool _fewLeft(Device d) {
    final shows = d.library.shows(), all = d.brought.keys.where((k) => k.endsWith(' here')).toList();
    return all.where(shows.containsKey).length * 2 < all.length || all.isEmpty;
  }

  Future<void> restore(Device d) async {
    final m = d.made!, l = d.library;
    d.made = null;
    // He was told to make a backup first. What's newer than that is replaced.
    final own = l.own(), had = l.shows();
    l.restore(m.file);
    for (final e in l.known.entries) {
      out.replaced.addAll(e.value.difference(m.known[e.key] ?? const {}));
    }
    d.brought = {for (final e in l.shows().entries) if (had[e.key] != e.value) e.key: e.value};
    restored++;
    d.fresh = true;
    l.known
      ..clear()
      ..addAll(copyOf(m.known));
    final shows = l.shows();
    for (final what in {...shows.keys, ...m.known.keys}) {
      final h = out.heads(m.known[what]), v = shows[what] ?? '';
      if (!alive(what, shows)) continue;
      if (what[0] == 't' && (m.known['n ${what.split(' ')[1].split('|').first} here'] ?? const <int>{}).any((n) => out.all[n]!.value.isEmpty)) continue;
      if (h.isEmpty ? v.isNotEmpty : !h.any((x) => x.value == v)) bad('JW ${d.n} after restoring: $what is "$v", should be ${[for (final x in h) x.value]}');
    }
    if (l.ask("select 1 from TagMap join Tag using (TagId) where Type = 0").isEmpty) bad('JW ${d.n} lost its favourites');
    if (l.ask('pragma foreign_key_check').isNotEmpty) bad('JW ${d.n} has a broken file');
    if (own.isEmpty) bad('nothing of its own');
  }

  /// All of them in step: then they all show the same.
  Future<void> level() async {
    level1 = true;
    for (var i = 0; i < 7 && wrong.isEmpty; i++) {
      level1 = i < 4;
      level2 = i >= 4;
      for (final d in devices) {
        await sync(d);
      }
    }
    level1 = level2 = false;
    final all = [for (final d in devices) canonical(arkShows(d.ark))];
    if (wrong.isEmpty && all.toSet().length > 1) {
      final a = [for (final d in devices) arkShows(d.ark)];
      for (final k in {for (final x in a) ...x.keys}) {
        final v = [for (final x in a) x[k]];
        if (v.toSet().length > 1) bad('in step, but $k is $v; waiting ${[for (final d in devices) d.ark.records.waiting.length]} seen ${[for (final d in devices) d.ark.records.seen]}');
        if (wrong.length > 2) break;
      }
    }
  }
}
