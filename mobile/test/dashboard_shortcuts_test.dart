import 'package:emsi_chatbot/theme/app_theme.dart';
import 'package:emsi_chatbot/widgets/emsi_brand.dart';
import 'package:emsi_chatbot/widgets/personal_dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('greeting uses display name, safe email handle or neutral fallback', () {
    expect(emsiGreeting(displayName: '  Amine  ', email: 'test@example.test'), 'Bonjour, Amine');
    expect(emsiGreeting(email: 'salma.test@example.test'), 'Bonjour, Salma');
    expect(emsiGreeting(displayName: '<script>', email: '123@example.test'), 'Bonjour !');
    expect(emsiGreeting(), 'Bonjour !');
  });

  testWidgets('dashboard shortcuts dispatch existing actions in dark theme', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <String>[];
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: Scaffold(body: PersonalDashboard(
      email: null, stats: null, recentConversations: const [], isLoading: false,
      onNewConversation: () => calls.add('Assistant IA'), onOpenConversation: (_) {},
      onHistory: () {}, onRetry: () {}, onVoiceAvatar: () => calls.add('Assistant vocal'),
      onCamera: () => calls.add('Caméra'), onCampusMap: () => calls.add('Carte des campus'),
      onConnectivity: () => calls.add('Bluetooth BLE'), onNfc: () => calls.add('NFC'),
    ))));
    final dashboard = tester.widget<ListView>(find.descendant(of: find.byType(PersonalDashboard), matching: find.byType(ListView)));
    final children = dashboard.childrenDelegate as SliverChildListDelegate;
    final shortcutIndex = children.children.indexWhere((widget) => widget is Text && widget.data == 'Accès rapide');
    final historyIndex = children.children.indexWhere((widget) => widget is LayoutBuilder && children.children.indexOf(widget) > shortcutIndex + 2);
    expect(shortcutIndex, greaterThanOrEqualTo(0));
    expect(historyIndex, greaterThan(shortcutIndex));
    final dashboardScroll = find.descendant(
      of: find.byType(PersonalDashboard),
      matching: find.byType(Scrollable),
    );
    for (final label in ['Assistant IA', 'Assistant vocal', 'Caméra', 'Carte des campus', 'Bluetooth BLE', 'NFC']) {
      final shortcut = find.byKey(ValueKey('dashboard-shortcut-$label'));
      await tester.scrollUntilVisible(shortcut, 180, scrollable: dashboardScroll);
      await tester.ensureVisible(shortcut);
      await tester.pumpAndSettle();
      expect(shortcut.hitTestable(), findsOneWidget);
      await tester.tap(shortcut.hitTestable());
      await tester.pumpAndSettle();
      expect(calls.last, label);
    }
    expect(tester.takeException(), isNull);
  });
}
