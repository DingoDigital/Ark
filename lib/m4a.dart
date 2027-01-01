import 'dart:typed_data';

/// AAC as it comes out while recording (ADTS: each piece says what it is), put
/// into an .m4a file, which knows how long it is and can be wound. The sound
/// itself isn't touched. Null if there's no sound in [adts]; whatever stands
/// after the last whole piece is left out, so a file that was cut off is fine.
({Uint8List bytes, Duration length})? intoM4a(Uint8List adts) {
  const rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000];
  final sizes = <int>[], from = <int>[];
  var i = 0, rate = -1, channels = 1;
  while (i + 7 <= adts.length) {
    if (adts[i] != 0xff || adts[i + 1] & 0xf6 != 0xf0) {
      i++; // something got in between: on to the next piece
      continue;
    }
    final head = adts[i + 1] & 1 == 1 ? 7 : 9, n = (adts[i + 3] & 3) << 11 | adts[i + 4] << 3 | adts[i + 5] >> 5, r = adts[i + 2] >> 2 & 15;
    if (n <= head || r >= rates.length || rate >= 0 && r != rate) {
      i++;
      continue;
    }
    if (i + n > adts.length) break;
    if (rate < 0) channels = (adts[i + 2] & 1) << 2 | adts[i + 3] >> 6;
    rate = r;
    from.add(i + head);
    sizes.add(n - head);
    i += n;
  }
  if (sizes.isEmpty) return null;
  final hz = rates[rate], count = sizes.length, samples = count * 1024, ms = samples * 1000 ~/ hz;
  const each = 40; // pieces to a chunk, about a second

  List<int> u16(int v) => [v >> 8 & 255, v & 255];
  List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  Uint8List box(String name, List<List<int>> parts) {
    final n = parts.fold(8, (a, p) => a + p.length), b = BytesBuilder(copy: false)
      ..add(u32(n))
      ..add(name.codeUnits);
    parts.forEach(b.add);
    return b.takeBytes();
  }

  const same = [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x40, 0, 0, 0];
  const none = [0, 0, 0, 0];
  final says = [2 << 3 | rate >> 1, (rate & 1) << 7 | channels << 3], most = sizes.reduce((a, b) => a > b ? a : b), bits = sizes.fold(0, (a, b) => a + b) * 8 * hz ~/ samples;
  final esds = [
    ...none,
    ...[3, 25, 0, 0, 0],
    ...[4, 17, 0x40, 0x15, ...u32(most).sublist(1), ...u32(bits), ...u32(bits)],
    ...[5, 2, ...says],
    ...[6, 1, 2],
  ];
  final chunks = (count + each - 1) ~/ each, rest = count % each;
  final lengths = Uint8List(count * 4), starts = Uint8List(chunks * 4);
  final data = ByteData.sublistView(lengths);
  for (var k = 0; k < count; k++) {
    data.setUint32(k * 4, sizes[k]);
  }
  final what = box('ftyp', ['M4A '.codeUnits, none, 'M4A '.codeUnits, 'mp42'.codeUnits, 'isom'.codeUnits]);
  Uint8List moov() => box('moov', [
        box('mvhd', [none, none, none, u32(1000), u32(ms), [0, 1, 0, 0, 1, 0, 0, 0], none, none, same, for (var k = 0; k < 6; k++) none, u32(2)]),
        box('trak', [
          box('tkhd', [[0, 0, 0, 7], none, none, u32(1), none, u32(ms), none, none, none, [1, 0, 0, 0], same, none, none]),
          box('mdia', [
            box('mdhd', [none, none, none, u32(hz), u32(samples), [0x55, 0xc4, 0, 0]]),
            box('hdlr', [none, none, 'soun'.codeUnits, none, none, none, [0]]),
            box('minf', [
              box('smhd', [none, none]),
              box('dinf', [box('dref', [none, u32(1), box('url ', [[0, 0, 0, 1]])])]),
              box('stbl', [
                box('stsd', [none, u32(1), box('mp4a', [[0, 0, 0, 0, 0, 0, 0, 1], none, none, u16(channels), u16(16), none, u16(hz), [0, 0], box('esds', [esds])])]),
                box('stts', [none, u32(1), u32(count), u32(1024)]),
                box('stsc', [none, if (rest == 0 || chunks == 1) ...[u32(1), u32(1), u32(chunks == 1 ? count : each), u32(1)] else ...[u32(2), u32(1), u32(each), u32(1), u32(chunks), u32(rest), u32(1)]]),
                box('stsz', [none, none, u32(count), lengths]),
                box('stco', [none, u32(chunks), starts]),
              ]),
            ]),
          ]),
        ]),
      ]);
  // Where the sound begins is known once the list itself is as long as it will be.
  final begins = what.length + moov().length + 8, at = ByteData.sublistView(starts);
  for (var k = 0, on = begins; k < count; on += sizes[k], k++) {
    if (k % each == 0) at.setUint32(k ~/ each * 4, on);
  }
  final sound = sizes.fold(0, (a, b) => a + b), out = BytesBuilder(copy: false)
    ..add(what)
    ..add(moov())
    ..add(u32(sound + 8))
    ..add('mdat'.codeUnits);
  for (var k = 0; k < count; k++) {
    out.add(Uint8List.sublistView(adts, from[k], from[k] + sizes[k]));
  }
  return (bytes: out.takeBytes(), length: Duration(milliseconds: ms));
}
