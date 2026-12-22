import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'voice_playback.dart';
import 'voice_playback_native.dart'
    if (dart.library.js_interop) 'voice_playback_web.dart' as platform;

export 'voice_playback.dart';

abstract class ChatVoiceService {
  bool get supported;
  Future<void> listen({
    required ValueChanged<String> onText,
    required VoidCallback onDone,
    required ValueChanged<String> onError,
    VoidCallback? onStarted,
  });
  Future<void> cancel();
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted, ValueChanged<VoicePlaybackCue>? onCue});
  Future<void> stopSpeaking();
}

class PlatformChatVoiceService implements ChatVoiceService {
  final SpeechToText _speech = SpeechToText();
  final FrenchSpeechOutput _output = platform.createVoicePlayback();
  VoidCallback? _done;
  ValueChanged<String>? _error;
  VoidCallback? _started;
  int _session = 0;

  @override
  bool get supported =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> listen({
    required ValueChanged<String> onText,
    required VoidCallback onDone,
    required ValueChanged<String> onError,
    VoidCallback? onStarted,
  }) async {
    if (!supported) throw StateError('Reconnaissance vocale indisponible.');
    final session = ++_session;
    _done = onDone;
    _error = onError;
    _started = onStarted;
    final ready = await _speech.initialize(
      onStatus: (status) {
        if (status == SpeechToText.listeningStatus) _started?.call();
        if (status == SpeechToText.doneStatus) {
          final done = _done;
          _done = null;
          _started = null;
          _error = null;
          done?.call();
        }
      },
      onError: (_) => _error?.call(
        'Microphone indisponible ou reconnaissance interrompue.',
      ),
      options: [SpeechToText.androidNoBluetooth],
    );
    if (session != _session) return;
    if (!ready) {
      throw StateError('Microphone refusé ou reconnaissance indisponible.');
    }
    final locales = kIsWeb ? <LocaleName>[] : await _speech.locales();
    if (session != _session) return;
    final french = locales
        .where((locale) => locale.localeId.toLowerCase().startsWith('fr'))
        .toList();
    if (!kIsWeb && french.isEmpty) {
      throw StateError('Reconnaissance française indisponible.');
    }
    final locale = kIsWeb
        ? 'fr-FR'
        : french
              .firstWhere(
                (item) =>
                    item.localeId.toLowerCase().replaceAll('_', '-') == 'fr-fr',
                orElse: () => french.first,
              )
              .localeId;
    await _speech.listen(
      onResult: (result) {
        if (session == _session) onText(result.recognizedWords);
      },
      listenOptions: SpeechListenOptions(
        localeId: locale,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        listenFor: const Duration(seconds: 45),
        pauseFor: const Duration(seconds: 4),
      ),
    );
    if (session != _session) await _speech.cancel();
  }

  @override
  Future<void> cancel() async {
    _session++;
    _done = null;
    _error = null;
    _started = null;
    if (supported) await _speech.cancel();
  }

  @override
  Future<VoicePlaybackResult> speak(String text, {VoidCallback? onStarted, ValueChanged<VoicePlaybackCue>? onCue}) async {
    if (!supported) return VoicePlaybackResult.unavailable;
    return _output.speak(text, onStarted: onStarted, onCue: onCue);
  }

  @override
  Future<void> stopSpeaking() => _output.stop();
}
