import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'avatar_body_motion.dart';
import 'avatar_depth_lighting.dart';

/// Visually estimated UV landmarks on the original 1199×1312 PNGs. Coordinates
/// are image-relative, including the baked expressions and hand poses.
/// They describe approximate front-facing relief, not measured physical depth.
@immutable
class AvatarPortraitCalibration {
  const AvatarPortraitCalibration({
    required this.head, required this.leftEye, required this.rightEye,
    required this.nose, required this.leftCheek, required this.rightCheek,
    required this.mouth, required this.chin, required this.neck, required this.branding,
    this.occlusion,
  });
  final Offset head, leftEye, rightEye, nose, leftCheek, rightCheek, mouth, chin, neck, branding;
  final Offset? occlusion;
  List<Offset> get landmarks => [leftEye, rightEye, nose, leftCheek, rightCheek, mouth, chin, neck, branding];

  static const idle = AvatarPortraitCalibration(
    head: Offset(0.50, 0.29), leftEye: Offset(0.43, 0.268), rightEye: Offset(0.59, 0.268),
    nose: Offset(0.51, 0.327), leftCheek: Offset(0.39, 0.344), rightCheek: Offset(0.62, 0.344),
    mouth: Offset(0.51, 0.394), chin: Offset(0.50, 0.484), neck: Offset(0.50, 0.552), branding: Offset(0.80, 0.807),
  );
  static const blinking = AvatarPortraitCalibration(
    head: Offset(0.50, 0.29), leftEye: Offset(0.435, 0.284), rightEye: Offset(0.59, 0.282),
    nose: Offset(0.52, 0.335), leftCheek: Offset(0.39, 0.348), rightCheek: Offset(0.63, 0.348),
    mouth: Offset(0.52, 0.403), chin: Offset(0.52, 0.49), neck: Offset(0.51, 0.55), branding: Offset(0.80, 0.80),
  );
  static const listening = AvatarPortraitCalibration(
    head: Offset(0.475, 0.30), leftEye: Offset(0.43, 0.291), rightEye: Offset(0.585, 0.271),
    nose: Offset(0.53, 0.346), leftCheek: Offset(0.40, 0.363), rightCheek: Offset(0.63, 0.339),
    mouth: Offset(0.54, 0.409), chin: Offset(0.54, 0.50), neck: Offset(0.53, 0.554), branding: Offset(0.81, 0.80),
    occlusion: Offset(0.23, 0.425),
  );
  static const thinking = AvatarPortraitCalibration(
    head: Offset(0.45, 0.29), leftEye: Offset(0.42, 0.282), rightEye: Offset(0.564, 0.255),
    nose: Offset(0.50, 0.329), leftCheek: Offset(0.375, 0.348), rightCheek: Offset(0.609, 0.326),
    mouth: Offset(0.515, 0.402), chin: Offset(0.54, 0.49), neck: Offset(0.51, 0.55), branding: Offset(0.76, 0.78),
    occlusion: Offset(0.49, 0.51),
  );
  static const speakingClosed = AvatarPortraitCalibration(
    head: Offset(0.50, 0.29), leftEye: Offset(0.434, 0.275), rightEye: Offset(0.59, 0.275),
    nose: Offset(0.51, 0.334), leftCheek: Offset(0.39, 0.35), rightCheek: Offset(0.63, 0.35),
    mouth: Offset(0.51, 0.407), chin: Offset(0.51, 0.50), neck: Offset(0.51, 0.55), branding: Offset(0.80, 0.807),
  );
  static const speakingHalf = AvatarPortraitCalibration(
    head: Offset(0.50, 0.30), leftEye: Offset(0.434, 0.28), rightEye: Offset(0.59, 0.28),
    nose: Offset(0.515, 0.344), leftCheek: Offset(0.39, 0.355), rightCheek: Offset(0.63, 0.355),
    mouth: Offset(0.521, 0.42), chin: Offset(0.51, 0.52), neck: Offset(0.51, 0.56), branding: Offset(0.80, 0.807),
  );
  static const speakingOpen = AvatarPortraitCalibration(
    head: Offset(0.49, 0.29), leftEye: Offset(0.437, 0.269), rightEye: Offset(0.586, 0.265),
    nose: Offset(0.51, 0.326), leftCheek: Offset(0.39, 0.35), rightCheek: Offset(0.63, 0.35),
    mouth: Offset(0.522, 0.42), chin: Offset(0.52, 0.515), neck: Offset(0.51, 0.56), branding: Offset(0.80, 0.80),
  );
  static const error = AvatarPortraitCalibration(
    head: Offset(0.50, 0.29), leftEye: Offset(0.44, 0.278), rightEye: Offset(0.59, 0.272),
    nose: Offset(0.517, 0.339), leftCheek: Offset(0.39, 0.355), rightCheek: Offset(0.63, 0.35),
    mouth: Offset(0.525, 0.411), chin: Offset(0.52, 0.50), neck: Offset(0.51, 0.55), branding: Offset(0.80, 0.80),
  );

