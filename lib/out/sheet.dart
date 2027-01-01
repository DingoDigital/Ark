import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

import 'given.dart';
import 'pdf.dart';

/// What the code on the sheet starts with, so a camera that isn't Ark's doesn't
/// take the key for words to search the web for.
const keyCode = 'ark-key:';

/// [text] as a picture of a code, black on white.
Uint8List codePicture(String text) {
  const dot = 12, room = 4;
  final code = QrImage(QrCode(payload: QrPayload.fromString(text), errorCorrectLevel: QrErrorCorrectLevel.quartile)), n = code.moduleCount, all = (n + room * 2) * dot;
  final p = img.Image(width: all, height: all)..clear(img.ColorRgb8(255, 255, 255));
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (code.isDark(r, c)) img.fillRect(p, x1: (c + room) * dot, y1: (r + room) * dot, x2: (c + room + 1) * dot - 1, y2: (r + room + 1) * dot - 1, color: img.ColorRgb8(0, 0, 0));
    }
  }
  return img.encodePng(p);
}

/// One page with the recovery key, a code of it to scan, and what to do.
Given keySheet(String key, DateTime day) {
  final parts = key.split('-'), code = codePicture('$keyCode$key');
  GLine step(int n, String words) => GLine([Bit(words)], list: 'ordered', n: n);
  return Given('The key to my Ark', about: ['Printed on ${day.day} ${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][day.month - 1]} ${day.year}'], [
    const GLine([Bit('Whoever has this page can read everything in Ark. Keep it where you keep your passport, not near the devices.', bold: true)]),
    const GLine([]),
    for (var i = 0; i < 9; i += 3) GLine([Bit(parts.sublist(i, i + 3).join('  -  '), bold: true, size: 1.6)]),
    GLine(const [], part: GPicture('key', code, 600, 600, .46, '')),
    const GLine([Bit('If every device is lost')], head: 2),
    step(1, 'Get Ark on a new phone or computer: dingodigital.app has it.'),
    step(2, 'Choose "I have Ark on another device".'),
    step(3, 'On a phone, scan the code above. Or choose "Type the key instead" and type it.'),
    step(4, 'If your devices were syncing, everything comes back by itself. If not, start with "Open a backup file" instead, with the newest one Ark made.'),
    const GLine([]),
    const GLine([Bit('Nobody can make this key again, not even the maker of Ark. After you change the key, print a new page and destroy this one.', ink: '6E6880')]),
  ]);
}

Future<Uint8List> keyPdf(String key, DateTime day) => asPdf(keySheet(key, day));
