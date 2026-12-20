import 'package:flutter/foundation.dart';

enum VoicePlaybackResult { completed, cancelled, blocked, unavailable, failed, timedOut }

enum VoicePlaybackCueKind { word, plan, paused, resumed }

/// Coarse visual categories inferred from French spelling, with no raw text.
enum FrenchViseme { closed, narrow, rounded, spread, open, neutral, pause }

/// Timing hints only. Speech text is never forwarded with an animation cue.
@immutable
class VoicePlaybackCue {
  const VoicePlaybackCue.word({required this.characters, this.pauseAfter = false, this.visemes = const []}) : kind = VoicePlaybackCueKind.word;
  const VoicePlaybackCue.plan(this.visemes) : kind = VoicePlaybackCueKind.plan, characters = 0, pauseAfter = false;
  const VoicePlaybackCue.paused() : kind = VoicePlaybackCueKind.paused, characters = 0, pauseAfter = false, visemes = const [];
  const VoicePlaybackCue.resumed() : kind = VoicePlaybackCueKind.resumed, characters = 0, pauseAfter = false, visemes = const [];
  final VoicePlaybackCueKind kind;
  final int characters;
  final bool pauseAfter;
  final List<FrenchViseme> visemes;
}

final _spokenWord = RegExp(r"[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*", unicode: true);
final _pausePunctuation = RegExp(r'\s*[,;:.!?…\r\n]');

/// Android <26 can emit a synthetic range spanning the entire utterance;
/// reject multiword ranges. Web engines may omit a word's character length.
VoicePlaybackCue? wordBoundaryCue(String text, int start, {int? end}) {
  if (start < 0 || start >= text.length || (end != null && (end <= start || end > text.length))) return null;
  final word = _spokenWord.matchAsPrefix(text, start);
  if (word == null) return null;
  if (end != null && end > word.end && _spokenWord.hasMatch(text.substring(word.end, end))) return null;
  return VoicePlaybackCue.word(
    characters: (word.end - start).clamp(1, 24).toInt(),
    pauseAfter: _pausePunctuation.matchAsPrefix(text, word.end) != null,
    visemes: List.unmodifiable(frenchVisemes(word.group(0)!)),
  );
}

// Approximate spelling groups only. French liaison, silent endings, names and
// numbers can differ from pronunciation. No phoneme timestamps are available.
List<FrenchViseme> frenchVisemes(String word) {
  final input = word.toLowerCase();
  final result = <FrenchViseme>[];
  var index = 0;
  while (index < input.length && index < 24) {
    final rest = input.substring(index);
    final group = _frenchGroups.matchAsPrefix(rest)?.group(0) ?? rest[0];
    index += group.length;
    if (group == "'" || group == '\u2019' || group == '-') continue;
    if (index == input.length && result.isNotEmpty && (group == 'e' || group == 's' || group == 'x')) continue;
    if (group == 'oi') {
      result.addAll([FrenchViseme.rounded, FrenchViseme.open]);
      continue;
    }
    result.add(switch (group) {
      'm' || 'b' || 'p' => FrenchViseme.closed,
      'ou' || 'o' || 'ô' || 'u' || 'û' || 'au' || 'eau' || 'eu' || 'œu' || 'on' => FrenchViseme.rounded,
      'a' || 'â' || 'à' || 'an' || 'en' => FrenchViseme.open,
      'i' || 'î' || 'ï' || 'y' || 'é' || 'è' || 'ê' || 'ai' || 'ei' || 'in' || 'ain' || 'ein' => FrenchViseme.spread,
      'f' || 'v' || 's' || 'z' || 'ch' || 'j' || 'ph' || 't' || 'd' || 'qu' => FrenchViseme.narrow,
      _ => FrenchViseme.neutral,
    });
  }
  return result;
}

final _frenchGroups = RegExp('eau|ain|ein|œu|ou|au|eu|oi|on|an|en|in|ai|ei|ch|ph|qu');

/// Bounded, non-repeating fallback for engines that do not emit boundaries.
/// A real word event supersedes it immediately.
VoicePlaybackCue speechPlanCue(String text) {
  final plan = <FrenchViseme>[];
  for (final word in _spokenWord.allMatches(text)) {
    plan.addAll(frenchVisemes(word.group(0)!));
    if (_pausePunctuation.matchAsPrefix(text, word.end) != null) {
      plan.addAll(const [FrenchViseme.pause, FrenchViseme.pause]);
    }
    if (plan.length >= 2048) break;
  }
  return VoicePlaybackCue.plan(List.unmodifiable(plan.take(2048)));
}

abstract interface class FrenchSpeechOutput {
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted, ValueChanged<VoicePlaybackCue>? onCue});
  Future<void> stop();
}

T? preferredFrenchVoice<T>(Iterable<T> voices, String Function(T) locale) {
  T? fallback;
  for (final voice in voices) {
    final language = locale(voice).toLowerCase().replaceAll('_', '-');
    if (language == 'fr-fr') return voice;
    if (language == 'fr' || language.startsWith('fr-')) fallback ??= voice;
  }
  return fallback;
}

Future<T?> waitForFrenchVoice<T>(
  T? Function() discover, {
  required Future<void> Function() wait,
  required bool Function() cancelled,
  int attempts = 10,
}) async {
  for (var attempt = 0; attempt < attempts && !cancelled(); attempt++) {
    await wait();
    if (cancelled()) return null;
    final voice = discover();
    if (voice != null) return voice;
  }
  return null;
}
