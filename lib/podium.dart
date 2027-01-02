import 'package:flutter/foundation.dart';

/// What the rest of Ark has to know while a talk is given, or a part at the
/// meeting: a verse that's opened then is read from as far away as the talk.
class Podium extends ChangeNotifier {
  /// How large the talk's letters are; null while none is given.
  double? letters;

  /// As in Ark (0), light (1) or dark (2): in a dark hall a white box blinds.
  int light = 0;

  void set(double? letters, int light) {
    if (letters == this.letters && light == this.light) return;
    this.letters = letters;
    this.light = light;
    notifyListeners();
  }

  /// Closes the floating box in front; null while none is open.
  VoidCallback? close;
}
