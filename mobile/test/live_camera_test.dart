import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:emsi_chatbot/screens/live_camera_screen.dart';
import 'package:emsi_chatbot/services/image_selection_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const rear = CameraDescription(name: 'rear', lensDirection: CameraLensDirection.back, sensorOrientation: 90);
const front = CameraDescription(name: 'front', lensDirection: CameraLensDirection.front, sensorOrientation: 90);

class FakeLiveController extends CameraController {
  FakeLiveController(CameraDescription device) : super(device, ResolutionPreset.high, enableAudio: false);
  bool released = false;
  int captures = 0;

  @override
  Future<void> initialize() async {
    value = value.copyWith(isInitialized: true, previewSize: const Size(640, 480));
  }

  @override
  Widget buildPreview() => const ColoredBox(color: Colors.black);

  @override
  Future<XFile> takePicture() async {
    captures++;
    return XFile.fromData(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/h00AAAAASUVORK5CYII='), name: 'capture.png');
  }

  @override
  Future<void> dispose() async {
    released = true;
    await super.dispose();
  }
}

void main() {
  testWidgets('live preview switches, captures, retakes and only returns on confirmation', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controllers = <FakeLiveController>[];
    final results = <SelectedChatImage?>[];
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: TextButton(
      onPressed: () async => results.add(await Navigator.of(context).push<SelectedChatImage>(MaterialPageRoute(builder: (_) => LiveCameraScreen(
        isAuthorized: () => true,
        listCameras: () async => [front, rear],
        createController: (device) { final controller = FakeLiveController(device); controllers.add(controller); return controller; },
      )))), child: const Text('Caméra'),
    )))));
    await tester.tap(find.text('Caméra'));
    await tester.pumpAndSettle();
    expect(find.byType(CameraPreview), findsOneWidget);
    expect(controllers.single.description, rear);
    await tester.tap(find.text('Changer de caméra'));
    await tester.pumpAndSettle();
    expect(controllers.first.released, isTrue);
    expect(controllers.last.description, front);
    await tester.tap(find.text('Capturer'));
    await tester.pumpAndSettle();
    expect(controllers.last.released, isTrue);
    expect(find.byType(Image), findsOneWidget);
    expect(results, isEmpty);
    await tester.tap(find.text('Reprendre'));
    await tester.pumpAndSettle();
    expect(find.byType(CameraPreview), findsOneWidget);
    await tester.tap(find.text('Capturer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(results.single!.source, ChatImageSource.camera);
    expect(results.single!.mimeType, 'image/png');
    expect(controllers.every((controller) => controller.released), isTrue);
    await tester.tap(find.text('Caméra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Capturer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(results, hasLength(2));
    expect(results.last, isNull);
    expect(controllers.every((controller) => controller.released), isTrue);
  });

  testWidgets('permission denial is explicit and capture remains disabled', (tester) async {
    await tester.pumpWidget(MaterialApp(home: LiveCameraScreen(
      isAuthorized: () => true,
      listCameras: () async => throw CameraException('CameraAccessDenied', 'Denied'),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('refusé'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Capturer')).onPressed, isNull);
    expect(find.byType(CameraPreview), findsNothing);
  });

  testWidgets('backgrounding releases live controller and requires explicit restart', (tester) async {
    final controller = FakeLiveController(rear);
    await tester.pumpWidget(MaterialApp(home: LiveCameraScreen(
      isAuthorized: () => true, listCameras: () async => [rear], createController: (_) => controller,
    )));
    await tester.pumpAndSettle();
    expect(find.byType(CameraPreview), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(controller.released, isTrue);
    expect(find.byType(CameraPreview), findsNothing);
    expect(find.text('Ouvrir la caméra'), findsOneWidget);
  });

  testWidgets('authorization loss releases camera and returns no attachment', (tester) async {
    var authorized = true;
    final changes = StreamController<Object?>.broadcast();
    final controller = FakeLiveController(rear);
    final results = <SelectedChatImage?>[];
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: TextButton(
      onPressed: () async => results.add(await Navigator.of(context).push<SelectedChatImage>(MaterialPageRoute(builder: (_) => LiveCameraScreen(
        isAuthorized: () => authorized, sessionChanges: changes.stream,
        listCameras: () async => [rear], createController: (_) => controller,
      )))), child: const Text('Caméra'),
    )))));
    await tester.tap(find.text('Caméra'));
    await tester.pumpAndSettle();
    authorized = false;
    changes.add(null);
    await tester.pumpAndSettle();
    expect(controller.released, isTrue);
    expect(results, [null]);
    await changes.close();
  });
}
