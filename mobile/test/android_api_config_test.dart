import 'dart:io';

import 'package:emsi_chatbot/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android release forbids cleartext and delegates auth callbacks to app_links', () {
    final root = File('pubspec.yaml').existsSync() ? '' : 'mobile/';
    final manifest = File('${root}android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:usesCleartextTraffic="false"'));
    expect(manifest, isNot(contains('android:usesCleartextTraffic="true"')));
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:name="flutter_deeplinking_enabled" android:value="false"'));
    expect(manifest, contains('android:host="login-callback"'));
    final debugPolicy = File('${root}android/app/src/debug/res/xml/debug_network_security_config.xml').readAsStringSync();
    expect(debugPolicy, contains('<base-config cleartextTrafficPermitted="false"'));
    expect(debugPolicy, contains('>127.0.0.1</domain>'));
  });
  test('production endpoint requires HTTPS without user info, query or fragment', () {
    expect(ChatApiService.isHttpsBaseUrl('https://api.example.org'), isTrue);
    expect(ChatApiService.isHttpsBaseUrl('https://api.example.org/rag/'), isTrue);
    for (final value in ['', 'http://127.0.0.1:8000', 'http://api.example.org',
      'https://', 'https://name:password@api.example.org', 'https://api.example.org?token=x',
      'https://api.example.org/#fragment', 'file:///tmp/api']) {
      expect(ChatApiService.isHttpsBaseUrl(value), isFalse, reason: value);
    }
  });

  testWidgets('missing Android release configuration has an explicit blocking page', (tester) async {
    await tester.pumpWidget(const EmsiChatbotApp(apiConfigurationMissing: true));
    expect(find.text('Configuration API requise'), findsOneWidget);
    expect(find.text('Connexion'), findsNothing);
  });
}

