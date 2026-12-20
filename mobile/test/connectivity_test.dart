import 'package:emsi_chatbot/screens/connectivity_screen.dart';
import 'package:emsi_chatbot/services/ndef_preview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('NDEF text and URI display as inert text', () {
    expect(ndefPreview([0x54], [2, 102, 114, 66, 111, 110], wellKnown: true), 'Bon');
    expect(ndefPreview([0x55], [4, ...'example.org'.codeUnits], wellKnown: true), 'https://example.org');
    expect(ndefPreview([0x54], [63, 1], wellKnown: true), 'Hex : 3f 01');
    expect(ndefPreview([0x55], [4, 65], wellKnown: false), 'Hex : 04 41');
  });

  testWidgets('unsupported platforms disable hardware scanning', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(const MaterialApp(home: ConnectivityScreen()));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Rechercher')).onPressed, isNull);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lire un tag')).onPressed, isNull);
      expect(find.text('Non pris en charge'), findsNWidgets(2));
      expect(find.text('Plateforme non compatible'), findsNWidgets(2));
      await tester.pumpWidget(const MaterialApp(home: ConnectivityScreen(nfcFirst: true)));
      expect(tester.getTopLeft(find.text('NFC / NDEF')).dy, lessThan(tester.getTopLeft(find.text('Bluetooth Low Energy')).dy));
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Lire un tag')).onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
