import 'dart:convert';

import 'package:emsi_chatbot/main.dart';
import 'package:emsi_chatbot/services/image_selection_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';

import 'support/fake_conversation_repository.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/h00AAAAASUVORK5CYII=',
);

class FakeNativePicker extends ImagePicker {
  XFile? result;
  ImageSource? chosen;
  double? width;
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    chosen = source;
    width = maxWidth;
    expect(requestFullMetadata, isFalse);
    return result;
  }
}

class FakeCamera implements ChatImagePicker {
  final calls = <ChatImageSource>[];
  final results = <Object?>[];
  @override
  Future<SelectedChatImage?> pickImage() => _pick(ChatImageSource.gallery);
  Future<SelectedChatImage?> capture(BuildContext context) => _pick(ChatImageSource.camera);
  Future<SelectedChatImage?> _pick(ChatImageSource source) async {
    calls.add(source);
    final result = results.removeAt(0);
    if (result is PlatformException) throw result;
    return result as SelectedChatImage?;
  }
}

SelectedChatImage photo(String name, ChatImageSource source) =>
    SelectedChatImage(
      bytes: Uint8List.fromList(png),
      mimeType: 'image/png',
      fileName: name,
      source: source,
    );

Future<void> openChat(
  WidgetTester tester,
  FakeCamera picker,
  http.Client client,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: ChatScreen(
        client: client,
        conversationRepository: FakeConversationRepository(),
        accessTokenProvider: () => 'test-token',
        imagePicker: picker,
        cameraCapture: picker.capture,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('dashboard-new-conversation')));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'gallery selects only gallery and both attachment sources enforce size and format',
    () async {
      final native = FakeNativePicker()
        ..result = XFile.fromData(png, name: 'photo.png');
      final picker = PlatformChatImagePicker(picker: native);
      final camera = await validateChatImage(native.result!, source: ChatImageSource.camera);
      expect(native.chosen, isNull);
      expect(camera.source, ChatImageSource.camera);
      expect(camera.mimeType, 'image/png');
      await picker.pickImage();
      expect(native.chosen, ImageSource.gallery);
      expect(native.width, isNull);
      native.result = XFile.fromData(
        Uint8List(maxChatImageBytes + 1),
        name: 'big.jpg',
      );
      await expectLater(picker.pickImage(), throwsFormatException);
      await expectLater(validateChatImage(native.result!, source: ChatImageSource.camera), throwsFormatException);
      native.result = XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'fake.png',
      );
      await expectLater(picker.pickImage(), throwsFormatException);
      await expectLater(validateChatImage(native.result!, source: ChatImageSource.camera), throwsFormatException);
      native.result = null;
      expect(await picker.pickImage(), isNull);
    },
  );

  for (final agentic in [false, true]) {
    testWidgets(
      'camera retake and cancellation preserve preview, ${agentic ? 'agentic' : 'classical'} upload',
      (tester) async {
        final picker = FakeCamera()
          ..results.addAll([
            photo('gallery.png', ChatImageSource.gallery),
            photo('camera.png', ChatImageSource.camera),
            null,
            PlatformException(code: 'camera_access_denied'),
            photo('retaken.png', ChatImageSource.camera),
          ]);
        final requests = <http.Request>[];
        await openChat(
          tester,
          picker,
          MockClient((request) async {
            requests.add(request);
            return http.Response(
              jsonEncode({
                'answer': 'Observation',
                'sources': [],
                'images': [],
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        if (agentic) {
          await tester.tap(find.text('Agentique'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const ValueKey('attach-image-button')));
        await tester.pumpAndSettle();
        expect(find.text('gallery.png'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('capture-image-button')));
        await tester.pumpAndSettle();
        expect(find.text('camera.png'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('retake-image-button')));
        await tester.pumpAndSettle();
        expect(find.text('camera.png'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('retake-image-button')));
        await tester.pumpAndSettle();
        expect(find.text('camera.png'), findsOneWidget);
        expect(find.textContaining('refusé'), findsWidgets);
        await tester.tap(find.byKey(const ValueKey('retake-image-button')));
        await tester.pumpAndSettle();
        expect(find.text('retaken.png'), findsOneWidget);
        expect(requests, isEmpty);
        await tester.enterText(find.byType(TextField).last, 'Décris la photo.');
        await tester.tap(find.byTooltip('Envoyer'));
        await tester.pumpAndSettle();
        expect(requests, hasLength(1));
        expect(requests.single.url.path, endsWith('/vision'));
        expect(requests.single.headers['authorization'], 'Bearer test-token');
        final body = utf8.decode(
          requests.single.bodyBytes,
          allowMalformed: true,
        );
        expect(body, contains('Décris la photo.'));
        expect(body, contains('filename="upload"'));
        expect(body.contains('name="mode"'), agentic);
        expect(picker.calls, [
          ChatImageSource.gallery,
          ChatImageSource.camera,
          ChatImageSource.camera,
          ChatImageSource.camera,
          ChatImageSource.camera,
        ]);
        expect(find.text('Observation'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
