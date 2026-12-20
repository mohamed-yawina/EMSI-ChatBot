import 'package:emsi_chatbot/widgets/avatar_depth_lighting.dart';
import 'package:emsi_chatbot/widgets/avatar_relief.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('key/fill contrast, rim relief and ambient occlusion remain subtle', () {
    final lighting = AvatarDepthLighting();
    double shade(Offset slope, {double occlusion = 0, double protection = 0, double depth = 0.8}) =>
        lighting.shade(slope: slope, depth: depth, ambientOcclusion: occlusion, protection: protection);
    expect(shade(const Offset(2, 0)), greaterThan(shade(const Offset(-2, 0))));
    expect(shade(Offset.zero, occlusion: 1), lessThan(shade(Offset.zero)));
    expect(shade(const Offset(-2, 1), occlusion: 1, protection: 1), 1);
    expect(shade(const Offset(2, 1), depth: 0), 1);
    final moving = AvatarDepthLighting(pointer: const Offset(1, -1), head: const Offset(-1, 1));
    expect(moving.shade(slope: const Offset(2, 0), depth: 0.8, ambientOcclusion: 0, protection: 0),
      isNot(shade(const Offset(2, 0))));
    for (final slope in const [Offset.zero, Offset(3, -3), Offset(-3, 3), Offset(30, -30)]) {
      expect(shade(slope, occlusion: 1), inInclusiveRange(0.94, 1));
      expect(lighting.shadeNormal(normal: AvatarDepthLighting.normalFor(slope), depth: 0.8,
        ambientOcclusion: 1, protection: 0), shade(slope, occlusion: 1));
    }
  });

  test('lighting preserves source alpha, neutral hue and protected facial/brand anchors', () {
    final uv = AvatarReliefGeometry.uv;
    final profile = AvatarPortraitCalibration.idle;
    final geometry = AvatarReliefGeometry(pointer: const Offset(1, -1), breath: 1, calibration: profile);
    for (final color in geometry.colors) {
      expect(color.a, 1);
      expect(color.r, inInclusiveRange(0.94, 1));
      expect(color.r, color.g);
      expect(color.g, color.b);
    }
    for (final anchor in [profile.leftEye, profile.rightEye, profile.nose, profile.mouth, profile.branding]) {
      expect(geometry.colors[uv.indexOf(anchor)], Colors.white);
    }
  });

  test('cinematic background reacts to motion but stays static for reduced motion', () {
    const still = AvatarDepthBackdropPainter(accent: Color(0xff00865c), dark: true,
      pointer: Offset.zero, breath: 0, reducedMotion: true);
    const muted = AvatarDepthBackdropPainter(accent: Color(0xff00865c), dark: true,
      pointer: Offset(1, -1), breath: 1, reducedMotion: true);
    const active = AvatarDepthBackdropPainter(accent: Color(0xff00865c), dark: true,
      pointer: Offset(1, -1), breath: 1, reducedMotion: false);
    const moved = AvatarDepthBackdropPainter(accent: Color(0xff00865c), dark: true,
      pointer: Offset.zero, breath: 0, reducedMotion: false);
    const light = AvatarDepthBackdropPainter(accent: Color(0xff00865c), dark: false,
      pointer: Offset.zero, breath: 0, reducedMotion: true);
    expect(muted.shouldRepaint(still), isFalse);
    expect(active.shouldRepaint(muted), isTrue);
    expect(moved.shouldRepaint(active), isTrue);
    expect(light.shouldRepaint(still), isTrue);
  });
}
