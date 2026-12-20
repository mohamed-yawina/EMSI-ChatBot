import 'package:flutter/foundation.dart';

enum VoicePlaybackResult { completed, cancelled, blocked, unavailable, failed, timedOut }

abstract interface class FrenchSpeechOutput {
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted});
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
