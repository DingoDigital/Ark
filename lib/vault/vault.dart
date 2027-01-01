import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../version.dart';
import 'change.dart';
import 'keys.dart';

class VaultError implements Exception {
  const VaultError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A newer Ark kept this, in a way this one doesn't know. It's left as it is.
class NewerArk extends VaultError {
  const NewerArk(this.format) : super('This was last used by a newer Ark (0.$format), and this one is 0.$arkFormat. Update Ark on this device, and everything is there. Nothing was changed.');
  final int format;
}

/// One thing to write; see [Change.fields].
typedef Edit = ({String kind, String id, Map<String, Object?> fields});

/// Ark's data on one device: a single file that only ever grows, every piece
/// of it encrypted before it reaches the disk. How it's laid out and why:
/// docs/SYNC.md.
class Vault {
  Vault._(this._path, this._file, this._secret, this._key, this.device, this.format);

  final String _path, device;

  /// What this Ark writes ([arkFormat]), and what the file was written as.
  final int format;
  int _was = firstFormat;
  /// The clock; a test lives through years with its own.
  DateTime Function() now = DateTime.now;
  final RandomAccessFile _file;
  final Secret _secret;
  final SecretKey _key;
  final records = Records();
  final _local = <String, Object?>{};
  int _pieces = 0;
  Future<void> _last = Future.value();
  bool _broken = false;

  /// Bytes at the end that a crash cut short, moved to a file beside it.
  int cutShort = 0;

  static final _magic = ascii.encode('ARKVAULT1\n');
  static const _saltSize = 16, _headSize = 10 + _saltSize;

  /// [device] is this installation's own name, kept with the key and not in
  /// the file: a copied file must not pass for the device it came from.
  static Future<Vault> open(String path, Secret secret, {required String device, int format = arkFormat}) async {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(device)) throw ArgumentError.value(device, 'device');
    final file = await File(path).open(mode: FileMode.append);
    try {
      await file.lock();
    } on FileSystemException {
      await file.close();
      throw const VaultError('Ark is already open.');
    }
    try {
      final size = await file.length();
      if (size < _headSize) {
        // New, or the very first write never finished: nothing is in it.
        await file.truncate(0);
        final salt = randomBytes(_saltSize);
        final v = Vault._(path, file, secret, await secret.key('file', salt), device, format);
        await file.setPosition(0);
        await file.writeFrom([..._magic, ...salt]);
        await v._append({'l': <String, Object?>{}, ..._mark(format)});
        return v;
      }
      await file.setPosition(0);
      final all = await file.read(size);
      if (!_same(Uint8List.sublistView(all, 0, 10), _magic)) throw const VaultError('This is not an Ark vault.');
      final v = Vault._(path, file, secret, await secret.key('file', Uint8List.sublistView(all, 10, _headSize)), device, format);
      await v._read(all);
      if (v._was < format) await v._raise(all);
      await v._readTail();
      return v;
    } catch (_) {
      await file.close();
      rethrow;
    }
  }

  static Map<String, Object?> _mark(int format) => {if (format > firstFormat) 'n': format};

  /// Before this Ark writes the first thing an older one couldn't read, the
  /// file as it was is put beside it. Only then does it say what it is now.
  Future<void> _raise(Uint8List was) async {
    final to = File('$_path.before-$format'), part = File('${to.path}.part');
    try {
      await part.writeAsBytes(was, flush: true);
      final back = await part.readAsBytes();
      if (back.length != was.length || !_same(back, was)) throw const FileSystemException('Not written whole');
      await part.rename(to.path);
    } on FileSystemException {
      throw const VaultError('This Ark first puts a copy of your notes aside, and there wasn\'t room for it. Make some room and try again. Nothing was changed.');
    }
    await _append(_mark(format));
    _was = format;
  }

  /// Throws, before anything of it is used, when a newer Ark wrote [piece].
  static int _known(Map<String, Object?> piece, int format) {
    final n = piece['n'];
    if (n is int && n > format) throw NewerArk(n);
    return n is int ? n : firstFormat;
  }

