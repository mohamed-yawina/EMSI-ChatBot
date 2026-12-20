import 'dart:math' as math;

import '../services/voice_playback.dart';

class AvatarSpeechPose {
  const AvatarSpeechPose(this.aperture, this.rounding, this.emphasis);
  static const rest = AvatarSpeechPose(0, 0, 0);
  final double aperture, rounding, emphasis;

  static AvatarSpeechPose mix(AvatarSpeechPose a, AvatarSpeechPose b, double t) => AvatarSpeechPose(
    a.aperture + (b.aperture - a.aperture) * t,
    a.rounding + (b.rounding - a.rounding) * t,
    a.emphasis + (b.emphasis - a.emphasis) * t,
  );
}

/// A playback-clock envelope with spelling-derived visual targets. Word
/// boundaries correct the estimated timing; no phoneme timestamps are known.
class AvatarLipSync {
  bool _active = false;
  bool _paused = false;
  bool _hasBoundary = false;
  double? _wordAt;
  double _window = 0;
  AvatarSpeechPose _entry = AvatarSpeechPose.rest;
  double _secondsPerCharacter = 0.045;
  int _lastCharacters = 0;
  bool _pauseAfter = false;
  double _fallbackAt = 0;
  List<FrenchViseme> _word = const [];
  List<FrenchViseme> _plan = const [];
  bool _hasPlan = false;
  double _planAt = 0;
  double _pausedAt = 0;
  double? _sampleTime;
  AvatarSpeechPose _sampledPose = AvatarSpeechPose.rest;

  bool get hasBoundary => _hasBoundary;
  bool get paused => _paused;

  void start() {
    _sampleTime = null;
    _active = true;
    _paused = false;
    _hasBoundary = false;
    _wordAt = null;
    _window = 0;
    _entry = AvatarSpeechPose.rest;
    _secondsPerCharacter = 0.045;
    _lastCharacters = 0;
    _pauseAfter = false;
    _fallbackAt = 0;
    _word = const [];
    _plan = const [];
    _hasPlan = false;
    _planAt = 0;
    _pausedAt = 0;
  }

  void stop() {
    _sampleTime = null;
    _active = false;
    _paused = false;
    _hasBoundary = false;
    _wordAt = null;
    _word = const [];
    _plan = const [];
    _hasPlan = false;
  }

  void accept(VoicePlaybackCue cue, double elapsed) {
    _accept(cue, elapsed);
    _sampleTime = null;
  }

  void _accept(VoicePlaybackCue cue, double elapsed) {
    if (!_active || !elapsed.isFinite || elapsed < 0) return;
    switch (cue.kind) {
      case VoicePlaybackCueKind.plan:
        if (!_hasBoundary && !_hasPlan && !_paused) {
          _plan = cue.visemes;
          _hasPlan = true;
          _planAt = elapsed;
        }
        return;
      case VoicePlaybackCueKind.paused:
        if (_paused) return;
        _paused = true;
        _pausedAt = elapsed;
        _wordAt = null;
        return;
      case VoicePlaybackCueKind.resumed:
        if (!_paused) return;
        _paused = false;
        _wordAt = null;
        _fallbackAt = elapsed;
        _planAt += math.max(0.0, elapsed - _pausedAt);
        return;
      case VoicePlaybackCueKind.word:
        if (_paused || cue.characters <= 0) return;
        final previous = _wordAt;
        if (previous != null && elapsed < previous) return;
        _entry = poseAt(elapsed);
        if (previous != null && !_pauseAfter && _lastCharacters > 0) {
          final interval = elapsed - previous;
          if (interval >= 0.08 && interval <= 0.75) {
            final observed = (interval / _lastCharacters).clamp(0.025, 0.095).toDouble();
            _secondsPerCharacter = _secondsPerCharacter * 0.7 + observed * 0.3;
          }
        }
        _hasBoundary = true;
        _plan = const [];
        _word = cue.visemes;
        _wordAt = elapsed;
        _lastCharacters = cue.characters.clamp(1, 24).toInt();
        _window = (0.08 + _secondsPerCharacter * _lastCharacters).clamp(0.16, _word.isEmpty ? 0.58 : 0.85).toDouble();
        _pauseAfter = cue.pauseAfter;
        return;
    }
  }

