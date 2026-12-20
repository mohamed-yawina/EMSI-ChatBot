import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../services/voice_playback.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/avatar_relief.dart';
import '../widgets/avatar_renderer.dart';
import '../widgets/avatar_lip_sync.dart';
import '../widgets/avatar_body_motion.dart';
import '../widgets/avatar_depth_lighting.dart';

export '../widgets/avatar_renderer.dart';

class VoiceAvatarScreen extends StatefulWidget {
  const VoiceAvatarScreen({
    super.key,
    required this.phase,
    required this.controller,
    required this.messages,
    required this.voiceSupported,
    required this.onMicrophone,
    required this.onStop,
    required this.onSend,
    required this.onRead,
    required this.onClose,
    this.error,
    this.onRetryPlayback,
    this.speaking,
    this.speechCue,
    this.greeting = 'Bonjour !',
    this.audioStarting = false,
    this.autoSpeak = true,
    this.continuous = false,
    this.authenticated = true,
    this.onAutoSpeakChanged,
    this.onContinuousChanged,
  });

  final VoiceAvatarPhase phase;
  final TextEditingController controller;
  final List<ChatMessage> messages;
  final bool voiceSupported;
  final VoidCallback onMicrophone;
  final VoidCallback onStop;
  final VoidCallback onSend;
  final ValueChanged<ChatMessage> onRead;
  final VoidCallback onClose;
  final String? error;
  final VoidCallback? onRetryPlayback;
  final ChatMessage? speaking;
  final VoicePlaybackCue? speechCue;
  final String greeting;
  final bool audioStarting;
  final bool autoSpeak;
  final bool continuous;
  final bool authenticated;
  final ValueChanged<bool>? onAutoSpeakChanged;
  final ValueChanged<bool>? onContinuousChanged;

  @override
  State<VoiceAvatarScreen> createState() => _VoiceAvatarScreenState();
}

