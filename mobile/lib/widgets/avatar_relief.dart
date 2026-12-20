import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Shared UV-space approximation for the aligned, whole-portrait assets.
/// This is a procedural relief field, with no inferred facial landmarks.
class AvatarReliefGeometry {
  AvatarReliefGeometry({required Offset pointer, required double breath}) {
    final gaze = Offset(pointer.dx.clamp(-1.0, 1.0).toDouble(), pointer.dy.clamp(-1.0, 1.0).toDouble());
    final breathing = breath.clamp(-1.0, 1.0).toDouble();
    positions = List.unmodifiable(_samples.map((sample) {
      final uv = sample.uv;
      // Near-constant displacement across the central face; shoulders expand
      // gently around the center. All perimeter vertices remain pinned.
      final dx = gaze.dx * 0.006 * sample.depth +
          (uv.dx - 0.5) * gaze.dx.abs() * 0.003 * sample.depth +
          breathing * (uv.dx - 0.5) * 0.010 * sample.torso;
      final dy = gaze.dy * 0.005 * sample.depth -
          breathing * 0.004 * sample.torso +
          (uv.dy - 0.32) * gaze.dy.abs() * 0.003 * sample.depth;
      return uv + Offset(dx, dy) * sample.edge;
    }));
    colors = List.unmodifiable(_samples.map((sample) {
      final light = (0.975 + sample.slope.dx * (0.012 + gaze.dx * 0.018) +
          sample.slope.dy * (-0.014 + gaze.dy * 0.012)).clamp(0.93, 1.0);
      final channel = (light * 255).round();
      // Opaque vertex colors modulate RGB while preserving portrait alpha.
      return Color.fromARGB(255, channel, channel, channel);
    }));
  }

  static const columns = 16;
  static const rows = 18;
  late final List<Offset> positions;
  late final List<Color> colors;

  static final List<Offset> uv = List.unmodifiable([
    for (var y = 0; y <= rows; y++)
      for (var x = 0; x <= columns; x++) Offset(x / columns, y / rows),
  ]);

  static final List<int> indices = List.unmodifiable([
    for (var y = 0; y < rows; y++)
      for (var x = 0; x < columns; x++) ...[
        y * (columns + 1) + x,
        y * (columns + 1) + x + 1,
        (y + 1) * (columns + 1) + x,
        y * (columns + 1) + x + 1,
        (y + 1) * (columns + 1) + x + 1,
        (y + 1) * (columns + 1) + x,
      ],
  ]);

  static double _smooth(double value) {
    final t = value.clamp(0.0, 1.0).toDouble();
    return t * t * (3 - 2 * t);
  }

  static double _oval(Offset uv, Offset center, double width, double height) {
    final x = (uv.dx - center.dx) / width;
    final y = (uv.dy - center.dy) / height;
    return 1 - _smooth((math.sqrt(x * x + y * y) - 0.35) / 0.65);
  }

  static double _torso(Offset uv) => _oval(uv, const Offset(0.5, 0.82), 0.56, 0.34);
  static double depthAt(Offset uv) => (
    0.78 * _oval(uv, const Offset(0.5, 0.32), 0.27, 0.34) + 0.38 * _torso(uv)
  ).clamp(0.0, 1.0).toDouble();

  static final _samples = uv.map((point) {
    final edge = _smooth(math.min(math.min(point.dx, 1 - point.dx), math.min(point.dy, 1 - point.dy)) / 0.12);
    const delta = 0.025;
    final slope = Offset(
      depthAt(point + const Offset(delta, 0)) - depthAt(point - const Offset(delta, 0)),
      depthAt(point + const Offset(0, delta)) - depthAt(point - const Offset(0, delta)),
    ) / (2 * delta);
    return (uv: point, edge: edge, depth: depthAt(point), torso: _torso(point), slope: slope);
  }).toList(growable: false);
}

/// Draws one alpha-preserving textured grid. The same geometry is passed to
/// both expression frames during a crossfade to avoid separate warps.
class AvatarReliefPainter extends CustomPainter {
  const AvatarReliefPainter({required this.image, required this.geometry, required this.onFailure});
  final ui.Image image;
  final AvatarReliefGeometry geometry;
  final VoidCallback onFailure;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.contain, imageSize, size).destination;
    final rect = Alignment.bottomCenter.inscribe(fitted, Offset.zero & size);
    ui.Vertices? vertices;
    ui.ImageShader? shader;
    canvas.save();
    canvas.clipRect(rect, doAntiAlias: false);
    try {
      vertices = ui.Vertices(ui.VertexMode.triangles,
        geometry.positions.map((point) => Offset(rect.left + point.dx * rect.width, rect.top + point.dy * rect.height)).toList(growable: false),
        textureCoordinates: AvatarReliefGeometry.uv.map((point) => Offset(point.dx * imageSize.width, point.dy * imageSize.height)).toList(growable: false),
        colors: geometry.colors, indices: AvatarReliefGeometry.indices,
      );
      shader = ui.ImageShader(image, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium);
      canvas.drawVertices(vertices, BlendMode.modulate, Paint()..shader = shader..isAntiAlias = false);
    } catch (_) {
      paintImage(canvas: canvas, rect: rect, image: image, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
      onFailure();
    } finally {
      vertices?.dispose();
      shader?.dispose();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant AvatarReliefPainter oldDelegate) => oldDelegate.image != image || oldDelegate.geometry != geometry;
}
