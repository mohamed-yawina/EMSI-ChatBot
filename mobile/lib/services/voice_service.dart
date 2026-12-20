import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract class ChatVoiceService {
  bool get supported;
  Future<void> listen({
    required ValueChanged<String> onText,
    required VoidCallback onDone,
    required ValueChanged<String> onError,
    VoidCallback? onStarted,
  });
  Future<void> cancel();
  Future<void> speak(String text, {VoidCallback? onStarted});
  Future<void> stopSpeaking();
}

class PlatformChatVoiceService implements ChatVoiceService {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  VoidCallback? _done;
  ValueChanged<String>? _error;
  VoidCallback? _started;
  Completer<bool>? _playback;
  int _session = 0;
  int _speechSession = 0;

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
  Future<void> speak(String text, {VoidCallback? onStarted}) async {
    if (!supported) throw StateError('Lecture vocale indisponible.');
    final session = ++_speechSession;
    final language = await _tts.isLanguageAvailable('fr-FR') == true
        ? 'fr-FR'
        : 'fr';
    if (await _tts.isLanguageAvailable(language) != true) {
      throw StateError('Voix française indisponible.');
    }
    await _tts.setLanguage(language);
    // Use platform completion/error events because Web can leave its
    // awaitSpeakCompletion future unresolved when synthesis fails.
    await _tts.awaitSpeakCompletion(false);
    if (session != _speechSession) return;
    final playback = Completer<bool>();
    _playback = playback;
    var started = false;
    void finish(bool success) {
      if (session == _speechSession && !playback.isCompleted) playback.complete(success);
    }
    _tts.setStartHandler(() {
      if (session != _speechSession || playback.isCompleted) return;
      started = true;
      onStarted?.call();
    });
    _tts.setCompletionHandler(() { if (started) finish(true); });
    _tts.setErrorHandler((_) => finish(false));
    _tts.setCancelHandler(() => finish(false));
    try {
      final result = await _tts.speak(text).timeout(const Duration(seconds: 15));
      if (result == 0 || result == false) finish(false);
      final completed = await playback.future.timeout(const Duration(minutes: 3), onTimeout: () => false);
      if (session == _speechSession && !completed) {
        await stopSpeaking();
        throw StateError('Lecture vocale interrompue ou indisponible.');
      }
    } finally {
      if (identical(_playback, playback)) _playback = null;
    }
  }

  @override
  Future<void> stopSpeaking() async {
    _speechSession++;
    final playback = _playback;
    _playback = null;
    try {
      if (supported) await _tts.stop();
    } finally {
      if (playback != null && !playback.isCompleted) playback.complete(false);
    }
  }
}
