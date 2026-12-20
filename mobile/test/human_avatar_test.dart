import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:emsi_chatbot/screens/voice_avatar_screen.dart';
import 'package:emsi_chatbot/widgets/avatar_relief.dart';
import 'package:emsi_chatbot/widgets/avatar_depth_lighting.dart';
import 'package:emsi_chatbot/services/voice_playback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('interrupted expression fades retain the visible mixture and bounded registration', () {
    const idle = AvatarPortraitCalibration.idle;
    const listening = AvatarPortraitCalibration.listening;
    const thinking = AvatarPortraitCalibration.thinking;
    final first = avatarExpressionWeights({idle: 1.0}, listening, 0.35);
    expect(avatarExpressionWeights(first, thinking, 0), first);
    final next = avatarExpressionWeights(first, thinking, 0.4);
    expect(next.values.fold<double>(0, (sum, weight) => sum + weight), closeTo(1, 1e-12));
    expect(next[idle], closeTo(0.39, 1e-12));
    expect(next[listening], closeTo(0.21, 1e-12));
    expect(avatarExpressionWeights(next, thinking, 1), {thinking: 1.0});
    final geometry = AvatarReliefGeometry(pointer: Offset.zero, breath: 0,
      calibration: thinking, expressionWeights: next);
    for (final profile in next.keys) {
      final coordinates = geometry.registeredCoordinates(profile);
      for (var i = 0; i < coordinates.length; i++) {
        final point = AvatarReliefGeometry.uv[i];
        expect((coordinates[i] - point).distance, lessThanOrEqualTo(0.025001));
        if (point.dy > 0.65 || point.dy < 0.1 || point.dx == 0 || point.dx == 1) {
          expect(coordinates[i], point);
        }
      }
    }
  });

  test('sampled quiet meshes interpolate between display frames without delaying speech', () {
    final cache = AvatarReliefGeometryCache();
    AvatarReliefGeometry neutral() => AvatarReliefGeometry(pointer: Offset.zero, breath: 0);
    AvatarReliefGeometry moved() => AvatarReliefGeometry(pointer: const Offset(1, 0), breath: 0.5);
    final start = cache.resolveInterpolated('idle', 0, 0.04, neutral);
    expect(cache.resolveInterpolated('idle', 0.04, 0.04, moved), same(start));
    final middle = cache.resolveInterpolated('idle', 0.06, 0.04, moved);
    expect(cache.resolveInterpolated('idle', 0.06, 0.04, () => throw StateError('duplicate display frame')), same(middle));
    final target = moved();
    final index = AvatarReliefGeometry.uv.indexOf(AvatarPortraitCalibration.idle.leftEye);
    expect((middle.positions[index] - Offset.lerp(start.positions[index], target.positions[index], 0.5)!).distance, lessThan(1e-9));
    final speech = cache.resolveInterpolated('speaking', 0.06, 0, moved);
    expect(speech.positions, orderedEquals(target.positions));
  });

  test('mesh cache adapts cadence and invalidates on phase and cue changes', () {
    final cache = AvatarReliefGeometryCache();
    final compact = AvatarReliefGeometryCache.intervalFor(const Size(270, 300), 1, speaking: false);
    final large = AvatarReliefGeometryCache.intervalFor(const Size(800, 900), 2, speaking: false);
    expect(large, greaterThan(compact));
    expect(AvatarReliefGeometryCache.intervalFor(const Size(800, 900), 2, speaking: true), 0);
    expect(AvatarReliefGeometryCache.intervalFor(const Size(800, 900), 2, speaking: false, interacting: true), 0);
    expect(AvatarReliefGeometryCache.intervalFor(const Size(3000, 300), 1, speaking: false), compact);
    AvatarReliefGeometry create() => AvatarReliefGeometry(pointer: Offset.zero, breath: 0);
    final first = cache.resolve('idle', 0, large, create);
    expect(cache.resolve('idle', 0.01, large, create), same(first));
    final next = cache.resolve('idle', 0.04, large, create);
    expect(next, isNot(same(first)));
    final phase = cache.resolve('listening', 0.04, large, create);
    expect(phase, isNot(same(next)));
    cache.clear();
    expect(cache.resolve('listening', 0.04, large, create), isNot(same(phase)));
  });

  test('packed mesh buffers preserve original position, topology and alpha encodings', () {
    final geometry = AvatarReliefGeometry(pointer: const Offset(0.7, -0.3), breath: 0.4);
    final cache = AvatarReliefTextureCache();
    addTearDown(cache.dispose);
    const rect = Rect.fromLTWH(3, 4, 270, 300);
    final encoded = cache.positionsFor(geometry, rect);
    expect(encoded.length, geometry.positions.length * 2);
    for (var i = 0; i < geometry.positions.length; i++) {
      final point = geometry.positions[i];
      expect(encoded[i * 2], closeTo(rect.left + point.dx * rect.width, 0.00003));
      expect(encoded[i * 2 + 1], closeTo(rect.top + point.dy * rect.height, 0.00003));
      expect((geometry.packedColors[i] >> 24) & 0xff, 255);
    }
    expect(geometry.colorsFor(1, null), same(geometry.packedColors));
    final mask = List<double>.generate(geometry.colors.length, (i) => (i % 5) / 4);
    final weighted = geometry.colorsFor(0.63, mask);
    for (var i = 0; i < weighted.length; i++) {
      final expected = geometry.colors[i].withValues(alpha: 0.63 * mask[i]).toARGB32();
      expect(weighted[i] & 0x00ffffff, expected & 0x00ffffff);
      expect((weighted[i] >> 24) & 0xff, (expected >> 24) & 0xff);
    }
    final indices = cache.indicesFor(AvatarReliefGeometry.indices);
    expect(indices, orderedEquals(AvatarReliefGeometry.indices));
    expect(cache.indicesFor(AvatarReliefGeometry.indices), same(indices));
    cache.clearTransient();
    expect(cache.positionsFor(geometry, rect), isNot(same(encoded)));
    expect(cache.indicesFor(AvatarReliefGeometry.indices), same(indices));
  });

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

  test('head core rotates together and torso breathing does not warp facial spacing', () {
    final uv = AvatarReliefGeometry.uv;
    final left = uv.indexOf(const Offset(7 / 16, 5 / 18));
    final right = uv.indexOf(const Offset(9 / 16, 5 / 18));
    final inhale = AvatarReliefGeometry(pointer: const Offset(0.8, -0.6), headMotion: const Offset(0.5, 0.4), breath: 1);
    final exhale = AvatarReliefGeometry(pointer: const Offset(0.8, -0.6), headMotion: const Offset(0.5, 0.4), breath: -1);
    double pixelDistance(Offset a, Offset b) => Offset((a.dx - b.dx) * 1199, (a.dy - b.dy) * 1312).distance;
    expect(pixelDistance(inhale.positions[right], inhale.positions[left]), closeTo(pixelDistance(uv[right], uv[left]), 0.05));
    expect(inhale.positions[left], exhale.positions[left]);
    expect(inhale.positions[right], exhale.positions[right]);
    expect((inhale.positions[left] - uv[left]).distance, greaterThan(0));
  });

  test('all eight portrait calibrations have bounded relief and a common adaptive topology', () {
    final profiles = AvatarPortraitCalibration.byAsset;
    expect(profiles.keys.toSet(), HumanAvatarFrame.values.map((frame) => frame.asset).toSet());
    expect(AvatarReliefGeometry.columns, greaterThan(16));
    expect(AvatarReliefGeometry.rows, greaterThan(18));
    final uv = AvatarReliefGeometry.uv;
    final indices = AvatarReliefGeometry.indices;
    for (final anchor in AvatarPortraitCalibration.idle.landmarks) {
      expect(uv, contains(anchor));
    }
    for (final profile in profiles.values) {
      for (final anchor in profile.landmarks) {
        expect(anchor.dx, inInclusiveRange(0, 1));
        expect(anchor.dy, inInclusiveRange(0, 1));
      }
      final nose = AvatarReliefGeometry.depthAt(profile.nose, calibration: profile);
      expect(nose, greaterThan(AvatarReliefGeometry.depthAt(profile.leftCheek, calibration: profile)));
      expect(nose, greaterThan(AvatarReliefGeometry.depthAt(profile.chin, calibration: profile)));
      final mesh = AvatarReliefGeometry(calibration: profile, pointer: const Offset(1, -1), headMotion: const Offset(1, -1), breath: 1);
      for (var i = 0; i < uv.length; i++) {
        expect((mesh.positions[i] - uv[i]).distance, lessThan(0.015));
        expect(mesh.colors[i].a, 1);
        if (uv[i].dx == 0 || uv[i].dx == 1 || uv[i].dy == 0 || uv[i].dy == 1) {
          expect(mesh.positions[i], uv[i]);
        }
      }
      for (var i = 0; i < indices.length; i += 3) {
        final a = mesh.positions[indices[i]];
        final ab = mesh.positions[indices[i + 1]] - a;
        final ac = mesh.positions[indices[i + 2]] - a;
        expect(ab.dx * ac.dy - ab.dy * ac.dx, greaterThan(0));
      }
    }
    final branded = AvatarReliefGeometry(pointer: const Offset(1, 1), breath: 1);
    final badge = uv.indexOf(AvatarPortraitCalibration.idle.branding);
    expect(branded.colors[badge].r, 1);
    expect(branded.colors[badge].g, 1);
    expect(branded.colors[badge].b, 1);
  });

  test('expression calibration interpolates one shared mesh between source frames', () {
    AvatarReliefGeometry mesh(AvatarPortraitCalibration profile, {AvatarPortraitCalibration? previous, double blend = 1}) =>
        AvatarReliefGeometry(calibration: profile, previousCalibration: previous, blend: blend,
          pointer: const Offset(0.8, -0.6), breath: 0.6, headMotion: const Offset(0.4, 0.3));
    final idle = mesh(AvatarPortraitCalibration.idle);
    final speaking = mesh(AvatarPortraitCalibration.speakingOpen);
    final start = mesh(AvatarPortraitCalibration.speakingOpen, previous: AvatarPortraitCalibration.idle, blend: 0);
    final middle = mesh(AvatarPortraitCalibration.speakingOpen, previous: AvatarPortraitCalibration.idle, blend: 0.5);
    final end = mesh(AvatarPortraitCalibration.speakingOpen, previous: AvatarPortraitCalibration.idle, blend: 1);
    expect(start.positions, orderedEquals(idle.positions));
    expect(end.positions, orderedEquals(speaking.positions));
    expect(middle.positions.length, AvatarReliefGeometry.uv.length);
    expect(middle.positions, isNot(orderedEquals(idle.positions)));
    expect(middle.positions, isNot(orderedEquals(speaking.positions)));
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

  test('idle blinking is irregular, brief, and disabled by reduced motion', () {
    expect(avatarIdleBlinkAmount(0), 0);
    expect(avatarIdleBlinkAmount(2.68), inExclusiveRange(0, 1));
    expect(avatarIdleBlinkAmount(2.72), 1);
    expect(avatarIdleBlinkAmount(2.82), inExclusiveRange(0, 1));
    expect(avatarIdleBlinkAmount(2.90), 0);
    expect(avatarIdleBlinkAmount(6.52), 1);
    expect(avatarIdleBlinkAmount(9.25), 1);
    expect(avatarIdleBlinkAmount(9.62), 1);
    expect(avatarIdleBlinkAmount(4.72), 0);
    expect(avatarIdleBlinkAmount(9.25, reducedMotion: true), 0);
    expect(avatarIdleBlinkAmount(26.72), isNot(avatarIdleBlinkAmount(2.72)));
  });

  test('facial patches align original landmarks and exclude the hair, suit and logo', () {
    final uv = AvatarReliefGeometry.uv;
    final eyes = AvatarFacialPatch.get(AvatarFacialRegion.eyes, AvatarPortraitCalibration.idle, AvatarPortraitCalibration.blinking);
    final mouth = AvatarFacialPatch.get(AvatarFacialRegion.mouth, AvatarPortraitCalibration.speakingClosed, AvatarPortraitCalibration.speakingOpen);
    final eyeIndex = uv.indexOf(AvatarPortraitCalibration.idle.leftEye);
    final mouthIndex = uv.indexOf(AvatarPortraitCalibration.speakingClosed.mouth);
    expect(eyes.weights[eyeIndex], 1);
    expect((eyes.coordinates[eyeIndex] - AvatarPortraitCalibration.blinking.leftEye).distance, closeTo(0, 0.000001));
    expect(mouth.weights[mouthIndex], 1);
    expect((mouth.coordinates[mouthIndex] - AvatarPortraitCalibration.speakingOpen.mouth).distance, closeTo(0, 0.000001));
    for (var i = 0; i < uv.length; i++) {
      expect(eyes.weights[i], inInclusiveRange(0, 1));
      expect(mouth.weights[i], inInclusiveRange(0, 1));
      if (uv[i].dy < 0.19 || uv[i].dy > 0.51 || uv[i].dx < 0.30 || uv[i].dx > 0.70) {
        expect(eyes.weights[i], 0);
        expect(mouth.weights[i], 0);
        expect(eyes.coordinates[i], uv[i]);
        expect(mouth.coordinates[i], uv[i]);
      }
    }
    expect(eyes.indices.length, lessThan(AvatarReliefGeometry.indices.length));
    expect(mouth.indices.length, lessThan(AvatarReliefGeometry.indices.length));
    expect(AvatarFacialPatch.get(AvatarFacialRegion.eyes, AvatarPortraitCalibration.idle, AvatarPortraitCalibration.blinking), same(eyes));
  });

  test('micro-expressions are subpixel bounded and leave distant identity regions fixed', () {
    final uv = AvatarReliefGeometry.uv;
    final neutral = AvatarReliefGeometry(pointer: Offset.zero, breath: 0);
    final expressive = AvatarReliefGeometry(pointer: Offset.zero, breath: 0,
      faceMotion: const AvatarFaceMotion(gaze: Offset(1, -1), brow: 1, jaw: 1));
    final eye = uv.indexOf(AvatarPortraitCalibration.idle.leftEye);
    expect((expressive.positions[eye] - neutral.positions[eye]).distance, greaterThan(0));
    for (var i = 0; i < uv.length; i++) {
      expect((expressive.positions[i] - neutral.positions[i]).distance, lessThan(0.0015));
      if (uv[i].dy < 0.17 || uv[i].dy > 0.53 || uv[i].dx < 0.29 || uv[i].dx > 0.71) {
        expect(expressive.positions[i], neutral.positions[i]);
      }
    }
  });

  test('rounded and spread speech relief shares fixed anchors and bounded corners', () {
    final calibration = AvatarPortraitCalibration.speakingClosed;
    final rounded = AvatarReliefGeometry(calibration: calibration, pointer: Offset.zero, breath: 0,
      faceMotion: const AvatarFaceMotion(jaw: 0.5, lipRounding: 1));
    final spread = AvatarReliefGeometry(calibration: calibration, pointer: Offset.zero, breath: 0,
      faceMotion: const AvatarFaceMotion(jaw: 0.5, lipRounding: -1));
    var changed = false;
    for (var i = 0; i < AvatarReliefGeometry.uv.length; i++) {
      final uv = AvatarReliefGeometry.uv[i];
      final difference = (rounded.positions[i] - spread.positions[i]).distance;
      expect(difference, lessThan(0.002));
      if (uv.dy < 0.22 || uv.dy > 0.54 || uv.dx < 0.29 || uv.dx > 0.71) {
        expect(difference, 0);
      }
      if (difference > 0 && (uv - calibration.mouth).distance < 0.08) changed = true;
    }
    expect(changed, isTrue);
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
    Future<void> show(VoiceAvatarPhase phase, {bool reduced = false, bool advanced = true, bool relief = false, VoicePlaybackCue? cue, bool visible = true}) async {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: reduced), child: TickerMode(enabled: visible, child: Center(child: SizedBox(
        width: 270, height: 300, child: HumanAvatarPortrait(phase: phase, imageProvider: (_) => provider, advancedDepth: advanced, reliefDepth: relief, speechCue: cue),
      ))))));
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
    final backdrop = find.descendant(of: farDepth, matching: find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is AvatarDepthBackdropPainter,
    ));
    expect(backdrop, findsOneWidget);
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
    expect((tester.widget<CustomPaint>(backdrop).painter as AvatarDepthBackdropPainter).reducedMotion, isTrue);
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
    expect(incomingMesh.previousImage, isNotNull);
    expect(incomingMesh.blend, lessThan(1));
    expect(incomingMesh.geometry.calibration, same(AvatarPortraitCalibration.listening));
    expect(incomingMesh.geometry.previousCalibration, same(AvatarPortraitCalibration.speakingOpen));
    expect(previous, findsNothing); // Both textures are composited in one mesh painter.
    expect(tester.getSize(current), frameSize);
    expect(tester.getRect(viewport), bounds);
    await tester.pump(const Duration(milliseconds: 200));
    expect(previous, findsNothing);
    expect(tester.widget<CustomPaint>(current).painter, isA<AvatarReliefPainter>());
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).previousImage, isNull);
    final listeningBody = (tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).geometry.bodyPose;
    expect(listeningBody, isNotNull);
    await tester.pump(const Duration(milliseconds: 100));
    final laterBody = (tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).geometry.bodyPose!;
    expect(laterBody.head, isNot(listeningBody!.head));
    expect(tester.getRect(viewport), bounds);
    await show(VoiceAvatarPhase.speaking, relief: true);
    await tester.pump(const Duration(milliseconds: 200));
    final mouthPainter = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
    expect(mouthPainter.geometry.calibration, same(AvatarPortraitCalibration.speakingClosed));
    expect(mouthPainter.previousImage, isNull);
    expect(mouthPainter.facialLayers, isNotEmpty);
    expect(mouthPainter.facialLayers.every((layer) => layer.patch.region == AvatarFacialRegion.mouth), isTrue);
    await show(VoiceAvatarPhase.speaking, relief: true, cue: const VoicePlaybackCue.word(characters: 7));
    await tester.pump(const Duration(milliseconds: 80));
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).facialLayers, isNotEmpty);
    await show(VoiceAvatarPhase.speaking, relief: true, cue: const VoicePlaybackCue.paused());
    final pausedPainter = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
    expect(pausedPainter.facialLayers, isEmpty);
    expect(pausedPainter.geometry.faceMotion.jaw, 0);
    await show(VoiceAvatarPhase.speaking, relief: true, cue: const VoicePlaybackCue.resumed());
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).facialLayers, isEmpty);
    await show(VoiceAvatarPhase.speaking, relief: true, cue: const VoicePlaybackCue.word(characters: 5));
    await tester.pump(const Duration(milliseconds: 80));
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).facialLayers, isNotEmpty);
    await show(VoiceAvatarPhase.speaking, relief: true, visible: false);
    final hiddenSpeech = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
    expect(hiddenSpeech.facialLayers, isEmpty);
    await show(VoiceAvatarPhase.speaking, relief: true, visible: false, cue: const VoicePlaybackCue.word(characters: 8));
    final hiddenCue = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
    expect(hiddenCue.geometry, same(hiddenSpeech.geometry));
    expect(hiddenCue.facialLayers, isEmpty);
    await show(VoiceAvatarPhase.speaking, relief: true, cue: const VoicePlaybackCue.word(characters: 8));
    await show(VoiceAvatarPhase.speaking, relief: true, cue: const VoicePlaybackCue.word(characters: 6));
    await tester.pump(const Duration(milliseconds: 80));
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).facialLayers, isNotEmpty);
    await show(VoiceAvatarPhase.idle, relief: true);
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).facialLayers, isEmpty);
    var blinkSeen = false;
    for (var i = 0; i < 60 && !blinkSeen; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final painter = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
      blinkSeen = painter.blend == 1 && painter.facialLayers.any((layer) => layer.patch.region == AvatarFacialRegion.eyes);
      if (blinkSeen) {
        expect(painter.previousImage, isNull);
        expect(painter.geometry.calibration, same(AvatarPortraitCalibration.idle));
      }
    }
    expect(blinkSeen, isTrue);
    await show(VoiceAvatarPhase.idle, relief: true, visible: false);
    final suspendedPainter = tester.widget<CustomPaint>(current).painter as AvatarReliefPainter;
    final textures = suspendedPainter.textureCache!;
    expect(textures.shaderFor(suspendedPainter.image), same(textures.shaderFor(suspendedPainter.image)));
    expect(textures.coordinatesFor(suspendedPainter.image, AvatarReliefGeometry.uv),
      same(textures.coordinatesFor(suspendedPainter.image, AvatarReliefGeometry.uv)));
    const fitted = Rect.fromLTWH(0, 0, 270, 300);
    final positions = textures.positionsFor(suspendedPainter.geometry, fitted);
    expect(textures.positionsFor(suspendedPainter.geometry, fitted), same(positions));
    expect(textures.positionsFor(suspendedPainter.geometry, const Rect.fromLTWH(0, 0, 540, 600)), isNot(same(positions)));
    final identicalPainter = AvatarReliefPainter(image: suspendedPainter.image,
      geometry: suspendedPainter.geometry, blend: suspendedPainter.blend,
      previousImage: suspendedPainter.previousImage, textureCache: textures,
      facialLayers: List.of(suspendedPainter.facialLayers), onFailure: () {});
    expect(identicalPainter.shouldRepaint(suspendedPainter), isFalse);
    final fadeGeometry = AvatarReliefGeometry(calibration: AvatarPortraitCalibration.thinking, pointer: Offset.zero, breath: 0);
    final eyePatch = AvatarFacialPatch.get(AvatarFacialRegion.eyes, AvatarPortraitCalibration.idle, AvatarPortraitCalibration.blinking);
    AvatarReliefPainter fading(double blink) => AvatarReliefPainter(image: suspendedPainter.image, geometry: fadeGeometry,
      onFailure: () {}, expressionLayers: [AvatarExpressionLayer(suspendedPainter.image, AvatarPortraitCalibration.idle, 0.5,
        facialLayers: [AvatarFacialLayer(image: suspendedPainter.image, patch: eyePatch, opacity: blink)])]);
    expect(fading(0.3).shouldRepaint(fading(0.3)), isFalse);
    expect(fading(0.4).shouldRepaint(fading(0.3)), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).geometry, same(suspendedPainter.geometry));
    await show(VoiceAvatarPhase.idle, relief: true);
    await tester.pump(const Duration(milliseconds: 100));
    expect((tester.widget<CustomPaint>(current).painter as AvatarReliefPainter).geometry, isNot(same(suspendedPainter.geometry)));
    await show(VoiceAvatarPhase.listening, reduced: true, relief: true);
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.listening.asset);
    expect(tester.getRect(viewport), bounds);
    await tester.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 270, height: 300, child: HumanAvatarPortrait(
      key: const ValueKey('partial-portrait'), phase: VoiceAvatarPhase.listening,
      imageProvider: (asset) => asset == HumanAvatarFrame.idle.asset ? provider : throw StateError('Missing expression'),
    )))));
    await tester.pump();
    expect(tester.widget<RawImage>(current).debugImageLabel, HumanAvatarFrame.idle.asset);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable portrait shows an explicit message without a substitute character', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 200, height: 200, child: HumanAvatarPortrait(
      phase: VoiceAvatarPhase.listening, imageProvider: (_) => throw StateError('Unavailable frame'),
    )))));
    expect(find.text('Portrait indisponible.'), findsOneWidget);
    expect(find.byType(RawImage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
