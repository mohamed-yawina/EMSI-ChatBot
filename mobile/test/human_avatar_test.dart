import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:emsi_chatbot/screens/voice_avatar_screen.dart';
import 'package:emsi_chatbot/widgets/avatar_relief.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('procedural relief pins edges and keeps triangles bounded and unfolded', () {
    final uv = AvatarReliefGeometry.uv;
    final indices = AvatarReliefGeometry.indices;
    expect(AvatarReliefGeometry.depthAt(const Offset(0.5, 0.32)), greaterThan(AvatarReliefGeometry.depthAt(const Offset(0.1, 0.32))));
    final neutral = AvatarReliefGeometry(pointer: Offset.zero, breath: 0);
    expect(neutral.positions, orderedEquals(uv));
    for (final pointer in const [Offset(-1, -1), Offset(1, 1), Offset(1, -1), Offset(-1, 1), Offset(3, -3)]) {
      for (final breath in [-1.0, 1.0]) {
        final mesh = AvatarReliefGeometry(pointer: pointer, breath: breath);
        for (var i = 0; i < uv.length; i++) {
          final point = uv[i];
          expect((mesh.positions[i] - point).distance, lessThan(0.015));
          expect(mesh.colors[i].a, 1);
          if (point.dx == 0 || point.dx == 1 || point.dy == 0 || point.dy == 1) {
            expect(mesh.positions[i], point);
          }
        }
        for (var i = 0; i < indices.length; i += 3) {
          final a = mesh.positions[indices[i]];
          final ab = mesh.positions[indices[i + 1]] - a;
          final ac = mesh.positions[indices[i + 2]] - a;
          expect(ab.dx * ac.dy - ab.dy * ac.dx, greaterThan(0));
        }
      }
    }
  });

  test('the eight registered portraits are equally sized RGBA PNGs', () {
    final root = File('pubspec.yaml').existsSync() ? '' : 'mobile/';
    final manifest = File('${root}pubspec.yaml').readAsStringSync();
    expect(HumanAvatarFrame.values, hasLength(8));
    for (final frame in HumanAvatarFrame.values) {
      expect(manifest, contains('- ${frame.asset}'));
      final bytes = File('$root${frame.asset}').readAsBytesSync();
      expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
      final header = ByteData.sublistView(bytes);
      expect(header.getUint32(16), 1199);
      expect(header.getUint32(20), 1312);
      expect(bytes[25], 6); // PNG truecolor with alpha.
    }
    expect(manifest, isNot(contains('assets/avatar/Maquette.webp')));
  });

  test('frame selection follows only the current voice phase and reduced motion', () {
    HumanAvatarFrame frame(VoiceAvatarPhase phase, double time, {bool reduced = false}) => humanAvatarFrame(phase, time, reducedMotion: reduced);
    expect(frame(VoiceAvatarPhase.idle, 0), HumanAvatarFrame.idle);
    expect(frame(VoiceAvatarPhase.idle, 0.85), HumanAvatarFrame.blinking);
    expect(frame(VoiceAvatarPhase.idle, 0.85, reduced: true), HumanAvatarFrame.idle);
    expect(frame(VoiceAvatarPhase.listening, 0.5), HumanAvatarFrame.listening);
    expect(frame(VoiceAvatarPhase.thinking, 0.5), HumanAvatarFrame.thinking);
    expect(frame(VoiceAvatarPhase.error, 0.5), HumanAvatarFrame.error);
    expect([0.0, 0.045, 0.09, 0.135].map((time) => frame(VoiceAvatarPhase.speaking, time)), [HumanAvatarFrame.speakingClosed, HumanAvatarFrame.speakingHalf, HumanAvatarFrame.speakingOpen, HumanAvatarFrame.speakingHalf]);
    expect(frame(VoiceAvatarPhase.speaking, 0.09, reduced: true), HumanAvatarFrame.speakingClosed);
  });

  test('advanced speech uses irregular holds and brief whole-portrait blends', () {
    final start = humanAvatarSpeechPose(0);
    expect(start.current, HumanAvatarFrame.speakingClosed);
    final opening = humanAvatarSpeechPose(0.035);
    expect(opening.previous, HumanAvatarFrame.speakingClosed);
    expect(opening.current, HumanAvatarFrame.speakingHalf);
    expect(opening.blend, allOf(greaterThan(0), lessThan(1)));
    expect(humanAvatarSpeechPose(0.09).current, HumanAvatarFrame.speakingOpen);
    expect(humanAvatarSpeechPose(0.155).current, HumanAvatarFrame.speakingClosed);
    expect(humanAvatarSpeechPose(0.165).blend, 1);
    expect(humanAvatarSpeechPose(1).current, HumanAvatarFrame.speakingClosed);
  });

  testWidgets('preloaded portraits cycle without layout shifts and honor reduced motion', (tester) async {
    final root = File('pubspec.yaml').existsSync() ? '' : 'mobile/';
    final provider = MemoryImage(File('$root${HumanAvatarFrame.idle.asset}').readAsBytesSync());
    late ImageStream stream;
    late ImageStreamListener listener;
    final decodedSize = await tester.runAsync(() async {
      final loaded = Completer<Size>();
      stream = provider.resolve(ImageConfiguration.empty);
      listener = ImageStreamListener((info, _) {
        final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
        info.dispose();
        if (!loaded.isCompleted) loaded.complete(size);
      }, onError: (error, stack) { if (!loaded.isCompleted) loaded.completeError(error, stack); });
      stream.addListener(listener);
      addTearDown(() => stream.removeListener(listener));
      return loaded.future.timeout(const Duration(seconds: 10));
    });
    expect(decodedSize, const Size(1199, 1312), reason: 'The registered portrait must decode before exercising frame transitions.');
    Future<void> show(VoiceAvatarPhase phase, {bool reduced = false, bool advanced = true, bool relief = false}) async {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: reduced), child: Center(child: SizedBox(
        width: 270, height: 300, child: HumanAvatarPortrait(phase: phase, imageProvider: (_) => provider, advancedDepth: advanced, reliefDepth: relief),
      )))));
      await tester.pump();
    }

    await show(VoiceAvatarPhase.speaking);
    expect(find.byType(RawImage), findsOneWidget, reason: 'All eight frames should resolve from the preloaded image before animation assertions.');
    final current = find.byKey(const ValueKey('human-avatar-frame'));
    final previous = find.byKey(const ValueKey('human-avatar-previous-frame'));
    final viewport = find.byKey(const ValueKey('human-avatar-viewport'));
    final depth = find.byKey(const ValueKey('human-avatar-depth'));
    final farDepth = find.byKey(const ValueKey('avatar-far-depth'));
    final nearDepth = find.byKey(const ValueKey('avatar-near-depth'));
    expect(farDepth, findsOneWidget);
    expect(nearDepth, findsOneWidget);
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.speakingClosed.asset);
    final bounds = tester.getRect(viewport);
    final frameSize = tester.getSize(current);
    final initialTransform = tester.widget<Transform>(depth).transform.storage.toList();
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.speakingHalf.asset);
    expect(tester.getRect(viewport), bounds);
    expect(tester.getSize(current), frameSize);
    expect(tester.widget<Transform>(depth).transform.storage, isNot(orderedEquals(initialTransform)));
    await tester.pump(const Duration(milliseconds: 170));
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.speakingOpen.asset);
    expect(tester.getRect(viewport), bounds);
    expect(tester.getSize(current), frameSize);
    await show(VoiceAvatarPhase.thinking);
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.thinking.asset);
    expect(previous, findsOneWidget);
    expect(tester.widget<RawImage>(previous).debugImageLabel, HumanAvatarFrame.speakingOpen.asset);
    await tester.pump(const Duration(milliseconds: 90));
    expect(previous, findsOneWidget);
    expect(tester.getRect(viewport), bounds);
    await tester.pump(const Duration(milliseconds: 100));
    expect(previous, findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: bounds.center);
    await mouse.moveTo(bounds.topRight + const Offset(-8, 8));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.widget<Transform>(depth).transform.entry(0, 3), greaterThan(0));
    expect(tester.widget<Transform>(farDepth).transform.entry(0, 3), lessThan(0));
    expect(tester.widget<Transform>(nearDepth).transform.entry(0, 3), greaterThan(tester.widget<Transform>(depth).transform.entry(0, 3)));
    expect(tester.getRect(viewport), bounds);
    await mouse.moveTo(bounds.bottomRight + const Offset(20, 20));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.widget<Transform>(depth).transform.entry(0, 3), closeTo(0, 0.05));

    await show(VoiceAvatarPhase.error);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.error.asset);
    final errorTransform = tester.widget<Transform>(depth).transform.storage.toList();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.widget<Transform>(depth).transform.storage, orderedEquals(errorTransform));

    await show(VoiceAvatarPhase.speaking, reduced: true);
    await mouse.moveTo(bounds.center);
    await mouse.moveTo(bounds.topRight + const Offset(-8, 8));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.speakingClosed.asset);
    expect(previous, findsNothing);
    expect(tester.widget<Transform>(depth).transform.isIdentity(), isTrue);
    expect(tester.widget<Transform>(farDepth).transform.isIdentity(), isTrue);
    expect(tester.widget<Transform>(nearDepth).transform.isIdentity(), isTrue);
    expect(tester.getRect(viewport), bounds);
    await mouse.removePointer();
    await show(VoiceAvatarPhase.speaking, advanced: false);
    expect(farDepth, findsNothing);
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.speakingOpen.asset);
    expect(tester.getRect(viewport), bounds);
    await show(VoiceAvatarPhase.listening, relief: true);
    final incomingMesh = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
    final outgoingMesh = tester.widget<CustomPaint>(previous).painter as AvatarReliefPainter;
    expect(incomingMesh.geometry, same(outgoingMesh.geometry));
    expect(tester.getSize(current), frameSize);
    expect(tester.getRect(viewport), bounds);
    await tester.pump(const Duration(milliseconds: 200));
    expect(previous, findsNothing);
    expect(tester.widget<CustomPaint>(current).painter, isA<AvatarReliefPainter>());
    await show(VoiceAvatarPhase.listening, reduced: true, relief: true);
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.listening.asset);
    expect(tester.getRect(viewport), bounds);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable portrait retains the phase-aware V2 robot', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 200, height: 200, child: HumanAvatarPortrait(
      phase: VoiceAvatarPhase.listening, imageProvider: (_) => throw StateError('Unavailable frame'),
    )))));
    expect(tester.widget<VoiceRobotMascot>(find.byType(VoiceRobotMascot)).phase, VoiceAvatarPhase.listening);
    expect(find.byType(RawImage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
