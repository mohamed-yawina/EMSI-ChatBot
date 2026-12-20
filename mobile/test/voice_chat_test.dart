import 'dart:async';
import 'dart:convert';

import 'package:emsi_chatbot/main.dart';
import 'package:emsi_chatbot/services/voice_service.dart';
import 'package:emsi_chatbot/services/image_selection_service.dart';
import 'package:emsi_chatbot/screens/voice_avatar_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_conversation_repository.dart';

class FakeVoice implements ChatVoiceService {
  FakeVoice({this.supported = true});
  @override
  final bool supported;
  ValueChanged<String>? emit;
  ValueChanged<String>? error;
  VoidCallback? done;
  int cancels = 0;
  int listenCalls = 0;
  bool recording = false;
  bool overlapped = false;
  final spoken = <String>[];
  Completer<VoicePlaybackResult>? playback;
  VoicePlaybackResult? nextPlaybackResult;
  VoidCallback? playbackStarted;
  ValueChanged<VoicePlaybackCue>? playbackCue;
  @override
  Future<void> listen({
    required ValueChanged<String> onText,
    required VoidCallback onDone,
    required ValueChanged<String> onError,
    VoidCallback? onStarted,
  }) async {
    listenCalls++;
    if (playback != null && !playback!.isCompleted) overlapped = true;
    recording = true;
    emit = onText;
    done = () { recording = false; onDone(); };
    error = onError;
    onStarted?.call();
  }

  @override
  Future<void> cancel() async {
    cancels++;
    recording = false;
  }

  @override
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted, ValueChanged<VoicePlaybackCue>? onCue}) async {
    if (recording) overlapped = true;
    spoken.add(text);
    final immediate = nextPlaybackResult;
    nextPlaybackResult = null;
    if (immediate != null) return immediate;
    playback = Completer<VoicePlaybackResult>();
    playbackStarted = onStarted;
    playbackCue = onCue;
    onStarted?.call();
    return playback!.future;
  }

  @override
  Future<void> stopSpeaking() async {
    if (playback case final pending? when !pending.isCompleted) {
      pending.complete(VoicePlaybackResult.cancelled);
    }
  }
}

Future<void> openChat(
  WidgetTester tester,
  FakeVoice voice,
  http.Client client, {
  ChatImagePicker? imagePicker,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: ChatScreen(
        client: client,
        conversationRepository: FakeConversationRepository(),
        accessTokenProvider: () => 'test-token',
        voiceService: voice,
        imagePicker: imagePicker,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('dashboard-new-conversation')));
  await tester.pumpAndSettle();
}