  static const byAsset = {
    'assets/avatar/idle.png': idle, 'assets/avatar/blinking.png': blinking,
    'assets/avatar/listening.png': listening, 'assets/avatar/thinking.png': thinking,
    'assets/avatar/speaking_closed.png': speakingClosed, 'assets/avatar/speaking_half.png': speakingHalf,
    'assets/avatar/speaking_open.png': speakingOpen, 'assets/avatar/error.png': error,
  };
}

@immutable
class AvatarFaceMotion {
  const AvatarFaceMotion({this.gaze = Offset.zero, this.brow = 0, this.jaw = 0, this.lipRounding = 0});
  final Offset gaze;
  final double brow, jaw, lipRounding;

  static AvatarFaceMotion interpolate(AvatarFaceMotion a, AvatarFaceMotion b, double t) => AvatarFaceMotion(
    gaze: Offset.lerp(a.gaze, b.gaze, t)!, brow: a.brow + (b.brow - a.brow) * t,
    jaw: a.jaw + (b.jaw - a.jaw) * t, lipRounding: a.lipRounding + (b.lipRounding - a.lipRounding) * t,
  );
}

enum AvatarFacialRegion { eyes, mouth }

/// Remaps only the original eyelid or mouth texture to its corresponding
/// landmark on the stable base portrait. The feather is entirely internal to
/// the face, preserving the original hair, beard outline, clothing and alpha.
class AvatarFacialPatch {
  AvatarFacialPatch._(this.region, this.base, this.source) {
    final masks = <double>[];
    final mapped = <Offset>[];
    for (final point in AvatarReliefGeometry.uv) {
      double mask;
      Offset offset;
      if (region == AvatarFacialRegion.eyes) {
        final left = AvatarReliefGeometry._oval(point, base.leftEye, 0.073, 0.038, plateau: 0.48);
        final right = AvatarReliefGeometry._oval(point, base.rightEye, 0.073, 0.038, plateau: 0.48);
        mask = math.max(left, right);
        offset = (source.leftEye - base.leftEye) * left + (source.rightEye - base.rightEye) * right;
      } else {
        mask = AvatarReliefGeometry._oval(point, base.mouth, 0.112, 0.060, plateau: 0.52);
        offset = (source.mouth - base.mouth) * mask;
      }
      masks.add(mask);
      mapped.add(point + offset);
    }
    weights = List.unmodifiable(masks);
    coordinates = List.unmodifiable(mapped);
    final topology = AvatarReliefGeometry.indices;
    indices = List.unmodifiable([
      for (var i = 0; i < topology.length; i += 3)
        if (weights[topology[i]] > 0 || weights[topology[i + 1]] > 0 || weights[topology[i + 2]] > 0)
          ...topology.getRange(i, i + 3),
    ]);
  }

  final AvatarFacialRegion region;
  final AvatarPortraitCalibration base, source;
  late final List<double> weights;
  late final List<Offset> coordinates;
  late final List<int> indices;
  static final _cache = <(AvatarFacialRegion, AvatarPortraitCalibration, AvatarPortraitCalibration), AvatarFacialPatch>{};

  static AvatarFacialPatch get(AvatarFacialRegion region, AvatarPortraitCalibration base, AvatarPortraitCalibration source) =>
      _cache.putIfAbsent((region, base, source), () => AvatarFacialPatch._(region, base, source));
}

@immutable
class AvatarFacialLayer {
  const AvatarFacialLayer({required this.image, required this.patch, required this.opacity});
  final ui.Image image;
  final AvatarFacialPatch patch;
  final double opacity;
}

/// Retarget from the entire visible mixture, including interrupted fades.
Map<T, double> avatarExpressionWeights<T>(Map<T, double> from, T target, double blend) {
  final t = blend.clamp(0.0, 1.0).toDouble();
  if (from.isEmpty || t == 1) return {target: 1};
  final result = <T, double>{for (final entry in from.entries)
    if (entry.value * (1 - t) > 0) entry.key: entry.value * (1 - t)};
  if (t > 0) result.update(target, (weight) => weight + t, ifAbsent: () => t);
  return result;
}

class AvatarExpressionLayer {
  const AvatarExpressionLayer(this.image, this.calibration, this.weight, {this.facialLayers = const []});
  final ui.Image image;
  final AvatarPortraitCalibration calibration;
  final double weight;
  final List<AvatarFacialLayer> facialLayers;
}

