import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Low-cost neutral relighting of the existing photographed texture. The
/// calibrated relief is an approximation, so highlights are relative to the
/// original lighting and never amplify or recolor the source pixels.
class AvatarDepthLighting {
  AvatarDepthLighting({Offset pointer = Offset.zero, Offset head = Offset.zero})
    : _key = _direction(-0.52 + _bounded(pointer.dx) * 0.16 - _bounded(head.dx) * 0.06,
        -0.62 + _bounded(pointer.dy) * 0.12, 1),
      _fill = _direction(0.55, -0.18, 1),
      _rim = _direction(0.8, -0.28, 0.24);

  final (double, double, double) _key, _fill, _rim;

  static double _bounded(double value) => value.isFinite ? value.clamp(-1.0, 1.0).toDouble() : 0;

  static (double, double, double) _direction(double x, double y, double z) {
    final length = math.sqrt(x * x + y * y + z * z);
    return (x / length, y / length, z / length);
  }

  double shade({required Offset slope, required double depth, required double ambientOcclusion, required double protection}) {
    // The depth gradient supplies a shallow surface normal. No reconstructed
    // normals, specular skin shader, additional texture or render pass.
    return shadeNormal(normal: normalFor(slope), depth: depth, ambientOcclusion: ambientOcclusion, protection: protection);
  }

  static (double, double, double) normalFor(Offset slope) =>
    _direction(-_bounded(slope.dx * 0.25), -_bounded(slope.dy * 0.25), 1);

  double shadeNormal({required (double, double, double) normal, required double depth, required double ambientOcclusion, required double protection}) {
    double incidence((double, double, double) light) =>
        (normal.$1 * light.$1 + normal.$2 * light.$2 + normal.$3 * light.$3).clamp(0.0, 1.0).toDouble();
    final key = incidence(_key);
    final fill = incidence(_fill);
    final rim = incidence(_rim) * (1 - normal.$3);
    final highlight = ((key - 0.65) / 0.35).clamp(0.0, 1.0).toDouble();
    final shadow = ambientOcclusion.clamp(0.0, 1.0).toDouble();
    final light = (0.948 + 0.032 * key + 0.018 * fill + 0.012 * rim +
        0.008 * highlight - 0.016 * shadow).clamp(0.94, 1.0).toDouble();
    final coverage = (depth * 2).clamp(0.0, 1.0).toDouble();
    final preserve = protection.clamp(0.0, 1.0).toDouble();
    return 1 - (1 - light) * coverage * (1 - preserve);
  }
}

/// A single inexpensive background pass. Soft radial gradients approximate
/// studio light pools and a contact shadow without blurring the portrait or
/// allocating a silhouette mask/render target.
class AvatarDepthBackdropPainter extends CustomPainter {
  const AvatarDepthBackdropPainter({required this.accent, required this.dark, required this.pointer,
    required this.breath, required this.reducedMotion});

  final Color accent;
  final bool dark, reducedMotion;
  final Offset pointer;
  final double breath;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) * 0.45;
    if (radius <= 0) return;
    final gaze = reducedMotion ? Offset.zero : Offset(pointer.dx.clamp(-1.0, 1.0).toDouble(), pointer.dy.clamp(-1.0, 1.0).toDouble());
    final drift = reducedMotion ? 0.0 : breath.clamp(-1.0, 1.0).toDouble();
    final center = Offset(size.width / 2, size.height * 0.46);

    void pool(Offset location, double width, double height, Color color, double strength) {
      final rect = Rect.fromCenter(center: location, width: width, height: height);
      canvas.drawOval(rect, Paint()..shader = RadialGradient(
        colors: [color.withValues(alpha: strength), color.withValues(alpha: strength * 0.35), color.withValues(alpha: 0)],
        stops: const [0, 0.60, 1],
      ).createShader(rect));
    }

    // Neutral key and fill keep skin colors untouched and separate the dark
    // suit from the dark theme. The emerald rim stays behind the PNG.
    pool(center + Offset(-radius * 0.28 + gaze.dx * radius * 0.06, -radius * 0.32), radius * 2.55, radius * 2.7,
      Colors.white, dark ? 0.15 : 0.36);
    pool(center + Offset(radius * 0.40, radius * 0.08 + gaze.dy * radius * 0.04), radius * 2.05, radius * 2.5,
      Colors.white, dark ? 0.075 : 0.12);
    pool(center + Offset(radius * 0.34, -radius * 0.10), radius * 2.2, radius * 2.55,
      accent, dark ? 0.10 : 0.055);

    // Broad projected shadow and tighter contact shadow. Both are soft, cheap
    // gradients; no expensive blur or hard synthetic silhouette.
    final floor = Offset(size.width / 2 + radius * (0.08 - gaze.dx * 0.06), size.height * 0.94);
    pool(floor, radius * (2.1 + drift * 0.04), radius * 0.38, Colors.black, dark ? 0.32 : 0.16);
    pool(floor - Offset(radius * 0.04, 0), radius * 1.42, radius * 0.18, Colors.black, dark ? 0.20 : 0.13);
  }

  @override
  bool shouldRepaint(covariant AvatarDepthBackdropPainter oldDelegate) {
    if (oldDelegate.accent != accent || oldDelegate.dark != dark || oldDelegate.reducedMotion != reducedMotion) return true;
    return !reducedMotion && (oldDelegate.pointer != pointer || oldDelegate.breath != breath);
  }
}
