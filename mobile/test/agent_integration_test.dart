import 'dart:convert';

import 'package:emsi_chatbot/main.dart';
import 'package:emsi_chatbot/widgets/approval_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/fake_conversation_repository.dart';

void main() {
  testWidgets(
    'agent mode sends authenticated request and displays actual tools',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['mode'], 'agentic');
        expect(body.containsKey('history'), isFalse);
        expect(request.headers['authorization'], 'Bearer test-token');
        return http.Response(
          jsonEncode({
            'answer': 'Genie Civil',
            'sources': [
              {'source': 'Brochure-EMSI.pdf', 'page': 9},
            ],
            'images': [],
            'agent': {
              'status': 'ok',
              'iterations': 1,
              'tool_calls': 1,
              'errors': [],
              'actions': [
                {
                  'tool': 'search_documents',
                  'status': 'ok',
                  'documents': 1,
                  'images': 0,
                  'reasoning': 'private reasoning must never render',
                },
              ],
            },
          }),
          200,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            client: client,
            conversationRepository: FakeConversationRepository(),
            accessTokenProvider: () => 'test-token',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('dashboard-new-conversation')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agentique'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Quels programmes ?');
      await tester.tap(find.byTooltip('Envoyer'));
      await tester.pumpAndSettle();
      expect(find.text('Genie Civil'), findsOneWidget);
      expect(find.text('Activité des outils (1)'), findsOneWidget);
      await tester.tap(find.text('Activité des outils (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Recherche documentaire'), findsOneWidget);
      expect(find.textContaining('private reasoning'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('agent requests require a conversation and map 429', () async {
    final api = ChatApiService(
      client: MockClient((_) async => http.Response('', 429)),
    );
    await expectLater(
      api.sendQuestion(
        question: 'Question',
        history: [],
        includeImages: false,
        agentic: true,
      ),
      throwsA(isA<ChatRequestException>()),
    );
    await expectLater(
      api.sendQuestion(
        question: 'Question',
        history: [],
        includeImages: false,
        agentic: true,
        conversationId: 'conversation',
        requestId: 'request',
        accessToken: 'token',
      ),
      throwsA(
        isA<ChatRequestException>().having((e) => e.statusCode, 'status', 429),
      ),
    );
  });

  test(
    'disabled pilot reports classical fallback without retrying automatically',
    () async {
      var requests = 0;
      final api = ChatApiService(
        client: MockClient((_) async {
          requests++;
          return http.Response(
            jsonEncode({
              'detail': {'code': 'agentic_disabled'},
            }),
            503,
          );
        }),
      );
      await expectLater(
        api.sendQuestion(
          question: 'Question',
          history: [],
          includeImages: false,
          agentic: true,
          conversationId: 'conversation',
          requestId: 'request',
          accessToken: 'token',
        ),
        throwsA(
          isA<ChatRequestException>().having(
            (e) => e.message,
            'message',
            contains('mode classique'),
          ),
        ),
      );
      expect(requests, 1);
    },
  );

  testWidgets(
    'approval requires explicit decision and renders server outcome',
    (tester) async {
      final deadline = DateTime.now().add(const Duration(minutes: 5));
      ApprovalReview review(String status, bool simulated) => ApprovalReview(
        id: 'approval',
        conversationId: 'conversation',
        requestId: 'request',
        description: 'Exact simulated action',
        status: status,
        expiresAt: deadline,
        simulated: simulated,
      );
      var decisions = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ApprovalDialog(
              propose: () async => review('pending', false),
              decide: (proposed, approve) async {
                expect(proposed.description, 'Exact simulated action');
                expect(approve, isFalse);
                decisions++;
                return review('rejected', false);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(decisions, 0);
      expect(find.text('Exact simulated action'), findsOneWidget);
      await tester.tap(find.text('Refuser'));
      await tester.pumpAndSettle();
      expect(decisions, 1);
      expect(find.text('Refusée'), findsOneWidget);
      expect(find.text('Approuver'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('expired approval cannot execute', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ApprovalDialog(
            propose: () async => ApprovalReview(
              id: 'a',
              conversationId: 'c',
              requestId: 'r',
              description: 'Expired action',
              status: 'pending',
              expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
              simulated: false,
            ),
            decide: (_, _) async =>
                throw StateError('Never execute expired approval'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approbation expirée'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Approuver'))
          .onPressed,
      isNull,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
