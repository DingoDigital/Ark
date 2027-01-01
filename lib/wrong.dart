import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import 'ark.dart';
import 'jw/backup.dart';
import 'look.dart';
import 'reader/shelf.dart';
import 'vault/join.dart';
import 'vault/vault.dart';

/// What went wrong, for a person: never the computer's own words for it.
String plainly(Object e) => switch (e) {
      VaultError() || BackupError() || ShelfError() || JoinError() => '$e',
      FileSystemException(:final osError?) when const {28, 39, 112, 122}.contains(osError.errorCode) => 'There\'s no room left on this device.',
      FileSystemException(:final osError?) when const {5, 13, 32, 33}.contains(osError.errorCode) => 'Another program on this device is holding the file.',
      FileSystemException(:final osError?) when const {2, 3}.contains(osError.errorCode) => 'The file isn\'t there any more.',
      FileSystemException() => 'This device couldn\'t read or write the file.',
      IOException() || TimeoutException() => 'There\'s no connection right now.',
      PlatformException(:final message?) when message.contains(' ') && message.length < 160 && !RegExp(r'Exception|[a-z]\.[a-z]|0x|null').hasMatch(message) => message,
      OutOfMemoryError() => 'It\'s too large for this device.',
      _ => 'Something in Ark went wrong.',
    };

/// Over every page, for as long as something that was done isn't on the disk.
class Unsaved extends StatelessWidget {
  const Unsaved({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: ark.unsaved,
        builder: (context, why, _) {
          final look = Look.of(context);
          return IgnorePointer(child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
            child: why.isEmpty
                ? const SizedBox.shrink()
                : SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                        child: Semantics(
                          liveRegion: true,
                          child: Material(
                            color: look.ink,
                            elevation: 3,
                            borderRadius: BorderRadius.circular(18),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.error_outline_rounded, size: 20, color: look.page),
                                const SizedBox(width: 10),
                                Flexible(child: Text('Not saved yet. $why Leave Ark open: it keeps trying.', style: TextStyle(fontSize: 14, height: 1.3, color: look.page))),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ));
        },
      );
}