  double apertureAt(double elapsed) => poseAt(elapsed).aperture;

  AvatarSpeechPose poseAt(double elapsed) {
    if (_sampleTime == elapsed) return _sampledPose;
    final pose = _poseAt(elapsed);
    _sampleTime = elapsed;
    return _sampledPose = pose;
  }

  AvatarSpeechPose _poseAt(double elapsed) {
    if (!_active || _paused || !elapsed.isFinite || elapsed < 0) return AvatarSpeechPose.rest;
    final start = _wordAt;
    if (!_hasBoundary) {
      if (!_hasPlan) return AvatarSpeechPose(_rhythm(math.max(0.0, elapsed - _fallbackAt)), 0, 0);
      if (_plan.isEmpty) return AvatarSpeechPose.rest;
      final age = elapsed - _planAt;
      final duration = _plan.length * 0.105;
      if (age < 0 || age >= duration) return AvatarSpeechPose.rest;
      final envelope = _smooth(age / 0.065) * _smooth((duration - age) / 0.085);
      return AvatarSpeechPose.mix(AvatarSpeechPose.rest, _sample(_plan, age / duration), envelope);
    }
    if (start == null) return AvatarSpeechPose.rest;
    final age = elapsed - start;
    if (age < 0 || age >= _window) return AvatarSpeechPose.rest;
    final attack = _smooth(age / 0.065);
    final release = _smooth((_window - age) / (_pauseAfter ? 0.12 : 0.085));
    final target = _word.isEmpty
      ? AvatarSpeechPose(0.62 + 0.28 * math.pow(math.sin(age * math.pi / 0.18), 2), 0, 0)
      : _sample(_word, age / _window);
    return AvatarSpeechPose.mix(AvatarSpeechPose.rest, AvatarSpeechPose.mix(_entry, target, attack), release);
  }

  static AvatarSpeechPose _target(FrenchViseme viseme) => switch (viseme) {
    FrenchViseme.closed || FrenchViseme.pause => AvatarSpeechPose.rest,
    FrenchViseme.narrow => const AvatarSpeechPose(0.22, 0, 0.08),
    FrenchViseme.rounded => const AvatarSpeechPose(0.43, 0.85, 0.24),
    FrenchViseme.spread => const AvatarSpeechPose(0.54, -0.65, 0.35),
    FrenchViseme.open => const AvatarSpeechPose(0.93, -0.12, 0.8),
    FrenchViseme.neutral => const AvatarSpeechPose(0.34, 0, 0.16),
  };

  static AvatarSpeechPose _sample(List<FrenchViseme> visemes, double progress) {
    final position = (progress * visemes.length - 0.5).clamp(0.0, visemes.length - 1.0).toDouble();
    final left = position.floor();
    final right = math.min(left + 1, visemes.length - 1);
    // Hold each target around its center and blend only adjacent shapes.
    final blend = _smooth((position - left - 0.18) / 0.64);
    return AvatarSpeechPose.mix(_target(visemes[left]), _target(visemes[right]), blend);
  }

  static double _rhythm(double elapsed) {
    final phrase = elapsed % 1.95;
    if (phrase >= 1.72) return 0;
    final beat = (phrase % 0.29) / 0.29;
    final envelope = _smooth(phrase / 0.06) * _smooth((1.72 - phrase) / 0.10);
    return (math.sin(beat * math.pi) * (0.76 + 0.12 * math.sin(elapsed * 2.1)) * envelope).clamp(0.0, 1.0).toDouble();
  }

  static double _smooth(double value) {
    final t = value.clamp(0.0, 1.0).toDouble();
    return t * t * (3 - 2 * t);
  }
}

/// Complementary weights for the original closed, half-open and open mouth
/// textures. The closed texture supplies the remaining weight.
({double half, double open}) avatarMouthWeights(double aperture) {
  final value = aperture.clamp(0.0, 1.0).toDouble();
  double smooth(double t) => t * t * (3 - 2 * t);
  if (value <= 0.5) return (half: smooth(value * 2), open: 0.0);
  final open = smooth((value - 0.5) * 2);
  return (half: 1 - open, open: open);
}
