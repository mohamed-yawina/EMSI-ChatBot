import 'package:emsi_chatbot/widgets/avatar_body_motion.dart';
import 'package:emsi_chatbot/widgets/avatar_relief.dart';
import 'package:emsi_chatbot/widgets/avatar_renderer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void advance(AvatarBodyMotion motion, VoiceAvatarPhase phase, double seconds, {double aperture = 0, Offset pointer = Offset.zero}) {
    const step = 0.02;
    for (var i = 0; i < (seconds / step).round(); i++) {
      motion.advance(seconds: step, phase: phase, pointer: pointer, aperture: aperture);
    }
  }

  test('phase changes preserve continuity and head/shoulder motion stays bounded', () {
    final motion = AvatarBodyMotion();
    advance(motion, VoiceAvatarPhase.listening, 1.5);
    final listening = motion.pose;
    motion.changePhase(VoiceAvatarPhase.thinking);
    expect(motion.pose, same(listening));
    advance(motion, VoiceAvatarPhase.thinking, 0.02);
    expect((motion.pose.head - listening.head).distance, lessThan(0.02));
    advance(motion, VoiceAvatarPhase.thinking, 2);
    expect(motion.pose.head.dx, lessThan(listening.head.dx - 0.10));
    for (final phase in VoiceAvatarPhase.values) {
      advance(motion, phase, 8, aperture: 1, pointer: const Offset(1, -1));
      final pose = motion.pose;
      for (final value in [pose.head, pose.neck, pose.leftShoulder, pose.rightShoulder, pose.torso]) {
        expect(value.dx.abs(), lessThanOrEqualTo(1));
        expect(value.dy.abs(), lessThanOrEqualTo(1));
      }
      expect(pose.breath.abs(), lessThanOrEqualTo(1));
      expect(pose.roll.abs(), lessThanOrEqualTo(1));
    }
    expect(motion.pose.head.distance, lessThan(0.001));
    motion.reset();
    expect(motion.pose.head, Offset.zero);
    expect(motion.pose.breath, 0);
  });

  test('organic breathing is independent of the former four-second loop', () {
    final motion = AvatarBodyMotion();
    advance(motion, VoiceAvatarPhase.idle, 4);
    final first = motion.pose;
    advance(motion, VoiceAvatarPhase.idle, 4);
    final second = motion.pose;
    expect((first.breath - second.breath).abs(), greaterThan(0.01));
    expect(second.leftShoulder, isNot(second.rightShoulder));
    expect(second.neck, isNot(second.torso));
  });

  test('continuous body motion is consistent across display refresh rates', () {
    final fast = AvatarBodyMotion();
    final slow = AvatarBodyMotion();
    for (var i = 0; i < 240; i++) {
      fast.advance(seconds: 1 / 120, phase: VoiceAvatarPhase.listening, pointer: const Offset(0.2, -0.1), aperture: 0);
    }
    for (var i = 0; i < 60; i++) {
      slow.advance(seconds: 1 / 30, phase: VoiceAvatarPhase.listening, pointer: const Offset(0.2, -0.1), aperture: 0);
    }
    expect((fast.pose.head - slow.pose.head).distance, lessThan(0.001));
    expect((fast.pose.leftShoulder - slow.pose.leftShoulder).distance, lessThan(0.001));
    expect(fast.pose.breath, closeTo(slow.pose.breath, 0.001));
  });

  test('speaking nods respond to activity and long frame gaps cannot jump', () {
    final speech = AvatarBodyMotion();
    final silence = AvatarBodyMotion();
    advance(speech, VoiceAvatarPhase.speaking, 1.8, aperture: 1);
    advance(silence, VoiceAvatarPhase.speaking, 1.8);
    expect(speech.pose.head.dy, greaterThan(silence.pose.head.dy + 0.03));
    final stalled = AvatarBodyMotion();
    final ordinary = AvatarBodyMotion();
    stalled.advance(seconds: 30, phase: VoiceAvatarPhase.listening, pointer: const Offset(1, 1), aperture: 0);
    ordinary.advance(seconds: 0.08, phase: VoiceAvatarPhase.listening, pointer: const Offset(1, 1), aperture: 0);
    expect(stalled.pose.head, ordinary.pose.head);
    expect(stalled.pose.leftShoulder, ordinary.pose.leftShoulder);
  });

  test('separate shoulder channels preserve the face, badge and mesh perimeter', () {
    final uv = AvatarReliefGeometry.uv;
    final left = uv.indexOf(const Offset(4 / 16, 13 / 18));
    final right = uv.indexOf(const Offset(12 / 16, 13 / 18));
    final eye = uv.indexOf(AvatarPortraitCalibration.idle.leftEye);
    final badge = uv.indexOf(AvatarPortraitCalibration.idle.branding);
    final mesh = AvatarReliefGeometry(pointer: Offset.zero, breath: 0,
      bodyPose: const AvatarBodyPose(leftShoulder: Offset(1, -1)));
    expect((mesh.positions[left] - uv[left]).distance, greaterThan(0));
    expect(mesh.positions[right], uv[right]);
    expect(mesh.positions[eye], uv[eye]);
    expect(mesh.positions[badge], uv[badge]);

    final extreme = AvatarReliefGeometry(pointer: const Offset(1, -1), breath: 0,
      bodyPose: const AvatarBodyPose(head: Offset(1, -1), roll: 1, neck: Offset(-1, 1),
        leftShoulder: Offset(1, -1), rightShoulder: Offset(-1, 1), torso: Offset(1, -1), breath: 1));
    for (var i = 0; i < uv.length; i++) {
      expect((extreme.positions[i] - uv[i]).distance, lessThan(0.01201));
      if (uv[i].dx == 0 || uv[i].dx == 1 || uv[i].dy == 0 || uv[i].dy == 1) {
        expect(extreme.positions[i], uv[i]);
      }
    }
    final indices = AvatarReliefGeometry.indices;
    for (var i = 0; i < indices.length; i += 3) {
      final a = extreme.positions[indices[i]];
      final ab = extreme.positions[indices[i + 1]] - a;
      final ac = extreme.positions[indices[i + 2]] - a;
      expect(ab.dx * ac.dy - ab.dy * ac.dx, greaterThan(0));
    }
  });
}
