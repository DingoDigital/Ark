import 'dart:typed_data';

import 'package:ark/m4a.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pieces as an encoder writes them: [n] bytes each, 44100 a second, one channel.
Uint8List adts(int pieces, {int n = 40}) => Uint8List.fromList([
      for (var i = 0; i < pieces; i++) ...[0xff, 0xf1, 1 << 6 | 4 << 2, 1 << 6 | (n + 7) >> 11, (n + 7) >> 3 & 255, ((n + 7) & 7) << 5 | 31, 0xfc, for (var k = 0; k < n; k++) i & 127],
    ]);

int u32(Uint8List b, int i) => ByteData.sublistView(b).getUint32(i);
int find(Uint8List b, String name) => String.fromCharCodes(b).indexOf(name);

void main() {
  test('pieces of sound become a file that knows its length and where each part is', () {
    final made = intoM4a(adts(431))!, b = made.bytes;
    expect(made.length.inMilliseconds, 431 * 1024 * 1000 ~/ 44100);
    // Box after box, nothing over.
    final boxes = <String>[];
    for (var i = 0; i < b.length; i += u32(b, i)) {
      boxes.add(String.fromCharCodes(b, i + 4, i + 8));
    }
    expect(boxes, ['ftyp', 'moov', 'mdat']);
    expect(u32(b, find(b, 'stsz') + 12), 431);
    // The first chunk is right at the sound, the second forty pieces on.
    final at = find(b, 'stco') + 12, sound = find(b, 'mdat') + 4;
    expect([u32(b, at), u32(b, at + 4)], [sound, sound + 40 * 40]);
    expect(b[u32(b, at + 4)], 40);
  });

  test('a file that was cut off keeps all the whole pieces', () {
    final whole = adts(100), b = Uint8List.sublistView(whole, 0, whole.length - 20);
    expect(intoM4a(b)!.length, intoM4a(adts(99))!.length);
    expect(intoM4a(Uint8List(0)), isNull);
    expect(intoM4a(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9])), isNull);
  });
}