  static bool _same(List<int> a, List<int> b) {
    for (var i = 0; i < b.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static Uint8List _number(int n) => Uint8List(8)..buffer.asByteData().setUint64(0, n);

  Future<void> _read(Uint8List all) async {
    var at = _headSize;
    final early = await _early(all);
    while (at < all.length) {
      if (_pieces < early.length && early[_pieces] != null) {
        final (piece, next) = early[_pieces]!;
        final n = _known(piece, format);
        if (n > _was) _was = n;
        _take(piece);
        _pieces++;
        at = next;
        continue;
      }
      final left = all.length - at;
      final size = left < 4 ? 0 : ByteData.sublistView(all, at).getUint32(0);
      final whole = size >= sealRoom && left >= 4 + size;
      final clear = whole ? await unseal(Uint8List.sublistView(all, at + 4, at + 4 + size), _key, _number(_pieces)) : null;
      if (clear == null) {
        if (_pieces == 0) throw const VaultError('That key doesn\'t open this vault.');
        // A crash can only spoil the last piece. Anything else is damage, and
        // that is never papered over.
        final last = !whole || left == 4 + size;
        if (!last) throw VaultError('The vault is damaged at byte $at of ${all.length}.');
        cutShort = left;
        try {
          await File('$_path.cut-${DateTime.now().millisecondsSinceEpoch}').writeAsBytes(Uint8List.sublistView(all, at), flush: true);
        } on FileSystemException {
          // No room for a copy: half a piece can't be read by anyone, so Ark
          // still opens. A whole one that's spoiled is never thrown away.
          if (whole) rethrow;
        }
        await _file.truncate(at);
        await _file.flush();
        break;
      }
      final piece = jsonDecode(utf8.decode(gzip.decode(clear))) as Map<String, Object?>, n = _known(piece, format);
      if (n > _was) _was = n;
      _take(piece);
      _pieces++;
      at += 4 + size;
    }
    await _file.setPosition(await _file.length());
  }

  // Every save is a piece, so there are thousands. A few at a time are opened
  // beside each other; null, or a shorter list, where one doesn't open: that's
  // for the careful way above to judge.
  Future<List<(Map<String, Object?>, int)?>> _early(Uint8List all) async {
    final starts = <int>[], view = ByteData.sublistView(all);
    var at = _headSize;
    while (at + 4 <= all.length) {
      final size = view.getUint32(at);
      if (size < sealRoom || at + 4 + size > all.length) break;
      starts.add(at);
      at += 4 + size;
    }
    if (starts.length < 150) return const [];
    starts.add(at);
    final key = Uint8List.fromList(await _key.extractBytes()), by = Platform.numberOfProcessors.clamp(1, 4), n = starts.length - 1;
    final parts = await Future.wait([
      for (var i = 0; i < by; i++) _some(Uint8List.sublistView(all, starts[n * i ~/ by], starts[n * (i + 1) ~/ by]), key, n * i ~/ by, starts[n * i ~/ by]),
    ]);
    return [for (final p in parts) ...p];
  }

  // On its own, so nothing else goes along.
  static Future<List<(Map<String, Object?>, int)?>> _some(Uint8List part, Uint8List key, int first, int from) {
    final mine = Uint8List.fromList(part);
    return Isolate.run(() async {
      final k = SecretKey(key), out = <(Map<String, Object?>, int)?>[], view = ByteData.sublistView(mine);
      for (var at = 0; at < mine.length;) {
        final end = at + 4 + view.getUint32(at), clear = await unseal(Uint8List.sublistView(mine, at + 4, end), k, _number(first + out.length));
        out.add(clear == null ? null : (jsonDecode(utf8.decode(gzip.decode(clear))) as Map<String, Object?>, from + end));
        at = end;
      }
      return out;
    });
  }

  void _take(Map<String, Object?> piece) {
    if (piece['l'] case final Map<String, Object?> l) _local.addAll(l);
    if (piece['c'] case final List<Object?> c) records.add(c.map((j) => Change.fromJson(j! as Map<String, Object?>)));
  }

  // Where the last good piece ends, when half of one after it couldn't be taken
  // away. Nothing is written after that half: it would spoil all that follows.
  int? _torn;
  Future<void> _whole() async {
    if (_broken) throw const VaultError('Ark\'s storage is closed. Close Ark and open it again.');
    if (_torn case final end?) {
      await _file.truncate(end);
      await _file.setPosition(end);
      await _file.flush();
      _torn = null;
    }
  }

  /// On the disk for certain before anyone is told it's saved.
  // About how long it gets.
  static int _long(Object? v) => switch (v) { final String s => s.length, final List l => l.fold(0, (n, x) => n + _long(x)), final Map m => m.values.fold(0, (n, x) => n + 10 + _long(x)), _ => 4 };

  /// A whole backup at once is thousands of changes: that's done beside the screen.
  static Future<Uint8List> _sealed(Map<String, Object?> piece, SecretKey key, List<int> about) =>
      beside(((piece['c'] as List?)?.length ?? 0) * 300 + _long(piece['l']), key, (k) => seal(gzip.encode(utf8.encode(jsonEncode(piece))), k, about));

  Future<void> _append(Map<String, Object?> piece) async {
    await _whole();
    final end = await _file.position();
    try {
      final sealed = await _sealed(piece, _key, _number(_pieces));
      await _file.writeFrom([...Uint8List(4)..buffer.asByteData().setUint32(0, sealed.length), ...sealed]);
      await _file.flush();
      _pieces++;
    } catch (_) {
      // What's half there goes again, so the next one can follow on.
      try {
        await _file.truncate(end);
        await _file.setPosition(end);
        await _file.flush();
      } catch (_) {
        _torn = end;
      }
      rethrow;
    }
  }

  // What's being written right now. Each pause saves the whole text anew, and
  // an hour of it would leave hundreds of copies here and on every device. So
  // the newest change stays apart, in a small file of its own, and is replaced
  // there until something else is written, it's sent, or Ark closes. It's on
  // the disk just as surely; other devices never see one that can still change.
  Change? _tail;
  Change? get tail => _tail;
  File get _tailFile => File('$_path.now');
  late final _tailMark = utf8.encode('now $device');

  Future<void> _readTail() async {
    if (!await _tailFile.exists()) return;
    final clear = await unseal(await _tailFile.readAsBytes(), _key, _tailMark);
    if (clear == null) return; // another device's, or of another vault
    final piece = jsonDecode(utf8.decode(gzip.decode(clear))) as Map<String, Object?>;
    _known(piece, format);
    final c = Change.fromJson(piece['c']! as Map<String, Object?>);
    // Written into the vault since: then this is an old one.
    if (c.device == device && c.seq == records.count(device) + 1 && records.add([c]).isNotEmpty) _tail = c;
  }

  Future<void> _keepTail(Change c) async {
    await _whole();
    final part = File('${_tailFile.path}.part');
    await part.writeAsBytes(await seal(gzip.encode(utf8.encode(jsonEncode({'c': c, ..._mark(format)}))), _key, _tailMark), flush: true);
    await part.rename(_tailFile.path);
  }

  Future<void> _commit() async {
    if (_tail case final c?) {
      await _pay([c]);
      _tail = null;
    }
  }

  /// Writes down what came in when there was no room, and [more] after it.
  Future<void> _pay([List<Change> more = const []]) async {
    await _append({'c': [..._owed, ...more]});
    _owed.clear();
  }

  /// Nothing may still change from here on.
  Future<void> settled() => _tail == null ? Future.value() : _turn(_commit);

  /// What the mailbox lacks, of all that's for good.
  List<Change> unsent(Map<String, int> has) => records.since(has)..remove(_tail);

  /// Saves words that are still being written.
  Future<void> writeOn(Edit e, {Map<String, int>? knowing}) => _turn(() async {
        final seen = {...(knowing ?? records.seen)}..remove(device), was = _tail;
        final on = was != null && was.key == '${e.kind}/${e.id}' && canonical(was.seen) == canonical(seen);
        if (!on) await _commit();
        // It builds on these, so they're on the disk first.
        if (_owed.isNotEmpty) await _pay();
        final c = Change.fromJson(jsonDecode(jsonEncode(Change(device: device, seq: on ? was.seq : records.count(device) + 1, at: now().millisecondsSinceEpoch, kind: e.kind, id: e.id, fields: {if (on) ...was.fields, ..._staying(e)}, seen: seen, primary: isPrimary))) as Map<String, Object?>);
        await _keepTail(c);
        on ? records.retake(c) : records.add([c]);
        _tail = c;
      });

  /// One write at a time.
  /// Whether something asked for isn't on the disk yet.
  bool get busy => _waiting > 0;
  int _waiting = 0;

  Future<T> _turn<T>(Future<T> Function() work) {
    _waiting++;
    final mine = _last.then((_) => work());
    _last = mine.then((_) {}, onError: (_) {}).whenComplete(() => _waiting--);
    return mine;
  }

  bool get isPrimary => records['setting/primary']?['device'] == device;

  /// Saves [edits] together: all of them, or none if it's interrupted.
  ///
  /// [by] and [knowing] are for a JW Library handing in a backup: it writes
  /// under its own name, knowing only what it had (see intake.dart). Not
  /// [ours]: it's another device's, so it never decides as the primary.
  /// [decided]: Luca said so himself, which counts from any device.
  Future<List<Change>> write(List<Edit> edits, {String? by, Map<String, int>? knowing, bool ours = true, bool decided = false, Map<String, Object?> local = const {}}) => _turn(() async {
        if (edits.isNotEmpty) await _commit();
        final who = by == null ? device : '$device.$by';
        final seen = {...(knowing ?? records.seen)}..remove(who);
        final from = records.count(who), at = now().millisecondsSinceEpoch, primary = decided || ours && isPrimary;
        final changes = [
          for (final (i, e) in edits.indexed)
            // Through JSON, so what's in memory is just what a reopened file gives.
            Change.fromJson(jsonDecode(jsonEncode(Change(device: who, seq: from + i + 1, at: at, kind: e.kind, id: e.id, fields: by == null ? _staying(e) : e.fields, seen: seen, primary: primary))) as Map<String, Object?>),
        ];
        if (changes.isEmpty && local.isEmpty) return changes;
        await _append({if (changes.isNotEmpty || _owed.isNotEmpty) 'c': [..._owed, ...changes], if (local.isNotEmpty) 'l': local});
        _owed.clear();
        _local.addAll(local);
        records.add(changes);
        return changes;
      });

  /// Who writes in something that's in question keeps it: knowing of the
  /// deletion, the change would else go under with it.
  Map<String, Object?> _staying(Edit e) => !e.fields.containsKey('gone') && (records['${e.kind}/${e.id}']?.inQuestion ?? false) ? {...records['${e.kind}/${e.id}']!.kept, ...e.fields, 'gone': false} : e.fields;

  /// Takes in other devices' changes, with [local] saved in the same breath.
  Future<List<Change>> receive(List<Change> changes, {Map<String, Object?> Function()? local}) => _turn(() async {
        final done = records.add(changes), l = local?.call() ?? const {};
        _owed.addAll(done);
        if (_owed.isEmpty && l.isEmpty) return done;
        await _append({if (_owed.isNotEmpty) 'c': [..._owed], if (l.isNotEmpty) 'l': l});
        _owed.clear();
        _local.addAll(l);
        return done;
      });

  /// Came in, but there was no room for it on the disk: it goes along with the
  /// next that does fit, before it's said that they were taken in.
  final _owed = <Change>[];

  /// Notes to self that no other device gets, such as how far sync is.
  Object? local(String name) => _local[name];

  /// All whose name begins so, by what follows. A long list is kept as one
  /// each: nothing that was written goes, so the whole of it anew for every
  /// one that's added would stay for good, and be read at each start.
  Map<String, Object> locals(String begins) => {
        for (final MapEntry(:key, :value) in _local.entries)
          if (value != null && key.startsWith(begins)) key.substring(begins.length): value,
      };

  /// Settles a conflict everywhere: [value] is what [Conflict.field] becomes.
  /// For `gone`: true deletes for good, false keeps it.
  Future<void> settle(Conflict c, Object? value) => write([(kind: c.record.kind, id: c.record.id, fields: {c.field: value, if (c.field == 'gone' && value == false) ...c.record.kept})]);

  // Copies: everything written anew into one sealed file of the same kind.

  /// What a copy that leaves this device still says about this device: how
  /// Ark looks, and whether it syncs. Never the names of files of one's own.
  static bool _travels(String name) => name.startsWith('choice ') || const {'theme', 'sync on'}.contains(name);

  /// All of it as one sealed file, read back before it's handed out. [away]:
  /// it goes somewhere else than this device's own folder.
  Future<Uint8List> copy({required bool away}) => _turn(() async {
        await _commit();
        final salt = randomBytes(_saltSize), bytes = _secret.bytes, sum = records.digestBeside();
        final all = [for (final c in records.since(const {})) c.toJson()], local = {for (final e in _local.entries) if (!away || _travels(e.key)) e.key: e.value};
        return _besides(bytes, salt, all, local, (await sum).digest, format);
      });

  // On its own, so that nothing of the open file goes along.
  static Future<Uint8List> _besides(Uint8List secret, Uint8List salt, List<Map<String, Object?>> all, Map<String, Object?> local, String digest, int format) => Isolate.run(() => _sealCopy(secret, salt, all, local, digest, format));

  static Future<Uint8List> _sealCopy(Uint8List secret, Uint8List salt, List<Map<String, Object?>> all, Map<String, Object?> local, String digest, int format) async {
    final out = BytesBuilder(copy: false)..add([..._magic, ...salt]), s = Secret(secret), key = await s.key('file', salt);
    for (final (i, piece) in [{'l': local, ..._mark(format)}, if (all.isNotEmpty) {'c': all}].indexed) {
      final sealed = await seal(gzip.encode(utf8.encode(jsonEncode(piece))), key, _number(i));
      out
        ..add(Uint8List(4)..buffer.asByteData().setUint32(0, sealed.length))
        ..add(sealed);
    }
    final done = out.takeBytes();
    if ((await readCopy(done, s, format: format)).digest != digest) throw const VaultError('The copy wasn\'t the same, so it wasn\'t kept.');
    return done;
  }

  /// What a vault or a copy holds, without opening it for writing. Every piece
  /// must be whole.
  static Future<Records> readCopy(Uint8List all, Secret secret, {int format = arkFormat}) async {
    if (all.length < _headSize || !_same(Uint8List.sublistView(all, 0, 10), _magic)) throw const VaultError('This is not a backup made by Ark.');
    final key = await secret.key('file', Uint8List.sublistView(all, 10, _headSize)), out = Records();
    for (var at = _headSize, n = 0; at < all.length; n++) {
      final size = all.length - at < 4 ? 0 : ByteData.sublistView(all, at).getUint32(0);
      final clear = size < sealRoom || all.length - at < 4 + size ? null : await unseal(Uint8List.sublistView(all, at + 4, at + 4 + size), key, _number(n));
      if (clear == null) throw VaultError(n == 0 ? 'That key doesn\'t open this backup.' : 'This backup is damaged.');
      final piece = jsonDecode(utf8.decode(gzip.decode(clear))) as Map<String, Object?>;
      _known(piece, format);
      if (piece['c'] case final List<Object?> c) out.add(c.map((j) => Change.fromJson(j! as Map<String, Object?>)));
      at += 4 + size;
    }
    return out;
  }

  // Files: pictures, recordings and each backup as it came. Named by their
  // contents, so the same file is kept once, under a name that says nothing.

  String _blob(String name) => '$_path.files/$name';

  Future<String> keepFile(List<int> bytes) async {
    // A piece of something large would take all of it along to where it's sealed.
    if (bytes is Uint8List && bytes.length != bytes.buffer.lengthInBytes) bytes = Uint8List.fromList(bytes);
    return _keepFile(bytes);
  }

  Future<String> _keepFile(List<int> bytes) async {
    final name = await beside(bytes.length, await _secret.key('file names'), (k) async => base64Url.encode((await Hmac.sha256().calculateMac(bytes, secretKey: k)).bytes).replaceAll('=', ''));
    final f = File(_blob(name));
    if (!await f.exists()) {
      await f.parent.create(recursive: true);
      final part = File('${f.path}.part');
      await part.writeAsBytes(await beside(bytes.length, await _secret.key('files'), (k) => seal(bytes, k, utf8.encode(name))), flush: true);
      await part.rename(f.path);
    }
    _held[name] = true;
    return name;
  }

  Future<Uint8List> file(String name) async {
    final sealed = await File(_blob(name)).readAsBytes();
    final clear = await beside(sealed.length, await _secret.key('files'), (k) => unseal(sealed, k, utf8.encode(name)));
    return clear ?? (throw const VaultError('A stored file is damaged.'));
  }

  Future<bool> hasFile(String name) => File(_blob(name)).exists();

  /// The same at once, for what's drawn.
  bool holds(String name) => name.isNotEmpty && (_held[name] ??= File(_blob(name)).existsSync());
  final _held = <String, bool>{};
  Future<void> dropFile(String name) async {
    final f = File(_blob(name));
    if (await f.exists()) await f.delete();
    _held[name] = false;
  }

  Future<void> close() => _turn(() async {
        if (!_broken) await _commit().onError((_, _) {}); // it's safe where it is
        _broken = true;
        await _file.close();
      });
}
