import 'package:emsi_chatbot/models/chat_models.dart';
import 'package:emsi_chatbot/screens/voice_avatar_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('avatar exposes real states and editable explicit submission', (tester) async {
    final controller = TextEditingController();
    var sent = 0;
    var stopped = 0;
    var microphones = 0;
    Future<void> show(VoiceAvatarPhase phase, {bool supported = true}) async {
      await tester.pumpWidget(MaterialApp(home: VoiceAvatarScreen(
        phase: phase,
        controller: controller,
        messages: const [],
        voiceSupported: supported,
        onMicrophone: () => microphones++,
        onStop: () => stopped++,
        onSend: () => sent++,
        onRead: (_) {},
        onClose: () {},
      )));
    }

    await show(VoiceAvatarPhase.idle);
    expect(find.text('Prêt à vous écouter'), findsOneWidget);
    await tester.tap(find.text('Dicter'));
    expect(microphones, 1);
    await show(VoiceAvatarPhase.listening);
    await tester.enterText(find.byType(TextField), 'Question corrigée');
    expect(stopped, 1);
    expect(sent, 0);
    await tester.pump();
    await tester.tap(find.text('Envoyer'));
    expect(sent, 1);
    await show(VoiceAvatarPhase.thinking);
    expect(find.text('Recherche documentaire en cours'), findsOneWidget);
    expect(tester.widget<VoiceRobotMascot>(find.byType(VoiceRobotMascot)).phase, VoiceAvatarPhase.thinking);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Envoyer')).onPressed, isNull);
    await show(VoiceAvatarPhase.speaking);
    expect(find.text('Lecture en cours'), findsOneWidget);
    await tester.tap(find.text('Arrêter audio'));
    expect(stopped, 2);
    await show(VoiceAvatarPhase.error, supported: false);
    expect(find.text('Une erreur est survenue'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Dicter')).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('avatar renders existing assistant response and citations', (tester) async {
    final controller = TextEditingController();
    final answer = ChatMessage(text: 'Réponse documentaire', isUser: false,
      sources: const [ChatSource(name: 'Brochure EMSI', page: '9')]);
    await tester.pumpWidget(MaterialApp(home: VoiceAvatarScreen(
      phase: VoiceAvatarPhase.idle, controller: controller, messages: [answer],
      voiceSupported: false, onMicrophone: () {}, onStop: () {}, onSend: () {},
      onRead: (_) {}, onClose: () {},
    )));
    final avatarList = find.descendant(
      of: find.byType(VoiceAvatarScreen),
      matching: find.byType(ListView),
    );
    final conversationScroll = find.descendant(
      of: avatarList,
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      find.text('Réponse documentaire'),
      150,
      scrollable: conversationScroll,
    );
    expect(find.text('Réponse documentaire'), findsOneWidget);
    expect(find.byType(VoiceRobotMascot).hitTestable(), findsOneWidget);
    expect(find.text('Brochure EMSI · page 9'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