/// Common non-uniform topology, denser across the facial landmark regions.
/// Both expression textures use the same interpolated displacement field.
class AvatarReliefGeometry {
  AvatarReliefGeometry({required Offset pointer, required double breath, Offset headMotion = Offset.zero, this.faceMotion = const AvatarFaceMotion(), this.bodyPose,
    this.calibration = AvatarPortraitCalibration.idle, this.previousCalibration, double blend = 1,
    this.expressionWeights = const {}}) {
    final gaze = Offset(pointer.dx.clamp(-1.0, 1.0).toDouble(), pointer.dy.clamp(-1.0, 1.0).toDouble());
    Offset bounded(Offset value) => Offset(value.dx.clamp(-1.0, 1.0).toDouble(), value.dy.clamp(-1.0, 1.0).toDouble());
    final body = bodyPose;
    final head = bounded(body?.head ?? headMotion);
    final breathing = (body?.breath ?? breath).clamp(-1.0, 1.0).toDouble();
    final neckMotion = body == null ? Offset.zero : bounded(body.neck);
    final leftShoulder = body == null ? Offset.zero : bounded(body.leftShoulder);
    final rightShoulder = body == null ? Offset.zero : bounded(body.rightShoulder);
    final torsoMotion = body == null ? Offset.zero : bounded(body.torso);
    final samples = _sampleCache.putIfAbsent(calibration, () => _sample(calibration));
    final previous = previousCalibration;
    final prior = expressionWeights.isNotEmpty || previous == null || blend >= 1 ? null : _sampleCache.putIfAbsent(previous, () => _sample(previous));
    final t = blend.clamp(0.0, 1.0).toDouble();
    final pivot = expressionWeights.isNotEmpty ? _weightedLandmark((p) => p.head) :
      previous == null ? calibration.head : Offset.lerp(previous.head, calibration.head, t)!;
    final roll = body == null ? head.dx * 0.005 : body.roll.clamp(-1.0, 1.0).toDouble() * 0.012;
    final sine = math.sin(roll), cosine = math.cos(roll);
    final yaw = body == null ? 0.0 : head.dx * 0.14;
    final pitch = body == null ? 0.0 : head.dy * 0.14;
    final yawScale = math.cos(yaw) - 1, pitchScale = math.cos(pitch) - 1;
    final yawShift = math.sin(yaw) * 0.012, pitchShift = math.sin(pitch) * 0.012;
    final eyeShift = Offset(faceMotion.gaze.dx.clamp(-1.0, 1.0).toDouble() * 0.00055,
      faceMotion.gaze.dy.clamp(-1.0, 1.0).toDouble() * 0.0004);
    final browShift = -faceMotion.brow.clamp(-1.0, 1.0).toDouble() * 0.00065;
    final opening = faceMotion.jaw.clamp(0.0, 1.0).toDouble();
    final rounding = faceMotion.lipRounding.clamp(-1.0, 1.0).toDouble();
    final rigidShift = Offset(gaze.dx * 0.0031 + head.dx * 0.003,
      gaze.dy * 0.0027 + head.dy * (body == null ? 0.0025 : 0.0055));
    final detailShift = Offset(gaze.dx * 0.002, gaze.dy * 0.0016);
    final neckShift = body == null ? Offset(head.dx * 0.0011, head.dy * 0.0008 - breathing * 0.0008) : neckMotion * 0.0028;
    final shoulderShift = Offset(-head.dx * 0.0008, breathing * 0.0006);
    final mouth = expressionWeights.isNotEmpty ? _weightedLandmark((p) => p.mouth) :
      previous == null ? calibration.mouth : Offset.lerp(previous.mouth, calibration.mouth, t)!;
    var fields = prior == null ? samples : List.generate(samples.length, (i) => _ReliefSample.interpolate(prior[i], samples[i], t), growable: false);
    if (expressionWeights.isNotEmpty) {
      double total = 0;
      for (final entry in expressionWeights.entries) {
        if (entry.value <= 0) continue;
        final profile = _sampleCache.putIfAbsent(entry.key, () => _sample(entry.key));
        final fraction = entry.value / (total + entry.value);
        fields = total == 0 ? profile : List.generate(profile.length,
          (i) => _ReliefSample.interpolate(fields[i], profile[i], fraction), growable: false);
        total += entry.value;
      }
    }
    positions = List.unmodifiable(fields.map((sample) {
      final uv = sample.uv;
      final relative = uv - pivot;
      // Rotate in original pixel aspect, so eye spacing does not stretch.
      final rotation = Offset(relative.dx * (cosine - 1) - relative.dy * (1312 / 1199) * sine,
        relative.dy * (cosine - 1) + relative.dx * (1199 / 1312) * sine);
      final rigid = (rigidShift + rotation) * sample.head;
      // Keep the landmarks nearly rigid, with shallow relief between them.
      final projection = Offset(relative.dx * yawScale + yawShift,
        relative.dy * pitchScale + pitchShift);
      final detail = (detailShift + projection) * sample.relief * (1 - sample.anchor) * (1 - sample.occlusion);
      final neck = neckShift * sample.neck;
      final shoulderResponse = body == null
          ? shoulderShift * math.max(sample.leftShoulder, sample.rightShoulder)
          : (leftShoulder * sample.leftShoulder + rightShoulder * sample.rightShoulder) * 0.006;
      final shoulders = Offset((uv.dx - 0.5) * breathing * 0.009, -breathing * 0.0045) * sample.torso +
          torsoMotion * (0.005 * sample.torso) + shoulderResponse;
      final garment = (neck + shoulders) * (1 - sample.branding) * (1 - sample.occlusion);
      // Tiny whole-eye-region movement, shallow brow lift and localized lower
      // facial movement preserve the original pupil and hairline textures.
      final eyes = eyeShift * sample.eye;
      final brow = Offset(0, browShift * sample.brow);
      final jaw = Offset(0, opening * 0.0010 * sample.jaw * (1 - sample.anchor));
      final cheeks = Offset((uv.dx - pivot.dx) * (0.002 * opening - 0.0012 * rounding), 0.00035 * opening) * sample.cheek * (1 - sample.anchor);
      // Shared subpixel deformation of the original mouth textures. Keep the
      // central mouth landmark fixed and move only the nearby corner region.
      final lips = Offset(-(uv.dx - mouth.dx) * 0.009 * rounding, 0) * sample.lip;
      final chin = Offset(0, opening * 0.00035 * sample.chin * (1 - sample.anchor));
      final micro = (eyes + brow + jaw + cheeks + lips + chin) * (1 - sample.occlusion) * (1 - sample.branding);
      final displacement = (rigid * (1 - sample.occlusion * 0.85) + detail + garment + micro) * sample.edge;
      final length = displacement.distance;
      return uv + (length > 0.012 ? displacement * (0.012 / length) : displacement);
    }));
    final lighting = AvatarDepthLighting(pointer: gaze, head: head);
    colors = List.unmodifiable(fields.map((sample) {
      // Neutral RGB modulation preserves the existing hue and texture alpha.
      final protected = math.max(math.max(sample.anchor, sample.branding), sample.occlusion);
      final light = lighting.shadeNormal(normal: sample.normal, depth: sample.depth, ambientOcclusion: sample.ambientOcclusion,
        protection: math.max(protected, sample.head * 0.70));
      final channel = (light * 255).round();
      return _neutralColors[channel];
    }));
  }