class _VoiceAvatarScreenState extends State<VoiceAvatarScreen> {
  final _portraitKey = GlobalKey();
  final _transcriptStorage = PageStorageBucket();
  bool _immersive = false;
  void _exitOrClose() {
    if (_immersive) {
      setState(() => _immersive = false);
    } else {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final VoiceAvatarScreen(
      :phase, :controller, :messages, :voiceSupported, :onMicrophone, :onStop,
      :onSend, :onRead, :error, :onRetryPlayback, :speaking, :greeting,
      :audioStarting, :autoSpeak, :continuous, :authenticated,
      :onAutoSpeakChanged, :onContinuousChanged,
    ) = widget;
    final thinking = phase == VoiceAvatarPhase.thinking;
    final listening = phase == VoiceAvatarPhase.listening;
    final playing = phase == VoiceAvatarPhase.speaking;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = switch (phase) {
      VoiceAvatarPhase.idle => 'Prêt à vous écouter',
      VoiceAvatarPhase.listening => 'Écoute en cours',
      VoiceAvatarPhase.thinking => 'Recherche documentaire en cours',
      VoiceAvatarPhase.speaking => widget.speechCue?.kind == VoicePlaybackCueKind.paused ? 'Lecture en pause' : 'Lecture en cours',
      VoiceAvatarPhase.error => 'Une erreur est survenue',
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _exitOrClose(); },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: _immersive ? 'Quitter le plein écran' : 'Retour au chat', onPressed: _exitOrClose, icon: Icon(_immersive ? Icons.fullscreen_exit : Icons.arrow_back)),
          title: const Text('Assistant vocal'),
          actions: [
            if (!_immersive) IconButton(
              key: const ValueKey('avatar-fullscreen'),
              tooltip: 'Plein écran',
              onPressed: () => setState(() => _immersive = true),
              icon: const Icon(Icons.fullscreen),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: _immersive ? double.infinity : 1440),
              child: LayoutBuilder(builder: (context, constraints) {
                final wide = constraints.maxWidth >= 850;
                final short = constraints.maxHeight < 430;
                final inset = wide ? 20.0 : 10.0;
                final transcript = PageStorage(bucket: _transcriptStorage, child: Card(
                  key: const PageStorageKey('avatar-transcript'),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Conversation', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                  Expanded(child: ListView.builder(key: const ValueKey('avatar-conversation-scroll'), reverse: true,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    itemCount: messages.isEmpty ? 1 : messages.length,
                    itemBuilder: (context, index) {
                      if (messages.isEmpty) return Padding(padding: const EdgeInsets.all(12), child: Text('Posez votre question sur la brochure EMSI.', style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)));
                      final message = messages[messages.length - 1 - index];
                      return ChatMessageBubble(message: message, speaking: speaking == message,
                        onRead: authenticated && voiceSupported && !thinking && !message.isUser && !message.isError && (speaking == null || speaking == message) ? () => onRead(message) : null);
                    },
                  )),
                ])));
                Widget stage({required bool compact}) => _AvatarStage(
                  phase: phase, greeting: greeting, status: audioStarting ? 'Préparation audio…' : status,
                  compact: compact, portraitKey: _portraitKey,
                  speechCue: widget.speechCue,
                );
                final controls = Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (error != null) Semantics(liveRegion: true, child: Text(error, textAlign: TextAlign.center, style: TextStyle(color: colors.error))),
                if (onRetryPlayback != null) TextButton.icon(
                  onPressed: onRetryPlayback,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Lire la réponse maintenant'),
                ),
                if (!voiceSupported) const Text('Audio indisponible sur cette plateforme. Vous pouvez saisir votre question.', textAlign: TextAlign.center),
                if (authenticated) TextField(
                  controller: controller,
                  enabled: authenticated && !thinking,
                  minLines: 1,
                  maxLines: 3,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.4, color: theme.colorScheme.onSurface),
                  onChanged: (_) { if (listening || audioStarting || continuous) onStop(); },
                  decoration: const InputDecoration(labelText: 'Votre question', hintText: 'Dictez ou saisissez votre question', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.primary, foregroundColor: theme.colorScheme.onPrimary), onPressed: authenticated && voiceSupported && !thinking && !playing && !listening && !audioStarting ? onMicrophone : null, icon: const Icon(Icons.mic, size: 26), label: const Text('Dicter')),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.primary), onPressed: listening || playing || audioStarting || (thinking && onAutoSpeakChanged != null) || continuous ? onStop : null, icon: const Icon(Icons.stop), label: const Text('Arrêter audio')),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) => FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.secondaryContainer, foregroundColor: theme.colorScheme.onSecondaryContainer), onPressed: !authenticated || thinking || value.text.trim().isEmpty ? null : onSend, icon: const Icon(Icons.send), label: const Text('Envoyer')),
                  ),
                ]),
                if (onAutoSpeakChanged != null || onContinuousChanged != null) Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4, children: [
                  if (onContinuousChanged != null) Tooltip(message: 'Envoie la dictée terminée et réécoute après la réponse. Arrêter audio désactive ce mode.', child: FilterChip(label: const Text('Conversation continue'), selected: continuous, onSelected: authenticated && voiceSupported && (!thinking || continuous) ? onContinuousChanged : null)),
                  if (onAutoSpeakChanged != null) FilterChip(label: const Text('Lire automatiquement les réponses'), selected: autoSpeak, onSelected: authenticated && voiceSupported ? onAutoSpeakChanged : null),
                ]),
                ])));
                return Padding(padding: EdgeInsets.all(inset), child: Column(children: [
                  Expanded(child: LayoutBuilder(builder: (context, area) {
                    if (_immersive) {
                      return stage(compact: area.maxHeight < 180);
                    }
                    if (wide) {
                      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(flex: 4, child: stage(compact: area.maxHeight < 180)), const SizedBox(width: 16), Expanded(flex: 6, child: transcript),
                      ]);
                    }
                    final stageHeight = math.min(area.maxHeight * (short ? 0.48 : 0.54), short ? 112.0 : 340.0);
                    return Column(children: [SizedBox(height: stageHeight, width: double.infinity, child: stage(compact: stageHeight < 180)), const SizedBox(height: 8), Expanded(child: transcript)]);
                  })),
                  const SizedBox(height: 8),
                  ConstrainedBox(constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * (short ? 0.47 : 0.40),
                    maxWidth: _immersive ? 860 : double.infinity,
                  ), child: SingleChildScrollView(child: controls)),
                ]));
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarStage extends StatelessWidget {
  const _AvatarStage({required this.phase, required this.greeting, required this.status, required this.compact, required this.portraitKey, this.speechCue});
  final VoiceAvatarPhase phase;
  final String greeting;
  final String status;
  final bool compact;
  final Key portraitKey;
  final VoicePlaybackCue? speechCue;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final portrait = HumanAvatarPortrait(key: portraitKey, phase: phase, advancedDepth: true, reliefDepth: true, speechCue: speechCue);
    final identity = Column(mainAxisSize: MainAxisSize.min, children: [
      Text('EMSI ChatBot', textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(color: colors.primary, fontWeight: FontWeight.w800)),
      if (!compact) Text(greeting, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
    ]);
    final statusBadge = Semantics(liveRegion: true, child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(color: phase == VoiceAvatarPhase.error ? colors.errorContainer : colors.primaryContainer, borderRadius: BorderRadius.circular(24)),
      child: Text(status, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, color: phase == VoiceAvatarPhase.error ? colors.onErrorContainer : colors.onPrimaryContainer)),
    ));
    return Card(clipBehavior: Clip.antiAlias, child: DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
        colors.surface,
        Color.alphaBlend(colors.primary.withValues(alpha: theme.brightness == Brightness.dark ? 0.075 : 0.035), colors.surfaceContainerLow),
      ])),
      child: compact ? Row(children: [
        Expanded(flex: 2, child: portrait),
        Expanded(flex: 3, child: Padding(padding: const EdgeInsets.all(4), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [identity, statusBadge])))),
      ]) : Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 8), child: Column(children: [
        identity,
        Expanded(child: portrait),
        const SizedBox(height: 4), statusBadge,
      ])),
    ));
  }
}

enum HumanAvatarFrame {
  idle, blinking, listening, thinking, speakingClosed, speakingHalf, speakingOpen, error;

  String get asset => 'assets/avatar/${switch (this) {
    HumanAvatarFrame.speakingClosed => 'speaking_closed',
    HumanAvatarFrame.speakingHalf => 'speaking_half',
    HumanAvatarFrame.speakingOpen => 'speaking_open',
    _ => name,
  }}.png';
}

HumanAvatarFrame humanAvatarFrame(VoiceAvatarPhase phase, double progress, {required bool reducedMotion}) => switch (phase) {
  VoiceAvatarPhase.idle => !reducedMotion && progress > 0.835 && progress < 0.875 ? HumanAvatarFrame.blinking : HumanAvatarFrame.idle,
  VoiceAvatarPhase.listening => HumanAvatarFrame.listening,
  VoiceAvatarPhase.thinking => HumanAvatarFrame.thinking,
  VoiceAvatarPhase.speaking => reducedMotion ? HumanAvatarFrame.speakingClosed : const [HumanAvatarFrame.speakingClosed, HumanAvatarFrame.speakingHalf, HumanAvatarFrame.speakingOpen, HumanAvatarFrame.speakingHalf][(progress * 24).floor() % 4],
  VoiceAvatarPhase.error => HumanAvatarFrame.error,
};