class VoiceTestGallery implements ChatImagePicker {
  @override
  Future<SelectedChatImage?> pickImage() async => SelectedChatImage(
    bytes: base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/h00AAAAASUVORK5CYII='), mimeType: 'image/png', fileName: 'draft.png');
}

Future<void> submitAvatarText(WidgetTester tester, String text) async {
  final avatar = find.byType(VoiceAvatarScreen);
  expect(avatar, findsOneWidget);
  final field = find.descendant(of: avatar, matching: find.byType(TextField));
  await tester.enterText(field, text);
  // enterText updates the controller but does not pump its listening builder.
  await tester.pumpAndSettle();
  final send = find.ancestor(
    of: find.descendant(of: avatar, matching: find.text('Envoyer')),
    matching: find.byWidgetPredicate((widget) => widget is FilledButton),
  );
  await tester.ensureVisible(send);
  await tester.pumpAndSettle();
  expect(send.hitTestable(), findsOneWidget);
  expect(tester.widget<FilledButton>(send).onPressed, isNotNull);
  await tester.tap(send);
}

void main() {
  test('French voice selection prefers France and accepts regional locales', () {
    expect(preferredFrenchVoice(['en-US', 'fr_CA', 'FR_fr'], (voice) => voice), 'FR_fr');
    expect(preferredFrenchVoice(['en-US', 'fr-MA'], (voice) => voice), 'fr-MA');
    expect(preferredFrenchVoice(['fraud', 'en-US'], (voice) => voice), isNull);
  });

  test('delayed browser inventory is refreshed and cancellation stops discovery', () async {
    var attempts = 0;
    final voice = await waitForFrenchVoice<String>(
      () => attempts == 2 ? 'fr-CA' : null,
      wait: () async { attempts++; },
      cancelled: () => false,
    );
    expect(voice, 'fr-CA');
    expect(attempts, 2);
    attempts = 0;
    expect(await waitForFrenchVoice<String>(
      () => throw StateError('Discovery after cancellation'),
      wait: () async { attempts++; },
      cancelled: () => attempts > 0,
    ), isNull);
    expect(attempts, 1);
  });

  testWidgets('blocked autoplay offers manual retry and clears the old error', (tester) async {
    final voice = FakeVoice()..nextPlaybackResult = VoicePlaybackResult.blocked;
    await openChat(tester, voice, MockClient((_) async => http.Response(
      jsonEncode({'answer': 'Réponse', 'sources': [], 'images': []}), 200,
      headers: {'content-type': 'application/json'},
    )));
    await tester.tap(find.byKey(const ValueKey('navigation-assistant vocal')));
    await tester.pumpAndSettle();
    await submitAvatarText(tester, 'Question');
    await tester.pumpAndSettle();
    final avatar = find.byType(VoiceAvatarScreen);
    expect(tester.widget<VoiceAvatarScreen>(avatar).phase, VoiceAvatarPhase.error);
    expect(tester.widget<VoiceAvatarScreen>(avatar).error, contains('Lecture automatique bloquée'));
    final retry = find.text('Lire la réponse maintenant');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(voice.spoken, ['Réponse', 'Réponse']);
    expect(tester.widget<VoiceAvatarScreen>(avatar).error, isNull);
    expect(tester.widget<VoiceAvatarScreen>(avatar).phase, VoiceAvatarPhase.speaking);
    voice.playback!.complete(VoicePlaybackResult.completed);
    await tester.pumpAndSettle();
    expect(tester.widget<VoiceAvatarScreen>(avatar).phase, VoiceAvatarPhase.idle);
    expect(voice.overlapped, isFalse);
  });

  testWidgets('cancelled automatic playback does not report failure or restart microphone', (tester) async {
    final voice = FakeVoice();
    await openChat(tester, voice, MockClient((_) async => http.Response(
      jsonEncode({'answer': 'Réponse', 'sources': [], 'images': []}), 200,
      headers: {'content-type': 'application/json'},
    )));
    await tester.tap(find.byKey(const ValueKey('navigation-assistant vocal')));
    await tester.pumpAndSettle();
    final continuous = find.text('Conversation continue');
    await tester.ensureVisible(continuous);
    await tester.tap(continuous);
    await tester.pumpAndSettle();
    voice.emit!('Question');
    voice.done!();
    await tester.pumpAndSettle();
    expect(voice.spoken, ['Réponse']);
    final boundary = VoicePlaybackCue.word(characters: 7);
    voice.playbackCue?.call(boundary);
    await tester.pump();
    expect(tester.widget<VoiceAvatarScreen>(find.byType(VoiceAvatarScreen)).speechCue, same(boundary));
    voice.playbackCue?.call(const VoicePlaybackCue.paused());
    await tester.pump();
    expect(find.text('Lecture en pause'), findsOneWidget);
    voice.playbackCue?.call(const VoicePlaybackCue.resumed());
    await tester.pump();
    expect(find.text('Lecture en cours'), findsOneWidget);
    voice.playback!.complete(VoicePlaybackResult.cancelled);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    voice.playbackStarted?.call(); // Late callback from the cancelled attempt.
    voice.playbackCue?.call(const VoicePlaybackCue.word(characters: 4));
    await tester.pump();
    final avatar = tester.widget<VoiceAvatarScreen>(find.byType(VoiceAvatarScreen));
    expect(avatar.error, isNull);
    expect(avatar.phase, VoiceAvatarPhase.idle);
    expect(avatar.speechCue, isNull);
    expect(voice.listenCalls, 1);
    expect(voice.overlapped, isFalse);
  });

  testWidgets('continuous avatar sends a text turn, speaks its answer, then listens after completion', (tester) async {
    final voice = FakeVoice();
    final requests = <http.Request>[];
    await openChat(tester, voice, MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'answer': 'Réponse vérifiée', 'sources': [{'source':'Brochure EMSI', 'page':9}], 'images': []}), 200, headers: {'content-type': 'application/json'});
    }));
    await tester.tap(find.byKey(const ValueKey('navigation-assistant vocal')));
    await tester.pumpAndSettle();
    expect(voice.spoken, isEmpty);
    final continuous = find.text('Conversation continue');
    await tester.ensureVisible(continuous);
    await tester.tap(continuous);
    await tester.pumpAndSettle();
    expect(voice.listenCalls, 1);
    voice.emit!('Les filières');
    voice.done!();
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    expect(requests.single.url.path, endsWith('/chat'));
    expect(jsonDecode(requests.single.body), containsPair('mode', 'agentic'));
    expect(jsonDecode(requests.single.body), containsPair('question', 'Les filières'));
    expect(voice.spoken, ['Réponse vérifiée']);
    expect(voice.listenCalls, 1);
    expect(voice.overlapped, isFalse);
    voice.playback!.complete(VoicePlaybackResult.completed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(voice.listenCalls, 2);
    await tester.ensureVisible(find.text('Arrêter audio'));
    await tester.tap(find.text('Arrêter audio'));
    await tester.pumpAndSettle();
    voice.emit!('late speech');
    voice.done!();
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    expect(voice.overlapped, isFalse);
  });

  testWidgets('pending image blocks avatar entry and later voice sends text only', (tester) async {
    final voice = FakeVoice();
    final requests = <http.Request>[];
    await openChat(tester, voice, MockClient((request) async {
      requests.add(request);
      return http.Response(jsonEncode({'answer': 'Réponse vocale', 'sources': [], 'images': []}), 200, headers: {'content-type': 'application/json'});
    }), imagePicker: VoiceTestGallery());
    await tester.tap(find.byKey(const ValueKey('attach-image-button')));
    await tester.pumpAndSettle();
    final suggestion = find.text('Quels sont les campus EMSI ?');
    await tester.ensureVisible(suggestion);
    await tester.tap(suggestion);
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(find.text('draft.png'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('navigation-assistant vocal')));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceAvatarScreen), findsNothing);
    expect(find.text('draft.png'), findsOneWidget);
    expect(requests, isEmpty);
    await tester.tap(find.byKey(const ValueKey('remove-selected-image')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('navigation-assistant vocal')));
    await tester.pumpAndSettle();
    await submitAvatarText(tester, 'Question sans image');
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    expect(requests.single.url.path, endsWith('/chat'));
    expect(jsonDecode(requests.single.body), containsPair('question', 'Question sans image'));
    expect(voice.spoken, ['Réponse vocale']);
    expect(voice.overlapped, isFalse);
    await tester.tap(find.text('Arrêter audio'));
    await tester.pumpAndSettle();
  });

  testWidgets('interrupting a pending RAG turn suppresses automatic playback without losing the answer', (tester) async {
    final voice = FakeVoice();
    final pending = Completer<http.Response>();
    var calls = 0;
    await openChat(tester, voice, MockClient((_) { calls++; return pending.future; }));
    await tester.tap(find.byKey(const ValueKey('navigation-assistant vocal')));
    await tester.pumpAndSettle();
    await submitAvatarText(tester, 'Question en attente');
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Recherche documentaire en cours'), findsOneWidget);
    await tester.tap(find.text('Arrêter audio'));
    await tester.pump();
    pending.complete(http.Response(jsonEncode({'answer': 'Réponse conservée', 'sources': [], 'images': []}), 200, headers: {'content-type': 'application/json'}));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(voice.spoken, isEmpty);
    final scrollable = find.descendant(of: find.byKey(const ValueKey('avatar-conversation-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Réponse conservée'), 150, scrollable: scrollable);
    await tester.ensureVisible(find.text('Réponse conservée'));
    await tester.pumpAndSettle();
    expect(find.text('Réponse conservée'), findsOneWidget);
  });
  testWidgets('leaving the chat cancels recognition and ignores late results', (
    tester,
  ) async {
    final voice = FakeVoice();
    await openChat(
      tester,
      voice,
      MockClient((_) async => http.Response('{}', 200)),
    );
    await tester.tap(find.byKey(const ValueKey('voice-microphone')));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(voice.cancels, greaterThan(0));
    voice.emit!('late result');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'dictation remains editable and explicitly submitted, playback can stop',
    (tester) async {
      final voice = FakeVoice();
      final requests = <String>[];
      await openChat(
        tester,
        voice,
        MockClient((request) async {
          requests.add((jsonDecode(request.body) as Map)['question'] as String);
          expect(request.headers['authorization'], 'Bearer test-token');
          return http.Response(
            jsonEncode({
              'answer': 'Réponse documentée',
              'sources': [],
              'images': [],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      await tester.tap(find.byKey(const ValueKey('voice-microphone')));
      await tester.pump();
      voice.emit!('Bonjour EMSI');
      await tester.pump();
      expect(find.text('Écoute en français…'), findsOneWidget);
      expect(requests, isEmpty);
      await tester.enterText(
        find.byType(TextField).last,
        'Bonjour EMSI corrigé',
      );
      await tester.pumpAndSettle();
      voice.emit!('stale speech');
      await tester.pump();
      expect(find.text('Bonjour EMSI corrigé'), findsOneWidget);
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pumpAndSettle();
      expect(requests, ['Bonjour EMSI corrigé']);
      await tester.tap(find.byTooltip('Lire la réponse'));
      await tester.pump();
      expect(voice.spoken, ['Réponse documentée']);
      await tester.tap(find.byTooltip('Arrêter la lecture'));
      await tester.pumpAndSettle();
      expect(voice.playback!.isCompleted, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unsupported platform leaves typed chat usable', (tester) async {
    final voice = FakeVoice(supported: false);
    await openChat(
      tester,
      voice,
      MockClient((_) async => http.Response('{}', 200)),
    );
    final mic = tester.widget<IconButton>(
      find.byKey(const ValueKey('voice-microphone')),
    );
    expect(mic.onPressed, isNull);
    expect(
      tester.widget<TextField>(find.byType(TextField).last).enabled,
      isTrue,
    );
  });

  testWidgets('recognition error stops listening and preserves transcription', (
    tester,
  ) async {
    final voice = FakeVoice();
    await openChat(
      tester,
      voice,
      MockClient((_) async => http.Response('{}', 200)),
    );
    await tester.tap(find.byKey(const ValueKey('voice-microphone')));
    await tester.pump();
    voice.emit!('Brouillon');
    voice.error!('Permission refusée');
    await tester.pumpAndSettle();
    expect(find.text('Brouillon'), findsOneWidget);
    expect(find.text('Permission refusée'), findsOneWidget);
    expect(find.text('Écoute en français…'), findsNothing);
  });
}