  final AvatarPortraitCalibration calibration;
  final AvatarPortraitCalibration? previousCalibration;
  final AvatarFaceMotion faceMotion;
  final AvatarBodyPose? bodyPose;
  final Map<AvatarPortraitCalibration, double> expressionWeights;
  static final _neutralColors = List<Color>.generate(256, (channel) => Color.fromARGB(255, channel, channel, channel), growable: false);

  AvatarReliefGeometry._between(AvatarReliefGeometry from, AvatarReliefGeometry to, double t)
    : calibration = to.calibration, previousCalibration = to.previousCalibration,
      expressionWeights = to.expressionWeights, faceMotion = AvatarFaceMotion.interpolate(from.faceMotion, to.faceMotion, t),
      bodyPose = from.bodyPose != null && to.bodyPose != null ? AvatarBodyPose.interpolate(from.bodyPose!, to.bodyPose!, t) : to.bodyPose {
    positions = List.unmodifiable(List.generate(to.positions.length, (i) => Offset.lerp(from.positions[i], to.positions[i], t)!));
    colors = List.unmodifiable(List.generate(to.colors.length, (i) => from.colors[i] == to.colors[i] ? to.colors[i] : Color.lerp(from.colors[i], to.colors[i], t)!));
  }

  Offset _weightedLandmark(Offset Function(AvatarPortraitCalibration) landmark) =>
    expressionWeights.entries.fold(Offset.zero, (sum, entry) => sum + landmark(entry.key) * entry.value);

  // Register visible facial landmarks only. The outer silhouette and baked
  // hand regions cannot be reconstructed from these front-facing portraits.
  static final _registration = <AvatarPortraitCalibration, List<Offset>>{};
  static List<Offset> _registrationFor(AvatarPortraitCalibration profile) => _registration.putIfAbsent(profile, () {
    const reference = AvatarPortraitCalibration.idle;
    final landmarks = [reference.leftEye, reference.rightEye, reference.nose, reference.mouth, reference.chin];
    final targets = [profile.leftEye, profile.rightEye, profile.nose, profile.mouth, profile.chin];
    return List.unmodifiable(uv.map((point) {
      var offset = Offset.zero;
      var coverage = 0.0;
      for (var i = 0; i < landmarks.length; i++) {
        final weight = _oval(point, landmarks[i], 0.10, 0.075);
        offset += (targets[i] - landmarks[i]) * weight;
        coverage += weight;
      }
      offset = offset / math.max(1.0, coverage);
      offset *= 1 - _occlusion(point, profile);
      final length = offset.distance;
      return length > 0.025 ? offset * (0.025 / length) : offset;
    }));
  });

  late final List<Offset> _registrationTarget = _buildRegistrationTarget();
  final _registrationDeltas = <AvatarPortraitCalibration, List<Offset>>{};

  List<Offset> _buildRegistrationTarget() {
    final targetFields = expressionWeights.entries.map((entry) => (_registrationFor(entry.key), entry.value)).toList(growable: false);
    return List.generate(uv.length, (i) => targetFields.fold(Offset.zero, (sum, field) => sum + field.$1[i] * field.$2), growable: false);
  }

