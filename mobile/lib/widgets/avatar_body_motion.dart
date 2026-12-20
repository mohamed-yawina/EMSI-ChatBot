import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart' show immutable;

import 'avatar_renderer.dart';

/// Normalized, shallow motion channels for the original portrait. These are
/// bounded deformation controls, not skeletal joints or reconstructed body parts.
@immutable
class AvatarBodyPose {
  const AvatarBodyPose({
    this.head = Offset.zero, this.roll = 0, this.neck = Offset.zero,
    this.leftShoulder = Offset.zero, this.rightShoulder = Offset.zero,
    this.torso = Offset.zero, this.breath = 0,
  });

  final Offset head, neck, leftShoulder, rightShoulder, torso;
  final double roll, breath;

  static AvatarBodyPose interpolate(AvatarBodyPose from, AvatarBodyPose to, double t) {
    double mix(double a, double b) => a + (b - a) * t;
    return AvatarBodyPose(
      head: Offset.lerp(from.head, to.head, t)!, roll: mix(from.roll, to.roll),
      neck: Offset.lerp(from.neck, to.neck, t)!,
      leftShoulder: Offset.lerp(from.leftShoulder, to.leftShoulder, t)!,
      rightShoulder: Offset.lerp(from.rightShoulder, to.rightShoulder, t)!,
      torso: Offset.lerp(from.torso, to.torso, t)!, breath: mix(from.breath, to.breath),
    );
  }

  AvatarBodyPose follow(AvatarBodyPose target, double delta) {
    // Cascaded exponential filters give a smooth, non-overshooting response.
    // The shoulders and torso follow more slowly than the head.
    final quick = 1 - math.exp(-delta / 0.16);
    final neckResponse = 1 - math.exp(-delta / 0.23);
    final slow = 1 - math.exp(-delta / 0.34);
    return AvatarBodyPose(
      head: Offset.lerp(head, target.head, quick)!, roll: roll + (target.roll - roll) * quick,
      neck: Offset.lerp(neck, target.neck, neckResponse)!,
      leftShoulder: Offset.lerp(leftShoulder, target.leftShoulder, slow)!,
      rightShoulder: Offset.lerp(rightShoulder, target.rightShoulder, slow)!,
      torso: Offset.lerp(torso, target.torso, slow)!, breath: breath + (target.breath - breath) * neckResponse,
    );
  }
}

/// Advances on the existing portrait ticker. The phase clock is independent
/// of the four-second mouth/portrait loop, so pose rhythms do not restart on
/// word boundaries. A large frame gap cannot produce a motion jump.
class AvatarBodyMotion {
  AvatarBodyPose _intent = const AvatarBodyPose();
  AvatarBodyPose _pose = const AvatarBodyPose();
  VoiceAvatarPhase _phase = VoiceAvatarPhase.idle;
  double _elapsed = 0;
  double _phaseElapsed = 0;

  AvatarBodyPose get pose => _pose;

  void seed(AvatarBodyPose pose) {
    _intent = pose;
    _pose = pose;
  }

  void changePhase(VoiceAvatarPhase phase) {
    if (phase != _phase) {
      _phase = phase;
      _phaseElapsed = 0;
    }
  }

  void reset() {
    _intent = const AvatarBodyPose();
    _pose = const AvatarBodyPose();
    _phase = VoiceAvatarPhase.idle;
    _elapsed = 0;
    _phaseElapsed = 0;
  }

  void advance({required double seconds, required VoiceAvatarPhase phase, required Offset pointer, required double aperture}) {
    if (!seconds.isFinite || seconds <= 0) return;
    changePhase(phase);
    final delta = seconds.clamp(0.0, 0.08).toDouble();
    // Integrate the two filters with short time steps so slower display
    // refresh rates do not change the apparent inertia of the body.
    final steps = (delta / (1 / 120)).ceil();
    final step = delta / steps;
    final opening = aperture.clamp(0.0, 1.0).toDouble();
    for (var i = 0; i < steps; i++) {
      _elapsed += step;
      _phaseElapsed += step;
      final target = _target(phase, pointer, opening);
      _intent = _intent.follow(target, step);
      _pose = _pose.follow(_intent, step);
    }
  }

  /// Sparse rounded nods, with irregular gaps and no discontinuity at wrap.
  double _nod(List<double> starts, double cycle) {
    final t = _phaseElapsed % cycle;
    final repetition = (_phaseElapsed / cycle).floor();
    for (final start in starts) {
      final drift = repetition == 0 ? 0.0 : 0.32 * math.sin(repetition * 1.37 + start * 0.71);
      final progress = (t - start - drift) / 0.85;
      if (progress > 0 && progress < 1) {
        final pulse = math.sin(progress * math.pi);
        return pulse * pulse;
      }
    }
    return 0;
  }

  AvatarBodyPose _target(VoiceAvatarPhase phase, Offset pointer, double aperture) {
    if (phase == VoiceAvatarPhase.error) return const AvatarBodyPose();
    final t = _elapsed;
    // Non-harmonic, gentle breathing and posture drift with no four-second reset.
    final breath = 0.70 * math.sin(t * 1.28 + 0.24 * math.sin(t * 0.43)) + 0.18 * math.sin(t * 0.77);
    final sway = math.sin(t * 0.59 + 0.3 * math.sin(t * 0.23));
    final gaze = Offset(pointer.dx.clamp(-1.0, 1.0).toDouble(), pointer.dy.clamp(-1.0, 1.0).toDouble());
    final nod = switch (phase) {
      VoiceAvatarPhase.listening => 0.31 * _nod(const [0.75, 4.8, 9.6], 14.3),
      VoiceAvatarPhase.speaking => aperture * 0.24 * _nod(const [1.2, 5.1, 11.0], 16.7),
      _ => 0.0,
    };
    final posture = switch (phase) {
      VoiceAvatarPhase.idle => Offset(0.07 * sway, 0.025 * breath),
      VoiceAvatarPhase.listening => Offset(0.12 + 0.04 * sway, 0.06 + nod),
      VoiceAvatarPhase.thinking => Offset(-0.22 + 0.045 * sway, -0.045),
      VoiceAvatarPhase.speaking => Offset(0.065 * sway, 0.025 * breath + nod),
      VoiceAvatarPhase.error => Offset.zero,
    };
    final head = posture + gaze * 0.22;
    final roll = (phase == VoiceAvatarPhase.thinking ? 0.11 : phase == VoiceAvatarPhase.listening ? -0.09 : 0.0) + sway * 0.035 + gaze.dx * 0.07;
    final neck = Offset(head.dx * 0.42, head.dy * 0.52 - breath * 0.07);
    final shoulderAccent = switch (phase) {
      VoiceAvatarPhase.listening => -0.035,
      VoiceAvatarPhase.thinking => 0.025,
      VoiceAvatarPhase.speaking => -nod * 0.12,
      _ => 0.0,
    };
    final left = Offset(-0.07 * breath + 0.035 * math.sin(t * 0.82), -0.09 * breath + 0.045 * math.sin(t * 0.64) + shoulderAccent);
    final right = Offset(0.07 * breath + 0.035 * math.sin(t * 0.91 + 1.2), -0.09 * breath + 0.04 * math.sin(t * 0.72 + 0.8) - shoulderAccent * 0.45);
    return AvatarBodyPose(head: head, roll: roll, neck: neck, leftShoulder: left, rightShoulder: right,
      torso: Offset(sway * 0.10 - head.dx * 0.07, -breath * 0.09), breath: breath);
  }
}