/// Irregular, bounded idle blink cadence. No additional timer or ticker is
/// needed; the caller uses elapsed active animation time.
double avatarIdleBlinkAmount(double seconds, {bool reducedMotion = false}) {
  if (reducedMotion || !seconds.isFinite || seconds < 0) return 0;
  final time = seconds % 24.0;
  final cycle = (seconds / 24).floor();
  for (final anchor in const [2.65, 6.45, 9.18, 9.55, 14.4, 18.65, 22.6]) {
    // Keep paired blinks close while avoiding an identical schedule each cycle.
    final slot = anchor >= 9 && anchor < 10 ? 9.0 : anchor;
    final start = anchor + (cycle == 0 ? 0 : 0.38 * math.sin(cycle * 1.73 + slot * 0.61));
    final elapsed = time - start;
    if (elapsed < 0 || elapsed >= 0.20) continue;
    if (elapsed < 0.055) return Curves.easeInOut.transform(elapsed / 0.055);
    if (elapsed < 0.105) return 1;
    return 1 - Curves.easeInOut.transform(((elapsed - 0.105) / 0.095).clamp(0.0, 1.0).toDouble());
  }
  return 0;
}

double avatarJawAmount(HumanAvatarFrame frame) => switch (frame) {
  HumanAvatarFrame.speakingOpen => 1.0,
  HumanAvatarFrame.speakingHalf => 0.45,
  _ => 0.0,
};

/// A rhythmic mouth animation for actual playback. The service supplies no
/// phoneme or audio timing data; these poses select original mouth textures.
({HumanAvatarFrame current, HumanAvatarFrame previous, double blend}) humanAvatarSpeechPose(double progress) {
  const closed = HumanAvatarFrame.speakingClosed;
  const half = HumanAvatarFrame.speakingHalf;
  const open = HumanAvatarFrame.speakingOpen;
  const beats = <(int, HumanAvatarFrame)>[
    (0, closed), (120, half), (260, open), (420, half), (550, closed),
    (760, half), (900, open), (1020, half), (1190, open), (1340, half),
    (1480, closed), (1750, half), (1900, open), (2080, half), (2210, closed),
    (2300, half), (2430, open), (2600, half), (2750, closed),
    (3020, half), (3180, open), (3280, half), (3450, open),
    (3600, half), (3800, closed),
  ];
  final elapsed = (progress.clamp(0.0, 1.0) * 4000).floor() % 4000;
  var beat = 0;
  for (var i = 1; i < beats.length; i++) {
    if (elapsed < beats[i].$1) break;
    beat = i;
  }
  final current = beats[beat].$2;
  final previous = beat == 0 ? closed : beats[beat - 1].$2;
  final transitionMs = avatarJawAmount(current) > avatarJawAmount(previous) ? 70 : 80;
  final blend = Curves.easeInOut.transform(((elapsed - beats[beat].$1) / transitionMs).clamp(0.0, 1.0).toDouble());
  return (current: current, previous: previous, blend: blend);
}

class HumanAvatarPortrait extends StatefulWidget {
  const HumanAvatarPortrait({super.key, required this.phase, this.imageProvider, this.advancedDepth = true, this.reliefDepth = false, this.speechCue});
  final VoiceAvatarPhase phase;
  final ImageProvider<Object> Function(String asset)? imageProvider;
  final bool advancedDepth;
  final bool reliefDepth;
  final VoicePlaybackCue? speechCue;

  @override
  State<HumanAvatarPortrait> createState() => _HumanAvatarPortraitState();
}