  List<Offset> registeredCoordinates(AvatarPortraitCalibration source, {List<Offset>? coordinates}) {
    final points = coordinates ?? uv;
    if (expressionWeights.length <= 1) return points;
    final deltas = _registrationDeltas.putIfAbsent(source, () {
      final sourceOffsets = _registrationFor(source);
      return List.generate(uv.length, (i) {
        final difference = sourceOffsets[i] - _registrationTarget[i];
        final length = difference.distance;
        return length > 0.025 ? difference * (0.025 / length) : difference;
      }, growable: false);
    });
    return List.generate(points.length, (i) => points[i] + deltas[i], growable: false);
  }
  static final _xs = _axis(16, [0.35, 0.39, 0.41, 0.43, 0.47, 0.49, 0.51, 0.53, 0.55, 0.59, 0.61, 0.64, 0.68,
    ...AvatarPortraitCalibration.idle.landmarks.map((point) => point.dx)]);
  static final _ys = _axis(18, [0.20, 0.24, 0.265, 0.29, 0.315, 0.335, 0.36, 0.39, 0.407, 0.415, 0.44, 0.47, 0.50, 0.52, 0.55, 0.58, 0.63,
    ...AvatarPortraitCalibration.idle.landmarks.map((point) => point.dy)]);
  static int get columns => _xs.length - 1;
  static int get rows => _ys.length - 1;
  late final List<Offset> positions;
  late final List<Color> colors;
  late final Int32List packedColors = _packColors();

  Int32List _packColors() {
    final packed = Int32List(colors.length);
    for (var i = 0; i < packed.length; i++) {
      packed[i] = colors[i].toARGB32();
    }
    return packed;
  }

  Int32List colorsFor(double weight, List<double>? weights) {
    if (weight == 1 && weights == null) return packedColors;
    final packed = Int32List(colors.length);
    for (var i = 0; i < packed.length; i++) {
      final alpha = (weight * (weights?[i] ?? 1) * 255).round().clamp(0, 255).toInt();
      packed[i] = (packedColors[i] & 0x00ffffff) | (alpha << 24);
    }
    return packed;
  }

  static final List<Offset> uv = List.unmodifiable([
    for (final y in _ys)
      for (final x in _xs) Offset(x, y),
  ]);

  static List<double> _axis(int divisions, List<double> detail) =>
      ({for (var i = 0; i <= divisions; i++) i / divisions, ...detail}.toList()..sort());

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

  static double _oval(Offset uv, Offset center, double width, double height, {double plateau = 0.35}) {
    final x = (uv.dx - center.dx) / width;
    final y = (uv.dy - center.dy) / height;
    return 1 - _smooth((math.sqrt(x * x + y * y) - plateau) / (1 - plateau));
  }

  static double _head(Offset uv, AvatarPortraitCalibration p) => _oval(uv, p.head, 0.31, 0.37, plateau: 0.72);
  static double _torso(Offset uv) => _oval(uv, const Offset(0.5, 0.82), 0.56, 0.34) * _smooth((uv.dy - 0.55) / 0.17);
  static double _leftShoulder(Offset uv) => _oval(uv, const Offset(0.24, 0.70), 0.24, 0.16);
  static double _rightShoulder(Offset uv) => _oval(uv, const Offset(0.78, 0.70), 0.24, 0.16);
  static double _branding(Offset uv, AvatarPortraitCalibration p) => _oval(uv, p.branding, 0.13, 0.12, plateau: 0.72);
  static double _occlusion(Offset uv, AvatarPortraitCalibration p) => p.occlusion == null ? 0 : _oval(uv, p.occlusion!, 0.13, 0.16, plateau: 0.6);
  static double _detail(Offset uv, AvatarPortraitCalibration p) => (
    0.23 * _oval(uv, p.nose, 0.065, 0.08) +
    0.10 * _oval(uv, p.leftCheek, 0.085, 0.085) +
    0.10 * _oval(uv, p.rightCheek, 0.085, 0.085) +
    0.07 * _oval(uv, p.chin, 0.10, 0.055)
  ) * (1 - _occlusion(uv, p));
  static double _anchor(Offset uv, AvatarPortraitCalibration p) => math.max(
    math.max(_oval(uv, p.leftEye, 0.065, 0.045, plateau: 0.65), _oval(uv, p.rightEye, 0.065, 0.045, plateau: 0.65)),
    math.max(_oval(uv, p.mouth, 0.10, 0.048, plateau: 0.65), _oval(uv, p.nose, 0.025, 0.028, plateau: 0.6)),
  );
  static double depthAt(Offset uv, {AvatarPortraitCalibration calibration = AvatarPortraitCalibration.idle}) => (
    0.68 * _head(uv, calibration) + _detail(uv, calibration) + 0.30 * _torso(uv) +
    0.12 * _oval(uv, calibration.neck, 0.13, 0.09)
  ).clamp(0.0, 1.0).toDouble();

  static final _sampleCache = <AvatarPortraitCalibration, List<_ReliefSample>>{};
  static void prepareCalibration(AvatarPortraitCalibration calibration) {
    _sampleCache.putIfAbsent(calibration, () => _sample(calibration));
  }

