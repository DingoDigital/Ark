import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// Every layer the screen is made of, by name.
Map<String, int> layers() {
  final all = <String, int>{};
  void walk(Layer? l) {
    for (; l != null; l = l.nextSibling) {
      // A layer that's fully there costs nothing; only a see-through one is blended.
      final name = l is OpacityLayer && (l.alpha == 255 || l.alpha == 0) ? 'Whole' : '${l.runtimeType}';
      all[name] = (all[name] ?? 0) + 1;
      if (l is ContainerLayer) walk(l.firstChild);
    }
  }

  for (final v in RendererBinding.instance.renderViews) {
    walk(v.debugLayer);
  }
  return all;
}

/// Ark is open for hours. When nothing happens it draws nothing at all, and
/// nothing on screen needs blurring or a layer to be blended.
void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('window', const Size(1280, 800))]) {
    testWidgets('every page rests: $name', (t) async {
      await open(t, size, bible: true);
      Future<void> rests(String where) async {
        await settle(t);
        // Long enough for everything that moves once to be done.
        for (var i = 0; i < 40; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(t.binding.hasScheduledFrame, isFalse, reason: '$where still draws');
        expect(t.binding.transientCallbackCount, 0, reason: '$where still moves');
        final l = layers();
        // The books of the Bible once had a layer each, the same as one for all.
        expect(l['PictureLayer'], lessThan(60), reason: '$where: $l');
        for (final dear in ['BackdropFilterLayer', 'OpacityLayer', 'ShaderMaskLayer', 'ColorFilterLayer', 'ImageFilterLayer']) {
          expect(l[dear] ?? 0, 0, reason: '$where: $dear');
        }
      }

      await rests('Home');
      for (final tab in ['Bible', 'Library', 'Notes', if (size.width > 1000) ...['Audio', 'Browse', 'Settings']]) {
        final to = size.width > 1000 ? find.byKey(ValueKey('tab $tab')) : find.widgetWithText(NavigationDestination, tab);
        await t.tap(to.first);
        await rests(tab);
      }
    });
  }
}
