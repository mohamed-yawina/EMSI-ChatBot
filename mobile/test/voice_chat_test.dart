import 'dart:async';
import 'dart:convert';

import 'package:emsi_chatbot/main.dart';
import 'package:emsi_chatbot/services/voice_service.dart';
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
  final spoken = <String>[];
  Completer<void>? playback;
  @override
  Future<void> listen({
    required ValueChanged<String> onText,
    required VoidCallback onDone,
    required ValueChanged<String> onError,
  }) async {
    emit = onText;
    done = onDone;
    error = onError;
  }

  @override
  Future<void> cancel() async {
    cancels++;
  }

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
    playback = Completer<void>();
    await playback!.future;
  }

  @override
  Future<void> stopSpeaking() async {
    if (playback case final pending? when !pending.isCompleted) {
      pending.complete();
    }
  }
}

Future<void> openChat(
  WidgetTester tester,
  FakeVoice voice,
  http.Client client,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: ChatScreen(
        client: client,
        conversationRepository: FakeConversationRepository(),
        accessTokenProvider: () => 'test-token',
        voiceService: voice,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('dashboard-new-conversation')));
  await tester.pumpAndSettle();
}

void main() {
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
