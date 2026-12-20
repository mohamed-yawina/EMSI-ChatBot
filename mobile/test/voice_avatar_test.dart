import 'package:emsi_chatbot/models/chat_models.dart';
import 'package:emsi_chatbot/screens/voice_avatar_screen.dart';
import 'package:emsi_chatbot/widgets/chat_message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('source references wrap within narrow constraints', (tester) async {
    const citation = 'Brochure EMSI — présentation des programmes · page 123';
    await tester.pumpWidget(const MaterialApp(home: Center(child: SizedBox(
      width: 110,
      child: SourceReferences(sources: [ChatSource(name: 'Brochure EMSI — présentation des programmes', page: '123')]),
    ))));
    expect(find.text(citation), findsOneWidget);
    expect(tester.getSize(find.text(citation)).width, lessThanOrEqualTo(110));
    expect(tester.takeException(), isNull);
  });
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
    expect(tester.widget<HumanAvatarPortrait>(find.byType(HumanAvatarPortrait)).phase, VoiceAvatarPhase.thinking);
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
    expect(find.byType(HumanAvatarPortrait).hitTestable(), findsOneWidget);
    expect(find.text('Brochure EMSI · page 9'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('fullscreen retains the portrait and voice controls, then restores citations', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = TextEditingController(text: 'Question en cours');
    final answer = ChatMessage(text: 'Réponse documentaire', isUser: false,
      sources: const [ChatSource(name: 'Brochure EMSI', page: '9')]);
    var stops = 0;
    var closes = 0;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: VoiceAvatarScreen(
        phase: VoiceAvatarPhase.speaking, controller: controller, messages: [answer],
        voiceSupported: true, speaking: answer, onMicrophone: () {}, onStop: () => stops++,
        onSend: () {}, onRead: (_) {}, onClose: () => closes++,
      ),
    ));
    await tester.pumpAndSettle();
    final portrait = find.byType(HumanAvatarPortrait);
    final portraitState = tester.state(portrait);
    final initialHeight = tester.getSize(portrait).height;
    await tester.tap(find.byKey(const ValueKey('avatar-fullscreen')));
    await tester.pumpAndSettle();
    expect(tester.state(portrait), same(portraitState));
    expect(tester.getSize(portrait).height, greaterThan(initialHeight));
    expect(tester.widget<HumanAvatarPortrait>(portrait).reliefDepth, isTrue);
    await tester.tap(find.byKey(const ValueKey('avatar-relief-mode')));
    await tester.pumpAndSettle();
    expect(tester.widget<HumanAvatarPortrait>(portrait).reliefDepth, isFalse);
    expect(tester.widget<HumanAvatarPortrait>(portrait).advancedDepth, isTrue);
    expect(tester.state(portrait), same(portraitState));
    expect(find.byKey(const ValueKey('avatar-conversation-scroll')), findsNothing);
    expect(find.text('Lecture en cours'), findsOneWidget);
    expect(controller.text, 'Question en cours');
    final stop = find.text('Arrêter audio');
    await tester.ensureVisible(stop);
    await tester.tap(stop);
    expect(stops, 1);
    await tester.tap(find.byKey(const ValueKey('avatar-depth-mode')));
    await tester.pumpAndSettle();
    expect(tester.widget<HumanAvatarPortrait>(portrait).advancedDepth, isFalse);
    expect(tester.state(portrait), same(portraitState));
    await tester.tap(find.byTooltip('Quitter le plein écran'));
    await tester.pumpAndSettle();
    expect(tester.state(portrait), same(portraitState));
    expect(find.byKey(const ValueKey('avatar-conversation-scroll')), findsOneWidget);
    expect(find.text('Brochure EMSI · page 9'), findsOneWidget);
    expect(closes, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
    controller.dispose();
  });

  testWidgets('mobile transcript scroll keeps the portrait and voice controls visible', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = TextEditingController();
    await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!), home: VoiceAvatarScreen(
      phase: VoiceAvatarPhase.idle, controller: controller,
      messages: List.generate(12, (index) => ChatMessage(text: 'Message $index', isUser: false)),
      voiceSupported: true, onMicrophone: () {}, onStop: () {}, onSend: () {}, onRead: (_) {}, onClose: () {},
      onAutoSpeakChanged: (_) {}, onContinuousChanged: (_) {},
    )));
    await tester.pumpAndSettle();
    final portrait = find.byType(HumanAvatarPortrait);
    final microphone = find.text('Dicter');
    final initialPortrait = tester.getRect(portrait);
    final initialMicrophone = tester.getRect(microphone);
    final transcript = find.descendant(of: find.byKey(const ValueKey('avatar-conversation-scroll')), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(find.text('Message 0'), 150, scrollable: transcript);
    await tester.pumpAndSettle();
    expect(find.text('Message 0'), findsOneWidget);
    expect(tester.getRect(portrait), initialPortrait);
    expect(tester.getRect(microphone), initialMicrophone);
    expect(microphone.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
}