  static List<_ReliefSample> _sample(AvatarPortraitCalibration calibration) => uv.map((point) {
    final edge = _smooth(math.min(math.min(point.dx, 1 - point.dx), math.min(point.dy, 1 - point.dy)) / 0.12);
    const delta = 0.025;
    final depth = depthAt(point, calibration: calibration);
    final right = depthAt(point + const Offset(delta, 0), calibration: calibration);
    final left = depthAt(point - const Offset(delta, 0), calibration: calibration);
    final down = depthAt(point + const Offset(0, delta), calibration: calibration);
    final up = depthAt(point - const Offset(0, delta), calibration: calibration);
    final slope = Offset(right - left, down - up) / (2 * delta);
    final concavity = (((right + left + down + up) / 4 - depth) * 6).clamp(0.0, 1.0).toDouble();
    final collar = _oval(point, calibration.neck + const Offset(0, 0.045), 0.15, 0.05) * (1 - _head(point, calibration));
    final ambientOcclusion = (concavity * 0.75 + collar * 0.25).clamp(0.0, 1.0).toDouble();
    final eyes = math.max(_oval(point, calibration.leftEye, 0.073, 0.038, plateau: 0.65), _oval(point, calibration.rightEye, 0.073, 0.038, plateau: 0.65));
    final brow = math.max(_oval(point, calibration.leftEye - const Offset(0, 0.045), 0.065, 0.023), _oval(point, calibration.rightEye - const Offset(0, 0.045), 0.065, 0.023));
    final jaw = _oval(point, calibration.mouth + const Offset(0, 0.047), 0.095, 0.035) * _smooth((point.dy - calibration.mouth.dy - 0.012) / 0.025);
    final cheek = math.max(_oval(point, calibration.leftCheek + const Offset(0, 0.025), 0.065, 0.05),
      _oval(point, calibration.rightCheek + const Offset(0, 0.025), 0.065, 0.05));
    final lip = _oval(point, calibration.mouth, 0.076, 0.026) *
      (1 - _oval(point, calibration.mouth, 0.025, 0.030, plateau: 0.7));
    final chin = _oval(point, calibration.chin, 0.065, 0.033);
    return _ReliefSample(point, edge, _head(point, calibration), _torso(point), _leftShoulder(point), _rightShoulder(point), _branding(point, calibration),
      _anchor(point, calibration), _detail(point, calibration), _oval(point, calibration.neck, 0.14, 0.095), _occlusion(point, calibration), slope, eyes, brow, jaw, cheek, depth, ambientOcclusion, lip, chin);
  }).toList(growable: false);
}

class _ReliefSample {
  _ReliefSample(this.uv, this.edge, this.head, this.torso, this.leftShoulder, this.rightShoulder, this.branding, this.anchor, this.relief, this.neck, this.occlusion, this.slope, this.eye, this.brow, this.jaw, this.cheek, this.depth, this.ambientOcclusion, this.lip, this.chin);
  final Offset uv, slope;
  final double edge, head, torso, leftShoulder, rightShoulder, branding, anchor, relief, neck, occlusion, eye, brow, jaw, cheek, depth, ambientOcclusion, lip, chin;
  late final normal = AvatarDepthLighting.normalFor(slope);

  static _ReliefSample interpolate(_ReliefSample a, _ReliefSample b, double t) {
    double mix(double x, double y) => x + (y - x) * t;
    return _ReliefSample(b.uv, b.edge, mix(a.head, b.head), mix(a.torso, b.torso), mix(a.leftShoulder, b.leftShoulder), mix(a.rightShoulder, b.rightShoulder), mix(a.branding, b.branding),
      mix(a.anchor, b.anchor), mix(a.relief, b.relief), mix(a.neck, b.neck), mix(a.occlusion, b.occlusion), Offset.lerp(a.slope, b.slope, t)!,
      mix(a.eye, b.eye), mix(a.brow, b.brow), mix(a.jaw, b.jaw), mix(a.cheek, b.cheek), mix(a.depth, b.depth), mix(a.ambientOcclusion, b.ambientOcclusion), mix(a.lip, b.lip), mix(a.chin, b.chin));
  }
}

/// Draws one alpha-preserving textured grid. The same geometry is passed to
/// both expression frames during a crossfade to avoid separate warps.
class AvatarReliefTextureCache {
  final _shaders = Map<ui.Image, ui.ImageShader>.identity();
  final _coordinates = <(int, int, List<Offset>), Float32List>{};
  final _indices = Map<List<int>, Uint16List>.identity();
  AvatarReliefGeometry? _positionGeometry;
  Rect? _positionRect;
  Float32List? _positions;

  ui.ImageShader shaderFor(ui.Image image) => _shaders.putIfAbsent(image, () =>
    ui.ImageShader(image, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium));

  static Float32List encodePoints(List<Offset> points, Rect rect) {
    final encoded = Float32List(points.length * 2);
    for (var i = 0; i < points.length; i++) {
      encoded[i * 2] = rect.left + points[i].dx * rect.width;
      encoded[i * 2 + 1] = rect.top + points[i].dy * rect.height;
    }
    return encoded;
  }