class _HumanAvatarPortraitState extends State<HumanAvatarPortrait> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _motion = AnimationController(vsync: this, duration: const Duration(seconds: 4))
    ..addListener(_easePointer);
  late final AnimationController _expression = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 180), value: 1,
  );
  late final Listenable _animation = Listenable.merge([_motion, _expression]);
  final _frames = <HumanAvatarFrame, ImageInfo>{};
  final _subscriptions = <(ImageStream, ImageStreamListener)>[];
  HumanAvatarFrame? _previousFrame;
  Map<HumanAvatarFrame, double> _outgoingExpression = const {};
  AvatarFaceMotion _lastFaceMotion = const AvatarFaceMotion();
  AvatarFaceMotion _outgoingFaceMotion = const AvatarFaceMotion();
  double _lastIdleBlink = 0;
  double _outgoingIdleBlink = 0;
  _AvatarPose _previousPose = const _AvatarPose(1, 0, 0, 0, 0);
  Offset _pointer = Offset.zero;
  Offset _pointerTarget = Offset.zero;
  Duration? _lastMotionElapsed;
  double _facialElapsed = 0;
  double _speechElapsed = 0;
  final _lipSync = AvatarLipSync();
  final _bodyMotion = AvatarBodyMotion();
  AvatarBodyPose _errorEntryPose = const AvatarBodyPose();
  Offset _errorEntryPointer = Offset.zero;
  bool _loadingStarted = false;
  final _failedFrames = <HumanAvatarFrame>{};
  bool _reducedMotion = false;
  bool _reliefFailed = false;
  final _textureCache = AvatarReliefTextureCache();
  final _geometryCache = AvatarReliefGeometryCache();
  double _renderElapsed = 0;
  bool _tickerEnabled = true;
  bool _foreground = true;
  bool _suspended = false;
  final _suspendedSpeech = Stopwatch();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (widget.phase == VoiceAvatarPhase.speaking) {
      _lipSync.start();
      final cue = widget.speechCue;
      if (cue != null) _lipSync.accept(cue, 0);
    }
  }

  void _fallbackFromRelief() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_reliefFailed) {
        _textureCache.dispose();
        _geometryCache.clear();
        setState(() => _reliefFailed = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasReduced = _reducedMotion;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (wasReduced != _reducedMotion) {
      _geometryCache.clear();
      _textureCache.clearTransient();
    }
    if (_reducedMotion) {
      _lipSync.stop();
    } else if (wasReduced && widget.phase == VoiceAvatarPhase.speaking) {
      _speechElapsed = 0;
      _lipSync.start();
      if (widget.speechCue?.kind == VoicePlaybackCueKind.paused) {
        _lipSync.accept(const VoicePlaybackCue.paused(), 0);
      }
    }
    _syncAnimation();
    if (!_loadingStarted) {
      _loadingStarted = true;
      _precacheFrames(createLocalImageConfiguration(context));
    }
  }

  @override
  void didUpdateWidget(covariant HumanAvatarPortrait oldWidget) {
    super.didUpdateWidget(oldWidget);
    final phaseChanged = oldWidget.phase != widget.phase;
    if (phaseChanged || oldWidget.advancedDepth != widget.advancedDepth) {
      _geometryCache.clear();
      final time = _motion.value;
      final blend = Curves.easeInOut.transform(_expression.value);
      final oldFrame = oldWidget.reliefDepth && oldWidget.advancedDepth
        ? _reliefFrame(oldWidget.phase) : _frameFor(oldWidget.phase, time, advanced: oldWidget.advancedDepth);
      _outgoingExpression = avatarExpressionWeights(_outgoingExpression, oldFrame, blend);
      if (oldFrame == HumanAvatarFrame.idle) _outgoingIdleBlink = _lastIdleBlink;
      if (!_outgoingExpression.containsKey(HumanAvatarFrame.idle)) _outgoingIdleBlink = 0;
      // Speech cancellation closes the mouth immediately, while gaze/brow
      // retain their currently visible values through the phase transition.
      _outgoingFaceMotion = AvatarFaceMotion(gaze: _lastFaceMotion.gaze, brow: _lastFaceMotion.brow);
      if (phaseChanged) {
        if (widget.phase == VoiceAvatarPhase.error) {
          _errorEntryPose = _bodyMotion.pose;
          _errorEntryPointer = _pointer;
        } else if (oldWidget.phase == VoiceAvatarPhase.error) {
          _bodyMotion.seed(AvatarBodyPose.interpolate(_errorEntryPose, const AvatarBodyPose(), blend));
          _pointer = Offset.lerp(_errorEntryPointer, Offset.zero, blend)!;
        }
        _bodyMotion.changePhase(widget.phase);
      }
      _previousPose = _AvatarPose.interpolate(_previousPose, _AvatarPose.forPhase(oldWidget.phase, time), blend);
      if (_previousFrame == null || blend >= 0.5) {
        _previousFrame = _frameFor(oldWidget.phase, time, advanced: oldWidget.advancedDepth);
        if (oldWidget.reliefDepth && oldWidget.advancedDepth) {
          if (oldWidget.phase == VoiceAvatarPhase.speaking) _previousFrame = HumanAvatarFrame.speakingClosed;
          if (oldWidget.phase == VoiceAvatarPhase.idle) _previousFrame = HumanAvatarFrame.idle;
        }
      }
      if (!_reducedMotion && _frames.length == HumanAvatarFrame.values.length) {
        _expression.duration = Duration(milliseconds: widget.reliefDepth ? 130 : 180);
        if (_suspended) {
          _expression.value = 0;
        } else {
          _expression.forward(from: 0);
        }
      }
      if (phaseChanged && !widget.reliefDepth) _facialElapsed = 0;
      if (phaseChanged && widget.phase == VoiceAvatarPhase.speaking) _motion.value = 0;
      _syncAnimation();
    }
    if (phaseChanged) {
      _speechElapsed = 0;
      _suspendedSpeech.reset();
      if (widget.phase == VoiceAvatarPhase.speaking && !_reducedMotion) {
        _lipSync.start();
      } else {
        _lipSync.stop();
      }
    }
    final cue = widget.speechCue;
    if (!_reducedMotion && widget.phase == VoiceAvatarPhase.speaking && cue != null &&
        (phaseChanged || !identical(cue, oldWidget.speechCue))) {
      _advanceSuspendedSpeech();
      _lipSync.accept(cue, _speechElapsed);
      if (!_suspended || cue.kind == VoicePlaybackCueKind.paused) _geometryCache.clear();
    }
    _updateSuspendedSpeech();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncAnimation();
  }

  void _advanceSuspendedSpeech() {
    if (_suspendedSpeech.isRunning) {
      _speechElapsed += _suspendedSpeech.elapsedMicroseconds / 1000000;
      _suspendedSpeech.reset();
    }
  }

  void _updateSuspendedSpeech() {
    if (_suspended && !_reducedMotion && widget.phase == VoiceAvatarPhase.speaking) {
      _suspendedSpeech.start();
    } else {
      _suspendedSpeech.stop();
      _suspendedSpeech.reset();
    }
  }

  void _syncAnimation() {
    final suspended = !_foreground || !_tickerEnabled;
    if (suspended != _suspended) {
      _advanceSuspendedSpeech();
      _suspended = suspended;
      _geometryCache.clear();
      _textureCache.clearTransient();
      _updateSuspendedSpeech();
    }
    if (_reducedMotion || _frames.length != HumanAvatarFrame.values.length) {
      _motion.stop();
      if (_motion.value != 0) _motion.value = 0;
      _expression.stop();
      if (_expression.value != 1) _expression.value = 1;
      _pointer = Offset.zero;
      _pointerTarget = Offset.zero;
      _facialElapsed = 0;
      _lastMotionElapsed = null;
      _bodyMotion.reset();
      _errorEntryPose = const AvatarBodyPose();
    } else if (_suspended) {
      _motion.stop();
      _expression.stop();
      _lastMotionElapsed = null;
      _pointerTarget = Offset.zero;
    } else if (widget.phase == VoiceAvatarPhase.error) {
      _motion.stop();
      if (_motion.value != 0) _motion.value = 0;
      _pointer = Offset.zero;
      _pointerTarget = Offset.zero;
      _bodyMotion.seed(const AvatarBodyPose());
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
    if (!_suspended && !_reducedMotion && _frames.length == HumanAvatarFrame.values.length &&
        _expression.value < 1 && !_expression.isAnimating) {
      _expression.forward();
    }
    _updateSuspendedSpeech();
  }

  void _easePointer() {
    final elapsed = _motion.lastElapsedDuration;
    final previous = _lastMotionElapsed;
    if (!_reducedMotion && !_suspended && elapsed != null && previous != null && elapsed > previous) {
      final delta = (elapsed - previous).inMicroseconds / 1000000;
      _renderElapsed += delta;
      final response = 1 - math.exp(-delta.clamp(0.0, 0.1) / 0.13);
      _pointer = Offset.lerp(_pointer, _pointerTarget, response)!;
      _facialElapsed += delta.clamp(0.0, 0.1).toDouble();
      if (widget.phase == VoiceAvatarPhase.speaking) _speechElapsed += delta;
      if (widget.reliefDepth) {
        _bodyMotion.advance(seconds: delta, phase: widget.phase, pointer: _pointer,
          aperture: widget.phase == VoiceAvatarPhase.speaking ? _lipSync.apertureAt(_speechElapsed) : 0);
      }
    }
    _lastMotionElapsed = elapsed;
  }

  HumanAvatarFrame _frameFor(VoiceAvatarPhase phase, double time, {required bool advanced}) {
    if (advanced && !_reducedMotion && phase == VoiceAvatarPhase.speaking) {
      return humanAvatarSpeechPose(time).current;
    }
    return humanAvatarFrame(phase, time, reducedMotion: _reducedMotion);
  }

  HumanAvatarFrame _reliefFrame(VoiceAvatarPhase phase) => switch (phase) {
    VoiceAvatarPhase.speaking => HumanAvatarFrame.speakingClosed,
    VoiceAvatarPhase.idle => HumanAvatarFrame.idle,
    _ => humanAvatarFrame(phase, 0, reducedMotion: true),
  };

  void _trackPointer(Offset position, Size size) {
    if (_reducedMotion || _suspended || widget.phase == VoiceAvatarPhase.error || size.isEmpty) return;
    _pointerTarget = Offset(
      (position.dx / size.width * 2 - 1).clamp(-1.0, 1.0).toDouble(),
      (position.dy / size.height * 2 - 1).clamp(-1.0, 1.0).toDouble(),
    );
  }

  // Resolve all frames into Flutter's image cache and retain their decoded
  // handles until disposal so a frame transition never waits on decoding.
  void _precacheFrames(ImageConfiguration configuration) {
    for (final frame in HumanAvatarFrame.values) {
      try {
        final provider = widget.imageProvider?.call(frame.asset) ?? AssetImage(frame.asset);
        final stream = provider.resolve(configuration);
        final listener = ImageStreamListener((info, synchronousCall) {
          if (!mounted) { info.dispose(); return; }
          final wasComplete = _frames.length == HumanAvatarFrame.values.length;
          final old = _frames.remove(frame);
          if (old != null) {
            _textureCache.release(old.image);
            old.dispose();
          }
          _frames[frame] = info;
          _failedFrames.remove(frame);
          if (widget.reliefDepth && !_reducedMotion && info.image.width == 1199 && info.image.height == 1312) {
            AvatarReliefGeometry.prepareCalibration(AvatarPortraitCalibration.byAsset[frame.asset]!);
          }
          if (!wasComplete && _frames.length == HumanAvatarFrame.values.length) {
            if (widget.reliefDepth && !_reducedMotion) {
              AvatarFacialPatch.get(AvatarFacialRegion.eyes, AvatarPortraitCalibration.idle, AvatarPortraitCalibration.blinking);
              AvatarFacialPatch.get(AvatarFacialRegion.mouth, AvatarPortraitCalibration.speakingClosed, AvatarPortraitCalibration.speakingHalf);
              AvatarFacialPatch.get(AvatarFacialRegion.mouth, AvatarPortraitCalibration.speakingClosed, AvatarPortraitCalibration.speakingOpen);
            }
            _motion.value = 0;
            _syncAnimation();
          }
          setState(() {});
        }, onError: (error, stackTrace) => _failPrecache(frame));
        _subscriptions.add((stream, listener));
        stream.addListener(listener);
      } catch (_) {
        _failPrecache(frame);
      }
    }
  }

  void _failPrecache(HumanAvatarFrame frame) {
    if (mounted && !_frames.containsKey(frame)) {
      setState(() => _failedFrames.add(frame));
      _syncAnimation();
    }
  }

  void _releaseFrames() {
    for (final (stream, listener) in _subscriptions) { stream.removeListener(listener); }
    _subscriptions.clear();
    for (final info in _frames.values) { info.dispose(); }
    _frames.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _suspendedSpeech.stop();
    _motion.dispose();
    _expression.dispose();
    _textureCache.dispose();
    _geometryCache.clear();
    _releaseFrames();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_frames.length != HumanAvatarFrame.values.length) {
      if (_frames.isEmpty) {
        return Center(child: Semantics(liveRegion: true, child: Text(
          _failedFrames.length == HumanAvatarFrame.values.length ? 'Portrait indisponible.' : 'Chargement du portrait…',
          textAlign: TextAlign.center,
        )));
      }
      final requested = humanAvatarFrame(widget.phase, 0, reducedMotion: true);
      final available = _frames.containsKey(requested) ? requested :
          _frames.containsKey(HumanAvatarFrame.idle) ? HumanAvatarFrame.idle : _frames.keys.first;
      return RawImage(key: const ValueKey('human-avatar-frame'), debugImageLabel: available.asset,
        image: _frames[available]!.image, fit: BoxFit.contain, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium);
    }
    final colors = Theme.of(context).colorScheme;
    final accent = widget.phase == VoiceAvatarPhase.error ? colors.error : colors.primary;
    final reference = _frames[HumanAvatarFrame.idle]!.image;
    final relief = widget.advancedDepth && widget.reliefDepth && !_reducedMotion && !_reliefFailed &&
        reference.width == 1199 && reference.height == 1312 &&
        _frames.values.every((info) => info.image.width == reference.width && info.image.height == reference.height);
    return ExcludeSemantics(child: RepaintBoundary(child: LayoutBuilder(builder: (context, constraints) {
      final pixelRatio = MediaQuery.devicePixelRatioOf(context);
      return MouseRegion(
        onHover: _reducedMotion ? null : (event) => _trackPointer(event.localPosition, constraints.biggest),
        onExit: (_) => _pointerTarget = Offset.zero,
        child: ClipRect(
          key: const ValueKey('human-avatar-viewport'),
          child: AnimatedBuilder(animation: _animation, builder: (context, _) {
            final meshInterval = AvatarReliefGeometryCache.intervalFor(constraints.biggest, pixelRatio,
              speaking: widget.phase == VoiceAvatarPhase.speaking,
              interacting: (_pointerTarget - _pointer).distanceSquared > 0.0004);
            final progress = _reducedMotion ? 0.0 : _motion.value;
            final advanced = widget.advancedDepth;
            var frame = relief ? _reliefFrame(widget.phase) : _frameFor(widget.phase, progress, advanced: advanced);
            final blend = _reducedMotion ? 1.0 : Curves.easeInOut.transform(_expression.value);
            final body = !widget.reliefDepth ? null : _reducedMotion ? const AvatarBodyPose() :
                widget.phase == VoiceAvatarPhase.error ? AvatarBodyPose.interpolate(_errorEntryPose, const AvatarBodyPose(), blend) : _bodyMotion.pose;
            final pose = body != null ? _AvatarPose.fromBody(body, regional: relief) : _AvatarPose.interpolate(
              _previousPose,
              _AvatarPose.forPhase(widget.phase, progress), blend,
            );
            final pointer = _reducedMotion ? Offset.zero : relief && widget.phase == VoiceAvatarPhase.error
              ? Offset.lerp(_errorEntryPointer, Offset.zero, blend)! : _pointer;
            // Studio lights move much less than the portrait. Quantize only
            // their inputs to avoid repainting for imperceptible changes.
            double lightingStep(double value) => (value * 64).round() / 64;
            final backdropPointer = relief ? Offset(lightingStep(pointer.dx), lightingStep(pointer.dy)) : pointer;
            final breath = body?.breath ?? math.sin(progress * math.pi * 2);
            final transform = _reducedMotion ? Matrix4.identity() : pose.matrix(pointer, advanced: advanced, regional: relief);
            var outgoing = _previousFrame;
            var opacity = blend;
            final facialLayers = <AvatarFacialLayer>[];
            final ambientGaze = Offset(math.sin(_facialElapsed * 0.63) * 0.12,
              math.sin(_facialElapsed * 0.41) * 0.07);
            var faceMotion = widget.phase == VoiceAvatarPhase.error ? const AvatarFaceMotion() :
              AvatarFaceMotion(gaze: pointer * 0.35 + ambientGaze,
                brow: 0.06 + 0.04 * math.sin(_facialElapsed * 0.8));
            final speechPose = !_reducedMotion && !_suspended && widget.phase == VoiceAvatarPhase.speaking ? _lipSync.poseAt(_speechElapsed) : AvatarSpeechPose.rest;
            final aperture = speechPose.aperture;
            void addFacialLayer(HumanAvatarFrame base, HumanAvatarFrame source, AvatarFacialRegion region, double weight) {
              if (weight <= 0 || base == source) return;
              facialLayers.add(AvatarFacialLayer(image: _frames[source]!.image,
                patch: AvatarFacialPatch.get(region, AvatarPortraitCalibration.byAsset[base.asset]!, AvatarPortraitCalibration.byAsset[source.asset]!),
                opacity: weight));
            }
            if (advanced && !_reducedMotion && (relief || blend == 1) && widget.phase == VoiceAvatarPhase.speaking) {
              if (widget.reliefDepth) {
                final weights = avatarMouthWeights(aperture);
                frame = HumanAvatarFrame.speakingClosed;
                if (relief) {
                  addFacialLayer(frame, HumanAvatarFrame.speakingHalf, AvatarFacialRegion.mouth, weights.half);
                  addFacialLayer(frame, HumanAvatarFrame.speakingOpen, AvatarFacialRegion.mouth, weights.open);
                  faceMotion = AvatarFaceMotion(gaze: faceMotion.gaze, brow: faceMotion.brow + aperture * 0.15 + speechPose.emphasis * 0.12,
                    jaw: aperture, lipRounding: speechPose.rounding);
                } else {
                  frame = aperture >= 0.75 ? HumanAvatarFrame.speakingOpen : aperture >= 0.25 ? HumanAvatarFrame.speakingHalf : HumanAvatarFrame.speakingClosed;
                }
                if (blend == 1) {
                  outgoing = null;
                  opacity = 1;
                }
              } else {
                final speech = humanAvatarSpeechPose(progress);
                outgoing = speech.previous;
                opacity = speech.blend;
              }
            }
            if (advanced && !_reducedMotion && (relief || blend == 1) && widget.phase == VoiceAvatarPhase.idle) {
              final blink = avatarIdleBlinkAmount(_facialElapsed);
              frame = HumanAvatarFrame.idle;
              if (blend == 1) {
                outgoing = null;
                opacity = 1;
              }
              if (relief) {
                _lastIdleBlink = _outgoingIdleBlink * (1 - blend) + blink * blend;
                addFacialLayer(frame, HumanAvatarFrame.blinking, AvatarFacialRegion.eyes, _lastIdleBlink);
                faceMotion = AvatarFaceMotion(
                  gaze: (pointer * 0.45 + Offset(math.sin(_facialElapsed * 0.63) * 0.25, math.sin(_facialElapsed * 0.41) * 0.12)) * (1 - blink),
                  brow: (0.12 + 0.12 * math.sin(_facialElapsed * 0.8)) * (1 - blink),
                );
              } else if (blink > 0.5) {
                frame = HumanAvatarFrame.blinking;
              }
            }
            if (widget.reliefDepth && blend < 1) {
              if (widget.phase == VoiceAvatarPhase.speaking) frame = HumanAvatarFrame.speakingClosed;
              if (widget.phase == VoiceAvatarPhase.idle) frame = HumanAvatarFrame.idle;
            }
            if (relief) {
              faceMotion = AvatarFaceMotion.interpolate(_outgoingFaceMotion, faceMotion, blend);
              _lastFaceMotion = faceMotion;
            }
            final expressionMix = relief && blend < 1
              ? avatarExpressionWeights(_outgoingExpression, frame, blend) : const <HumanAvatarFrame, double>{};
            final expressionLayers = [for (final entry in expressionMix.entries)
              AvatarExpressionLayer(_frames[entry.key]!.image, AvatarPortraitCalibration.byAsset[entry.key.asset]!, entry.value,
                facialLayers: entry.key == HumanAvatarFrame.idle && entry.key != frame && _outgoingIdleBlink > 0 ? [
                  AvatarFacialLayer(image: _frames[HumanAvatarFrame.blinking]!.image,
                    patch: AvatarFacialPatch.get(AvatarFacialRegion.eyes, AvatarPortraitCalibration.idle, AvatarPortraitCalibration.blinking),
                    opacity: _outgoingIdleBlink),
                ] : const [])];
            final geometry = relief ? _geometryCache.resolveInterpolated(
              (frame, outgoing, opacity, widget.phase, meshInterval), _renderElapsed,
              blend < 1 ? 0 : meshInterval, () => AvatarReliefGeometry(
              pointer: pointer, breath: body?.breath ?? 0,
              headMotion: Offset(pose.yaw * 18, pose.pitch * 18),
              faceMotion: faceMotion,
              bodyPose: body,
              calibration: AvatarPortraitCalibration.byAsset[frame.asset]!,
              previousCalibration: outgoing != null && outgoing != frame && opacity < 1 ? AvatarPortraitCalibration.byAsset[outgoing.asset] : null,
              blend: opacity,
              expressionWeights: {for (final layer in expressionLayers) layer.calibration: layer.weight},
            )) : null;
            Widget portrait(HumanAvatarFrame selected, Key key) {
              final image = _frames[selected]!.image;
              return RawImage(
                key: key, debugImageLabel: selected.asset, image: image,
                fit: BoxFit.contain, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium,
              );
            }
            return Stack(fit: StackFit.expand, children: [
              if (advanced) Transform.translate(
                key: const ValueKey('avatar-far-depth'),
                offset: pointer * -5,
                child: RepaintBoundary(child: CustomPaint(painter: AvatarDepthBackdropPainter(
                  accent: colors.primary, dark: colors.brightness == Brightness.dark, pointer: backdropPointer,
                  breath: relief ? lightingStep(breath) : breath, reducedMotion: _reducedMotion,
                ))),
              ),
              Padding(padding: const EdgeInsets.all(6), child: Transform(
                key: const ValueKey('human-avatar-depth'),
                transform: transform, alignment: Alignment.bottomCenter,
                child: geometry != null ? SizedBox.expand(child: RepaintBoundary(child: CustomPaint(
                  key: const ValueKey('human-avatar-frame'), painter: AvatarReliefPainter(
                    image: _frames[frame]!.image, geometry: geometry, onFailure: _fallbackFromRelief,
                    previousImage: outgoing != null && outgoing != frame && opacity < 1 ? _frames[outgoing]!.image : null,
                    blend: opacity,
                    facialLayers: facialLayers,
                    expressionLayers: expressionLayers,
                    textureCache: _textureCache,
                  ),
                ))) : Stack(fit: StackFit.expand, children: [
                  if (outgoing != null && opacity < 1 && outgoing != frame)
                    Opacity(opacity: 1 - opacity, child: portrait(outgoing, const ValueKey('human-avatar-previous-frame'))),
                  Opacity(opacity: outgoing == null || outgoing == frame ? 1 : opacity,
                    child: portrait(frame, const ValueKey('human-avatar-frame'))),
                ]),
              )),
              IgnorePointer(child: Transform.translate(
                key: const ValueKey('avatar-near-depth'),
                offset: advanced ? pointer * 7 : Offset.zero,
                child: RepaintBoundary(child: CustomPaint(painter: _AvatarActivityPainter(widget.phase, progress, accent, _reducedMotion, aperture))),
              )),
            ]);
          }),
        ),
      );
    })));
  }
}

