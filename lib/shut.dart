import 'package:flutter/material.dart';

import 'ark.dart';
import 'look.dart';
import 'writing.dart' show folderName;
import 'parts.dart';
import 'welcome.dart' show confirmOwner;

/// Opens the locked folder that [section] is in, if it's closed. Whether it's open now.
Future<bool> openShut(BuildContext context, Ark ark, String section) async {
  final f = ark.shutOver(section);
  if (f == null) return true;
  if (await confirmOwner('Open ${folderName(f)}')) {
    ark.openFolder(f);
    return true;
  }
  if (context.mounted) say(context, '${folderName(f)} stays closed. It opens with this device\'s fingerprint, face or PIN.');
  return false;
}

/// Over a study whose folder closed meanwhile. What's under it stays as it is,
/// with what was typed, but can't be seen, heard or typed in.
class Shut extends StatelessWidget {
  const Shut({super.key, required this.ark, required this.section, required this.child, this.small = false, this.onDone});
  final Ark ark;

  /// Where it is now.
  final String Function() section;
  final Widget child;
  final bool small;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, child) {
          final f = ark.shutOver(section()), look = Look.of(context);
          final said = f == null
              ? null
              : Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.lock_rounded, size: 40, color: look.accent),
                    const SizedBox(height: 14),
                    Text('${folderName(f)} is locked', textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: look.ink)),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => openShut(context, ark, f), child: const Text('Open')),
                  ]),
                );
          return Stack(fit: small ? StackFit.loose : StackFit.expand, children: [
            Offstage(offstage: f != null, child: TickerMode(enabled: f == null, child: ExcludeFocus(excluding: f != null, child: child!))),
            if (said != null)
              small
                  ? Panel(child: Center(heightFactor: 1, child: said))
                  : Scaffold(
                      appBar: AppBar(leading: onDone == null ? null : IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: onDone)),
                      body: Center(child: SingleChildScrollView(child: said)),
                    ),
          ]);
        },
        child: child,
      );
}