  static Float32List encodeCoordinates(ui.Image image, List<Offset> uv) =>
    encodePoints(uv, Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()));

  Float32List coordinatesFor(ui.Image image, List<Offset> uv) => _coordinates.putIfAbsent(
    (image.width, image.height, uv), () => encodeCoordinates(image, uv));

  Uint16List indicesFor(List<int> indices) => _indices.putIfAbsent(indices, () => Uint16List.fromList(indices));

  Float32List positionsFor(AvatarReliefGeometry geometry, Rect rect) {
    final cached = _positions;
    if (cached != null && identical(_positionGeometry, geometry) && _positionRect == rect) return cached;
    _positionGeometry = geometry;
    _positionRect = rect;
    return _positions = encodePoints(geometry.positions, rect);
  }

  void release(ui.Image image) => _shaders.remove(image)?.dispose();

  void clearTransient() {
    _positionGeometry = null;
    _positionRect = null;
    _positions = null;
  }

  void dispose() {
    for (final shader in _shaders.values) { shader.dispose(); }
    _shaders.clear();
    _coordinates.clear();
    _indices.clear();
    clearTransient();
  }
}

/// Reuses only the latest mesh; phase changes and speech cues invalidate it.
class AvatarReliefGeometryCache {
  AvatarReliefGeometry? _geometry;
  Object? _key;
  double _time = 0;
  AvatarReliefGeometry? _from;
  double _interval = 0;
  AvatarReliefGeometry? _visible;
  Object? _visibleKey;
  double _visibleTime = 0;
  double _visibleInterval = 0;

  static double intervalFor(Size viewport, double pixelRatio, {required bool speaking, bool interacting = false}) {
    // Retain full topology and texture resolution at every size.
    if (speaking || interacting) return 0;
    // Only the fitted portrait incurs texture sampling cost, particularly in
    // wide fullscreen layouts where the surrounding stage is much larger.
    const aspect = 1199 / 1312;
    final height = math.min(viewport.height, viewport.width / aspect);
    return height * height * aspect * pixelRatio * pixelRatio > 600000 ? 1 / 30 : 1 / 45;
  }

  AvatarReliefGeometry resolve(Object key, double time, double interval, AvatarReliefGeometry Function() create) {
    final existing = _geometry;
    if (existing != null && _key == key && time >= _time && (time == _time || time - _time < interval)) return existing;
    _key = key;
    _time = time;
    _visible = null;
    return _geometry = create();
  }

  /// Interpolate between sampled meshes on the display clock. Speech and
  /// expression transitions use the direct path to avoid delaying cues.
  AvatarReliefGeometry resolveInterpolated(Object key, double time, double interval, AvatarReliefGeometry Function() create) {
    final cached = _visible;
    if (cached != null && _visibleKey == key && _visibleTime == time && _visibleInterval == interval) return cached;
    final visible = _resolveInterpolated(key, time, interval, create);
    _visibleKey = key;
    _visibleTime = time;
    _visibleInterval = interval;
    return _visible = visible;
  }

  AvatarReliefGeometry _resolveInterpolated(Object key, double time, double interval, AvatarReliefGeometry Function() create) {
    if (interval <= 0) {
      _from = null;
      return resolve(key, time, 0, create);
    }
    final target = _geometry;
    if (target == null || _key != key || time < _time || _interval != interval) {
      clear();
      _interval = interval;
      return resolve(key, time, interval, create);
    }
    final source = _from;
    // A slow frame already consumed the interpolation interval. Render the
    // latest bounded pose instead of adding another frame of latency.
    if (time - _time >= interval * 2) {
      _from = null;
      return resolve(key, time, 0, create);
    }
    final fraction = ((time - _time) / interval).clamp(0.0, 1.0).toDouble();
    final visible = source == null || fraction == 1 ? target : fraction == 0 ? source : AvatarReliefGeometry._between(source, target, fraction);
    if (time - _time >= interval) {
      _from = visible;
      resolve(key, time, 0, create);
    }
    return visible;
  }

  void clear() { _geometry = null; _key = null; _from = null; _interval = 0; _visible = null; _visibleKey = null; }
}