class _AvatarPose {
  const _AvatarPose(this.scale, this.pitch, this.yaw, this.roll, this.lift);
  final double scale, pitch, yaw, roll, lift;

  factory _AvatarPose.fromBody(AvatarBodyPose body, {required bool regional}) => _AvatarPose(
    1 + body.breath * 0.002,
    regional ? body.torso.dy * 0.012 : body.head.dy * 0.022,
    regional ? body.torso.dx * 0.015 : body.head.dx * 0.025,
    regional ? body.torso.dx * 0.009 : body.roll * 0.014,
    body.torso.dy * 3,
  );

  factory _AvatarPose.forPhase(VoiceAvatarPhase phase, double time) {
    final breath = math.sin(time * math.pi * 2);
    final sway = math.sin(time * math.pi * 2 + math.pi / 3);
    return switch (phase) {
      VoiceAvatarPhase.idle => _AvatarPose(1 + breath * 0.004, breath * 0.009, sway * 0.014, sway * 0.006, -breath * 0.8),
      VoiceAvatarPhase.listening => _AvatarPose(1.004 + breath * 0.003, -0.014, sway * 0.009, -0.012 + breath * 0.003, -1),
      VoiceAvatarPhase.thinking => _AvatarPose(1 + breath * 0.003, 0.014, -0.018 + sway * 0.006, 0.012, 0),
      VoiceAvatarPhase.speaking => _AvatarPose(1 + breath * 0.003, breath * 0.007, sway * 0.009, sway * 0.004, -breath * 0.6),
      VoiceAvatarPhase.error => const _AvatarPose(1, 0, 0, 0, 0),
    };
  }

