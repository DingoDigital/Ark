import 'dart:io';

import 'package:ark/vault/keys.dart';
import 'package:ark/vault/relay.dart';
import 'package:ark/vault/sync.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