class AvatarReliefPainter extends CustomPainter {
  const AvatarReliefPainter({required this.image, required this.geometry, required this.onFailure, this.previousImage, this.blend = 1, this.facialLayers = const [], this.textureCache, this.expressionLayers = const []});
  final ui.Image image;
  final ui.Image? previousImage;
  final double blend;
  final List<AvatarFacialLayer> facialLayers;
  final List<AvatarExpressionLayer> expressionLayers;
  final AvatarReliefGeometry geometry;
  final VoidCallback onFailure;
  final AvatarReliefTextureCache? textureCache;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.contain, imageSize, size).destination;
    final rect = Alignment.bottomCenter.inscribe(fitted, Offset.zero & size);
    canvas.save();
    canvas.clipRect(rect, doAntiAlias: true);
    final previous = previousImage;
    final single = expressionLayers.length == 1 ? expressionLayers.single : null;
    final directExpression = single != null && single.weight == 1 &&
      (single.calibration == geometry.calibration ? facialLayers.isEmpty : single.facialLayers.isEmpty);
    final transitioning = !directExpression && (expressionLayers.isNotEmpty || (previous != null && blend < 1) || facialLayers.isNotEmpty);
    if (transitioning) canvas.saveLayer(rect, Paint());
    try {
      final positions = textureCache?.positionsFor(geometry, rect) ?? AvatarReliefTextureCache.encodePoints(geometry.positions, rect);
      if (single != null && directExpression) {
        _draw(canvas, positions, single.image, 1, BlendMode.srcOver);
      } else if (expressionLayers.isNotEmpty) {
        final registered = geometry.expressionWeights.length > 1;
        for (final expression in expressionLayers) {
          final active = expression.calibration == geometry.calibration;
          final patches = active ? facialLayers : expression.facialLayers;
          final residual = patches.isEmpty ? null : _residualFor(patches);
          _draw(canvas, positions, expression.image, expression.weight, BlendMode.plus, weights: residual,
            coordinates: geometry.registeredCoordinates(expression.calibration), cacheCoordinates: !registered);
          for (final layer in patches) {
            _draw(canvas, positions, layer.image, expression.weight * layer.opacity, BlendMode.plus,
              weights: layer.patch.weights, coordinates: geometry.registeredCoordinates(expression.calibration, coordinates: layer.patch.coordinates),
              indices: layer.patch.indices, cacheCoordinates: !registered);
          }
        }
      } else if (facialLayers.isNotEmpty) {
        final residual = _residualFor(facialLayers);
        _draw(canvas, positions, image, 1, BlendMode.plus, weights: residual);
        for (final layer in facialLayers) {
          _draw(canvas, positions, layer.image, layer.opacity, BlendMode.plus,
            weights: layer.patch.weights, coordinates: layer.patch.coordinates, indices: layer.patch.indices);
        }
      } else if (previous != null && blend < 1) {
        // Add weighted premultiplied textures into one transparent layer.
        // The identical mesh avoids double edges and opacity dips in overlaps.
        _draw(canvas, positions, previous, 1 - blend, BlendMode.plus);
        _draw(canvas, positions, image, blend, BlendMode.plus);
      } else {
        _draw(canvas, positions, image, 1, BlendMode.srcOver);
      }
    } catch (_) {
      if (transitioning) canvas.drawColor(Colors.transparent, BlendMode.clear);
      paintImage(canvas: canvas, rect: rect, image: image, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
      onFailure();
    } finally {
      if (transitioning) canvas.restore();
      canvas.restore();
    }
  }

  Float64List _residualFor(List<AvatarFacialLayer> layers) {
    final residual = Float64List(geometry.positions.length);
    for (final layer in layers) {
      final weights = layer.patch.weights;
      for (var i = 0; i < residual.length; i++) {
        residual[i] += weights[i] * layer.opacity;
      }
    }
    for (var i = 0; i < residual.length; i++) {
      residual[i] = (1 - residual[i]).clamp(0.0, 1.0).toDouble();
    }
    return residual;
  }

  void _draw(Canvas canvas, Float32List positions, ui.Image texture, double weight, BlendMode mode, {
    List<double>? weights, List<Offset>? coordinates, List<int>? indices, bool cacheCoordinates = true,
  }) {
    if (weight <= 0) return;
    ui.Vertices? vertices;
    ui.ImageShader? shader;
    try {
      final uv = coordinates ?? AvatarReliefGeometry.uv;
      final topology = indices ?? AvatarReliefGeometry.indices;
      vertices = ui.Vertices.raw(ui.VertexMode.triangles,
        positions,
        textureCoordinates: (cacheCoordinates ? textureCache?.coordinatesFor(texture, uv) : null) ?? AvatarReliefTextureCache.encodeCoordinates(texture, uv),
        colors: geometry.colorsFor(weight, weights),
        indices: textureCache?.indicesFor(topology) ?? Uint16List.fromList(topology),
      );
      shader = textureCache?.shaderFor(texture) ?? ui.ImageShader(texture, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium);
      canvas.drawVertices(vertices, BlendMode.modulate, Paint()..shader = shader..isAntiAlias = false..blendMode = mode);
    } finally {
      vertices?.dispose();
      if (textureCache == null) shader?.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant AvatarReliefPainter oldDelegate) {
    if (oldDelegate.image != image || oldDelegate.previousImage != previousImage || oldDelegate.blend != blend || oldDelegate.geometry != geometry || oldDelegate.textureCache != textureCache || oldDelegate.facialLayers.length != facialLayers.length || oldDelegate.expressionLayers.length != expressionLayers.length) return true;
    for (var i = 0; i < expressionLayers.length; i++) {
      final a = oldDelegate.expressionLayers[i], b = expressionLayers[i];
      if (a.image != b.image || a.calibration != b.calibration || a.weight != b.weight || !_sameFacialLayers(a.facialLayers, b.facialLayers)) return true;
    }
    return !_sameFacialLayers(oldDelegate.facialLayers, facialLayers);
  }

  static bool _sameFacialLayers(List<AvatarFacialLayer> first, List<AvatarFacialLayer> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      final a = first[i], b = second[i];
      if (a.image != b.image || a.patch != b.patch || a.opacity != b.opacity) return false;
    }
    return true;
  }
}