  static _AvatarPose interpolate(_AvatarPose from, _AvatarPose to, double t) {
    double mix(double a, double b) => a + (b - a) * t;
    return _AvatarPose(mix(from.scale, to.scale), mix(from.pitch, to.pitch), mix(from.yaw, to.yaw), mix(from.roll, to.roll), mix(from.lift, to.lift));
  }

  Matrix4 matrix(Offset pointer, {required bool advanced, bool regional = false}) => Matrix4.identity()
    ..setEntry(3, 2, 0.00075)
    ..setEntry(0, 3, pointer.dx * 3)
    ..setEntry(1, 3, lift + pointer.dy * 2)
    ..rotateX(pitch - pointer.dy * (regional ? 0.014 : advanced ? 0.032 : 0.025))
    ..rotateY(yaw + pointer.dx * (regional ? 0.020 : advanced ? 0.045 : 0.035))
    ..rotateZ(roll)
    ..multiply(Matrix4.diagonal3Values(scale, scale, 1));
}

class _AvatarActivityPainter extends CustomPainter {
  const _AvatarActivityPainter(this.phase, this.time, this.color, this.reducedMotion, this.aperture);
  final VoiceAvatarPhase phase;
  final double time;
  final Color color;
  final bool reducedMotion;
  final double aperture;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) * 0.42;
    if (radius <= 0) return;
    final center = Offset(size.width / 2, size.height * 0.47);
    if (phase == VoiceAvatarPhase.listening || phase == VoiceAvatarPhase.speaking) {
      final speaking = phase == VoiceAvatarPhase.speaking;
      final line = Paint()..color = color.withValues(alpha: 0.68)..strokeCap = StrokeCap.round..strokeWidth = math.max(1.5, radius * 0.025);
      for (final side in [-1.0, 1.0]) {
        for (var bar = 0; bar < 5; bar++) {
          final x = center.dx + side * radius * (0.85 + bar * 0.07);
          final envelope = 1 - (bar - 2).abs() * 0.18;
          final wave = reducedMotion ? 0.5 : (1 + math.sin(time * (speaking ? 12 : 8) * math.pi + bar * 0.9)) / 2;
          // Activity indicator only; the speech service does not expose audio amplitudes.
          final height = radius * envelope * (0.06 + (speaking ? 0.28 * aperture : 0.20) * wave);
          canvas.drawLine(Offset(x, center.dy - height / 2), Offset(x, center.dy + height / 2), line);
        }
      }
    }
    if (phase == VoiceAvatarPhase.thinking) {
      for (var i = 0; i < 3; i++) {
        final opacity = reducedMotion ? 0.65 : 0.35 + 0.65 * (1 + math.sin(time * 6 * math.pi - i * 2)) / 2;
        canvas.drawCircle(Offset(center.dx + radius * (0.70 + i * 0.11), center.dy - radius * 0.8), math.max(2.0, radius * 0.035), Paint()..color = color.withValues(alpha: opacity));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarActivityPainter oldDelegate) {
    if (oldDelegate.phase != phase) return true;
    if (phase == VoiceAvatarPhase.idle || phase == VoiceAvatarPhase.error) return false;
    return oldDelegate.color != color || oldDelegate.reducedMotion != reducedMotion ||
      (oldDelegate.aperture != aperture || (!reducedMotion && oldDelegate.time != time));
  }
}
