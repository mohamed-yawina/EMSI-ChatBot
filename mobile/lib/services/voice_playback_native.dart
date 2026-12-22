import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'voice_playback.dart';

FrenchSpeechOutput createVoicePlayback() => _NativeSpeechOutput();

class _NativeSpeechOutput implements FrenchSpeechOutput {
  final FlutterTts _tts = FlutterTts();
  Completer<VoicePlaybackResult>? _active;
  Future<void>? _stopping;
  bool _queued = false;

  @override
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted, ValueChanged<VoicePlaybackCue>? onCue}) async {
    if (_active != null || _stopping != null) return VoicePlaybackResult.cancelled;
    final playback = Completer<VoicePlaybackResult>();
    _active = playback;
    Timer? startupDeadline;
    bool cancelled() => playback.isCompleted;
    void finish(VoicePlaybackResult result) {
      if (identical(_active, playback) && !playback.isCompleted) playback.complete(result);
    }
    try {
      final voices = await _tts.getVoices;
      if (cancelled()) return await playback.future;
      final voice = preferredFrenchVoice<Map<dynamic, dynamic>>(
        voices is List ? voices.whereType<Map<dynamic, dynamic>>() : const [],
        (voice) => voice['locale']?.toString() ?? '',
      );
      final languages = voice == null ? await _tts.getLanguages : null;
      if (cancelled()) return await playback.future;
      var language = voice?['locale']?.toString() ?? preferredFrenchVoice<String>(
        languages is List ? languages.whereType<String>() : const [], (language) => language,
      );
      if (language == null) {
        for (final locale in ['fr-FR', 'fr']) {
          if (await _tts.isLanguageAvailable(locale) == true) {
            language = locale;
            break;
          }
        }
      }
      if (cancelled()) return await playback.future;
      if (language == null) return VoicePlaybackResult.unavailable;
      final selected = await _tts.setLanguage(language);
      if (cancelled()) return await playback.future;
      if (selected == 0 || selected == false) return VoicePlaybackResult.unavailable;
      if (voice != null && voice['name'] is String) {
        await _tts.setVoice({'name': voice['name'] as String, 'locale': language});
      }
      if (cancelled()) return await playback.future;
      await _tts.awaitSpeakCompletion(false);
      if (cancelled()) return await playback.future;
      var started = false;
      var paused = false;
      var lastBoundary = -1;
      bool active() => identical(_active, playback) && !cancelled() && started;
      _tts.setStartHandler(() {
        if (identical(_active, playback) && !cancelled()) {
          started = true;
          startupDeadline?.cancel();
          onStarted?.call();
          if (onCue != null) {
            try { onCue(speechPlanCue(text)); } catch (_) { /* Optional animation hint. */ }
          }
        }
      });
      _tts.setCompletionHandler(() {
        if (started) finish(VoicePlaybackResult.completed);
      });
      _tts.setProgressHandler((spokenText, start, end, _) {
        if (!active() || paused || spokenText != text || start <= lastBoundary || onCue == null) return;
        try {
          final cue = wordBoundaryCue(text, start, end: end);
          if (cue != null) {
            lastBoundary = start;
            onCue(cue);
          }
        } catch (_) { /* Optional animation timing must not interrupt playback. */ }
      });
      _tts.setPauseHandler(() {
        if (!active()) return;
        paused = true;
        onCue?.call(const VoicePlaybackCue.paused());
      });
      _tts.setContinueHandler(() {
        if (!active()) return;
        paused = false;
        onCue?.call(const VoicePlaybackCue.resumed());
      });
      _tts.setCancelHandler(() => finish(VoicePlaybackResult.cancelled));
      _tts.setErrorHandler((_) => finish(VoicePlaybackResult.failed));
      _queued = true;
      startupDeadline = Timer(const Duration(seconds: 15), () => finish(VoicePlaybackResult.timedOut));
      final result = await _tts.speak(text).timeout(const Duration(seconds: 15));
      if (result == 0 || result == false) finish(VoicePlaybackResult.failed);
      final outcome = await playback.future.timeout(const Duration(minutes: 3), onTimeout: () => VoicePlaybackResult.timedOut);
      if (outcome == VoicePlaybackResult.timedOut) await stop();
      return outcome;
    } on TimeoutException {
      await stop();
      return VoicePlaybackResult.timedOut;
    } catch (_) {
      return cancelled() ? await playback.future : VoicePlaybackResult.failed;
    } finally {
      startupDeadline?.cancel();
      if (identical(_active, playback)) {
        _tts.setProgressHandler((_, _, _, _) {});
        _tts.setPauseHandler(() {});
        _tts.setContinueHandler(() {});
        _active = null;
        _queued = false;
      }
    }
  }

  @override
  Future<void> stop() async {
    if (_stopping != null) return _stopping!;
    final playback = _active;
    if (playback == null) return;
    if (!playback.isCompleted) playback.complete(VoicePlaybackResult.cancelled);
    if (!_queued) return;
    final stopping = _tts.stop().then<void>((_) {});
    _stopping = stopping;
    try {
      await stopping;
    } finally {
      _stopping = null;
    }
  }
}
