import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'voice_playback.dart';

FrenchSpeechOutput createVoicePlayback() => _BrowserSpeechOutput();

class _BrowserSpeechOutput implements FrenchSpeechOutput {
  Completer<VoicePlaybackResult>? _active;
  web.SpeechSynthesisUtterance? _utterance;

  @override
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted, ValueChanged<VoicePlaybackCue>? onCue}) async {
    if (_active != null) return VoicePlaybackResult.cancelled;
    final playback = Completer<VoicePlaybackResult>();
    _active = playback;
    Timer? deadline;
    void finish(VoicePlaybackResult result) {
      if (identical(_active, playback) && !playback.isCompleted) playback.complete(result);
    }
    try {
      final synth = web.window.speechSynthesis;
      web.SpeechSynthesisVoice? frenchVoice() => preferredFrenchVoice(
        synth.getVoices().toDart, (voice) => voice.lang,
      );
      var voice = frenchVoice();
      // Browser voice inventories can populate asynchronously after page load.
      voice ??= await waitForFrenchVoice(
        frenchVoice,
        wait: () => Future.any<void>([
          Future<void>.delayed(const Duration(milliseconds: 200)),
          playback.future.then<void>((_) {}),
        ]),
        cancelled: () => playback.isCompleted,
      );
      if (playback.isCompleted) return await playback.future;
      if (voice == null) return VoicePlaybackResult.unavailable;
      if (synth.speaking || synth.pending) return VoicePlaybackResult.failed;
      final utterance = web.SpeechSynthesisUtterance(text)
        ..lang = voice.lang
        ..voice = voice;
      _utterance = utterance;
      var started = false;
      var paused = false;
      var lastBoundary = -1;
      bool active() => identical(_active, playback) && !playback.isCompleted && started;
      utterance.onstart = ((web.Event _) {
        if (!identical(_active, playback) || playback.isCompleted) return;
        deadline?.cancel();
        deadline = Timer(const Duration(minutes: 3), () => finish(VoicePlaybackResult.timedOut));
        started = true;
        onStarted?.call();
        if (onCue != null) {
          try { onCue(speechPlanCue(text)); } catch (_) { /* Optional animation hint. */ }
        }
      }).toJS;
      utterance.onboundary = ((web.SpeechSynthesisEvent event) {
        if (!active() || paused || onCue == null) return;
        try {
          if (event.name != 'word' && event.name.isNotEmpty) return;
          final start = event.charIndex;
          if (start <= lastBoundary) return;
          // Some browser engines omit charLength; the word can be inferred
          // from the supplied UTF-16 index without exposing its contents.
          int? length;
          try { length = event.charLength; } catch (_) { /* Optional on some engines. */ }
          final cue = wordBoundaryCue(text, start, end: length != null && length > 0 ? start + length : null);
          if (cue != null) {
            lastBoundary = start;
            onCue(cue);
          }
        } catch (_) { /* Optional animation timing must never interrupt playback. */ }
      }).toJS;
      utterance.onpause = ((web.Event _) {
        if (!active()) return;
        paused = true;
        onCue?.call(const VoicePlaybackCue.paused());
      }).toJS;
      utterance.onresume = ((web.Event _) {
        if (!active()) return;
        paused = false;
        onCue?.call(const VoicePlaybackCue.resumed());
      }).toJS;
      utterance.onend = ((web.Event _) => finish(VoicePlaybackResult.completed)).toJS;
      utterance.onerror = ((web.SpeechSynthesisErrorEvent event) {
        finish(switch (event.error) {
          'not-allowed' => VoicePlaybackResult.blocked,
          'canceled' || 'interrupted' => VoicePlaybackResult.cancelled,
          'language-unavailable' || 'voice-unavailable' => VoicePlaybackResult.unavailable,
          _ => VoicePlaybackResult.failed,
        });
      }).toJS;
      deadline = Timer(const Duration(seconds: 15), () => finish(VoicePlaybackResult.timedOut));
      synth.speak(utterance);
      final result = await playback.future;
      if (result == VoicePlaybackResult.timedOut && identical(_active, playback)) synth.cancel();
      return result;
    } catch (_) {
      return playback.isCompleted ? await playback.future : VoicePlaybackResult.failed;
    } finally {
      deadline?.cancel();
      if (identical(_active, playback)) {
        _detach();
        _active = null;
      }
    }
  }

  void _detach() {
    final utterance = _utterance;
    if (utterance != null) {
      utterance.onstart = null;
      utterance.onend = null;
      utterance.onerror = null;
      utterance.onboundary = null;
      utterance.onpause = null;
      utterance.onresume = null;
    }
    _utterance = null;
  }

  @override
  Future<void> stop() async {
    final playback = _active;
    if (playback == null) return;
    final queued = _utterance != null;
    _detach();
    _active = null;
    if (!playback.isCompleted) playback.complete(VoicePlaybackResult.cancelled);
    if (queued) web.window.speechSynthesis.cancel();
  }
}
