import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/relay.dart';
import 'package:ark/vault/sync.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

import '../jw/made_up.dart';
import '../try_ark.dart';

/// Against a real mailbox: `cd relay && npx wrangler dev --port 8799`, then
/// `ARK_RELAY=http://127.0.0.1:8799 flutter test test/vault/relay_test.dart`.
void main() {
  final host = Platform.environment['ARK_RELAY'];
  test('two devices through the mailbox, told at once, and a stranger kept out', () async {
    await HttpOverrides.runZoned(() async {
      final dir = Directory.systemTemp.createTempSync('ark'), secret = Secret.fresh();
      final phone = await Vault.open('${dir.path}/p', secret, device: 'p'), surface = await Vault.open('${dir.path}/s', secret, device: 's');
      final relay = await Relay.open(secret, host: host!);
      final told = relay.news().first;
      await Future<void>.delayed(const Duration(seconds: 1));
      await phone.write([for (var i = 0; i < 900; i++) (kind: 'note', id: '$i', fields: {'text': '$i ' * 300})]);
      expect((await Sync(phone, relay, secret).round()).sent, 900);
      await told.timeout(const Duration(seconds: 5));
      expect((await Sync(surface, relay, secret).round()).received, 900);
      expect(surface.records.digest, phone.records.digest);
      final q = await HttpClient().getUrl(Uri.parse('$host/v1/${'a' * 43}'));
      expect((await q.close()).statusCode, 401);
      relay.close();
      await phone.close();
      await surface.close();
      dir.deleteSync(recursive: true);
    });
  }, skip: host == null ? 'needs ARK_RELAY' : false);

  test('a second Ark joins by its key, gets everything, and they stay in step', () async {
    await HttpOverrides.runZoned(() async {
      final dir = Directory.systemTemp.createTempSync('ark');
      final a = Ark(folder: '${dir.path}/a', keys: TestKeys(), native: TestNative(), host: host), b = Ark(folder: '${dir.path}/b', keys: TestKeys(), native: TestNative(), host: host);
      Future<void> until(bool Function() done, String what) async {
        for (var i = 0; !done(); i++) {
          if (i > 100) fail('$what: ${a.syncState} / ${b.syncState}');
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }

      await a.start();
      await a.create();
      await a.take(await Ark.look(madeUp()), ours: true);
      await a.setSync(true);
      await b.start();
      expect(await b.useKey(a.recoveryKey.toLowerCase()), isNull);
      await until(() => b.study.notes.length == 4 && b.records.digest == a.records.digest, 'joining');
      expect(b.study.bookmarks.single.title, 'Romans 12');
      expect(b.nameOf(b.primary!), a.deviceName);
      await Future<void>.delayed(const Duration(seconds: 1)); // both listening
      await b.saveNote(null, id: Ark.newId(), title: 'From the second', text: '', tags: {});
      await until(() => a.study.notes.length == 5, 'a note crossing by itself');
      await a.close();
      await b.close();
      dir.deleteSync(recursive: true);
    });
  }, skip: host == null ? 'needs ARK_RELAY' : false);
}
