import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/avatar_relief.dart';

enum VoiceAvatarPhase { idle, listening, thinking, speaking, error }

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
  bool _advancedDepth = true;
  bool _reliefDepth = true;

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
      VoiceAvatarPhase.speaking => 'Lecture en cours',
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
            if (_advancedDepth) IconButton(
              key: const ValueKey('avatar-relief-mode'),
              tooltip: _reliefDepth ? 'Activer le rendu V4' : 'Activer le relief V4.5',
              onPressed: () => setState(() => _reliefDepth = !_reliefDepth),
              icon: Icon(_reliefDepth ? Icons.threed_rotation : Icons.view_in_ar),
            ),
            IconButton(
              key: const ValueKey('avatar-depth-mode'),
              tooltip: _advancedDepth ? 'Activer le rendu V3.5' : 'Activer la profondeur avancée',
              onPressed: () => setState(() => _advancedDepth = !_advancedDepth),
              icon: Icon(_advancedDepth ? Icons.layers : Icons.layers_clear),
            ),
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
                  compact: compact, portraitKey: _portraitKey, advancedDepth: _advancedDepth, reliefDepth: _reliefDepth,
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
  const _AvatarStage({required this.phase, required this.greeting, required this.status, required this.compact, required this.portraitKey, required this.advancedDepth, required this.reliefDepth});
  final VoiceAvatarPhase phase;
  final String greeting;
  final String status;
  final bool compact;
  final Key portraitKey;
  final bool advancedDepth;
  final bool reliefDepth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [colors.surface, colors.primaryContainer.withValues(alpha: 0.65)])),
      child: compact ? Row(children: [
        Expanded(flex: 2, child: HumanAvatarPortrait(key: portraitKey, phase: phase, advancedDepth: advancedDepth, reliefDepth: reliefDepth)),
        Expanded(flex: 3, child: Padding(padding: const EdgeInsets.all(4), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [identity, statusBadge])))),
      ]) : Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 8), child: Column(children: [
        identity,
        Expanded(child: HumanAvatarPortrait(key: portraitKey, phase: phase, advancedDepth: advancedDepth, reliefDepth: reliefDepth)),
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

/// A rhythmic mouth animation for active playback. The service supplies no
/// phoneme or audio timing data; these are transitions between whole portraits.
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
  final blend = Curves.easeInOut.transform(((elapsed - beats[beat].$1) / 55).clamp(0.0, 1.0).toDouble());
  return (current: current, previous: previous, blend: blend);
}

class HumanAvatarPortrait extends StatefulWidget {
  const HumanAvatarPortrait({super.key, required this.phase, this.imageProvider, this.advancedDepth = true, this.reliefDepth = false});
  final VoiceAvatarPhase phase;
  final ImageProvider<Object> Function(String asset)? imageProvider;
  final bool advancedDepth;
  final bool reliefDepth;

  @override
  State<HumanAvatarPortrait> createState() => _HumanAvatarPortraitState();
}

class _HumanAvatarPortraitState extends State<HumanAvatarPortrait> with TickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this, duration: const Duration(seconds: 4))
    ..addListener(_easePointer);
  late final AnimationController _expression = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 180), value: 1,
  );
  final _frames = <HumanAvatarFrame, ImageInfo>{};
  final _subscriptions = <(ImageStream, ImageStreamListener)>[];
  HumanAvatarFrame? _previousFrame;
  _AvatarPose _previousPose = const _AvatarPose(1, 0, 0, 0, 0);
  Offset _pointer = Offset.zero;
  Offset _pointerTarget = Offset.zero;
  bool _loadingStarted = false;
  bool _failed = false;
  bool _reducedMotion = false;
  bool _reliefFailed = false;

  void _fallbackFromRelief() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_reliefFailed) setState(() => _reliefFailed = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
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
      final time = _motion.value;
      final blend = Curves.easeInOut.transform(_expression.value);
      _previousPose = _AvatarPose.interpolate(_previousPose, _AvatarPose.forPhase(oldWidget.phase, time), blend);
      if (_previousFrame == null || blend >= 0.5) {
        _previousFrame = _frameFor(oldWidget.phase, time, advanced: oldWidget.advancedDepth);
      }
      if (!_reducedMotion && !_failed && _frames.length == HumanAvatarFrame.values.length) {
        _expression.forward(from: 0);
      }
      if (phaseChanged && widget.phase == VoiceAvatarPhase.speaking) _motion.value = 0;
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (_failed || _reducedMotion) {
      _motion.stop();
      _motion.value = 0;
      _expression.stop();
      _expression.value = 1;
      _pointer = Offset.zero;
      _pointerTarget = Offset.zero;
    } else if (widget.phase == VoiceAvatarPhase.error || _frames.length != HumanAvatarFrame.values.length) {
      _motion.stop();
      _motion.value = 0;
      _pointer = Offset.zero;
      _pointerTarget = Offset.zero;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  void _easePointer() {
    _pointer = Offset.lerp(_pointer, _pointerTarget, 0.12)!;
  }

  HumanAvatarFrame _frameFor(VoiceAvatarPhase phase, double time, {required bool advanced}) {
    if (advanced && !_reducedMotion && phase == VoiceAvatarPhase.speaking) {
      return humanAvatarSpeechPose(time).current;
    }
    return humanAvatarFrame(phase, time, reducedMotion: _reducedMotion);
  }

  void _trackPointer(Offset position, Size size) {
    if (_reducedMotion || widget.phase == VoiceAvatarPhase.error || size.isEmpty) return;
    _pointerTarget = Offset(
      (position.dx / size.width * 2 - 1).clamp(-1.0, 1.0).toDouble(),
      (position.dy / size.height * 2 - 1).clamp(-1.0, 1.0).toDouble(),
    );
  }

  // Resolve all frames into Flutter's image cache and retain their decoded
  // handles until disposal so a frame transition never waits on decoding.
  void _precacheFrames(ImageConfiguration configuration) {
    for (final frame in HumanAvatarFrame.values) {
      if (_failed) break;
      try {
        final provider = widget.imageProvider?.call(frame.asset) ?? ResizeImage(AssetImage(frame.asset), width: 900);
        final stream = provider.resolve(configuration);
        final listener = ImageStreamListener((info, synchronousCall) {
          if (!mounted || _failed) { info.dispose(); return; }
          _frames.remove(frame)?.dispose();
          _frames[frame] = info;
          if (_frames.length == HumanAvatarFrame.values.length) {
            _motion.value = 0;
            _syncAnimation();
            setState(() {});
          }
        }, onError: (error, stackTrace) => _failPrecache());
        _subscriptions.add((stream, listener));
        stream.addListener(listener);
      } catch (_) {
        _failPrecache();
      }
    }
  }

  void _failPrecache() {
    if (mounted && !_failed) {
      setState(() => _failed = true);
      _motion.stop();
      _expression.stop();
      _releaseFrames();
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
    _motion.dispose();
    _expression.dispose();
    _releaseFrames();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || _frames.length != HumanAvatarFrame.values.length) {
      return VoiceRobotMascot(phase: widget.phase);
    }
    final colors = Theme.of(context).colorScheme;
    final accent = widget.phase == VoiceAvatarPhase.error ? colors.error : colors.primary;
    final reference = _frames[HumanAvatarFrame.idle]!.image;
    final relief = widget.advancedDepth && widget.reliefDepth && !_reducedMotion && !_reliefFailed &&
        _frames.values.every((info) => info.image.width == reference.width && info.image.height == reference.height);
    return ExcludeSemantics(child: RepaintBoundary(child: LayoutBuilder(builder: (context, constraints) {
      return MouseRegion(
        onHover: _reducedMotion ? null : (event) => _trackPointer(event.localPosition, constraints.biggest),
        onExit: (_) => _pointerTarget = Offset.zero,
        child: ClipRect(
          key: const ValueKey('human-avatar-viewport'),
          child: AnimatedBuilder(animation: Listenable.merge([_motion, _expression]), builder: (context, _) {
            final progress = _reducedMotion ? 0.0 : _motion.value;
            final advanced = widget.advancedDepth;
            final frame = _frameFor(widget.phase, progress, advanced: advanced);
            final blend = _reducedMotion ? 1.0 : Curves.easeInOut.transform(_expression.value);
            final pose = _AvatarPose.interpolate(
              _previousPose,
              _AvatarPose.forPhase(widget.phase, progress), blend,
            );
            final pointer = _reducedMotion ? Offset.zero : _pointer;
            final transform = _reducedMotion ? Matrix4.identity() : pose.matrix(pointer, advanced: advanced);
            var outgoing = _previousFrame;
            var opacity = blend;
            if (advanced && !_reducedMotion && blend == 1 && widget.phase == VoiceAvatarPhase.speaking) {
              final speech = humanAvatarSpeechPose(progress);
              outgoing = speech.previous;
              opacity = speech.blend;
            }
            final geometry = relief ? AvatarReliefGeometry(
              pointer: pointer, breath: math.sin(progress * math.pi * 2),
            ) : null;
            Widget portrait(HumanAvatarFrame selected, Key key) {
              final image = _frames[selected]!.image;
              if (geometry != null) {
                return CustomPaint(key: key, painter: AvatarReliefPainter(
                  image: image, geometry: geometry, onFailure: _fallbackFromRelief,
                ));
              }
              return RawImage(
                key: key, debugImageLabel: selected.asset, image: image,
                fit: BoxFit.contain, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium,
              );
            }
            return Stack(fit: StackFit.expand, children: [
              if (advanced) Transform.translate(
                key: const ValueKey('avatar-far-depth'),
                offset: pointer * -5,
                child: CustomPaint(painter: _AvatarDepthPainter(accent, progress, _reducedMotion)),
              ),
              CustomPaint(painter: _AvatarHaloPainter(widget.phase, progress, accent, pointer, _reducedMotion)),
              Padding(padding: const EdgeInsets.all(6), child: Transform(
                key: const ValueKey('human-avatar-depth'),
                transform: transform, alignment: Alignment.bottomCenter,
                child: Stack(fit: StackFit.expand, children: [
                  if (outgoing != null && opacity < 1 && outgoing != frame)
                    Opacity(opacity: 1 - opacity, child: portrait(outgoing, const ValueKey('human-avatar-previous-frame'))),
                  Opacity(opacity: outgoing == null || outgoing == frame ? 1 : opacity,
                    child: portrait(frame, const ValueKey('human-avatar-frame'))),
                ]),
              )),
              IgnorePointer(child: Transform.translate(
                key: const ValueKey('avatar-near-depth'),
                offset: advanced ? pointer * 7 : Offset.zero,
                child: CustomPaint(painter: _AvatarActivityPainter(widget.phase, progress, accent, _reducedMotion)),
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

  factory _AvatarPose.forPhase(VoiceAvatarPhase phase, double time) {
    final breath = math.sin(time * math.pi * 2);
    final sway = math.sin(time * math.pi * 2 + math.pi / 3);
    return switch (phase) {
      VoiceAvatarPhase.idle => _AvatarPose(1 + breath * 0.009, breath * 0.012, sway * 0.018, sway * 0.009, -breath * 1.5),
      VoiceAvatarPhase.listening => _AvatarPose(1.008 + breath * 0.005, -0.018, sway * 0.012, -0.016 + breath * 0.004, -1.5),
      VoiceAvatarPhase.thinking => _AvatarPose(1 + breath * 0.004, 0.018, -0.025 + sway * 0.008, 0.016, 0),
      VoiceAvatarPhase.speaking => _AvatarPose(1 + breath * 0.005, breath * 0.008, sway * 0.012, sway * 0.006, -breath),
      VoiceAvatarPhase.error => const _AvatarPose(1, 0, 0, 0, 0),
    };
  }

  static _AvatarPose interpolate(_AvatarPose from, _AvatarPose to, double t) {
    double mix(double a, double b) => a + (b - a) * t;
    return _AvatarPose(mix(from.scale, to.scale), mix(from.pitch, to.pitch), mix(from.yaw, to.yaw), mix(from.roll, to.roll), mix(from.lift, to.lift));
  }

  Matrix4 matrix(Offset pointer, {required bool advanced}) => Matrix4.identity()
    ..setEntry(3, 2, 0.001)
    ..setEntry(0, 3, pointer.dx * 3)
    ..setEntry(1, 3, lift + pointer.dy * 2)
    ..rotateX(pitch - pointer.dy * (advanced ? 0.045 : 0.035))
    ..rotateY(yaw + pointer.dx * (advanced ? 0.062 : 0.045))
    ..rotateZ(roll)
    ..multiply(Matrix4.diagonal3Values(scale, scale, 1));
}

class _AvatarDepthPainter extends CustomPainter {
  const _AvatarDepthPainter(this.color, this.time, this.reducedMotion);
  final Color color;
  final double time;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) * 0.45;
    if (radius <= 0) return;
    final drift = reducedMotion ? 0.0 : math.sin(time * math.pi * 2) * 0.025;
    final center = Offset(size.width * 0.5, size.height * (0.45 + drift));
    final atmosphere = Rect.fromCircle(center: center, radius: radius * 1.55);
    canvas.drawCircle(center, radius * 1.55, Paint()..shader = RadialGradient(
      colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.07), color.withValues(alpha: 0)],
      stops: const [0.0, 0.55, 1.0],
    ).createShader(atmosphere));
    final floor = Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.92), width: radius * 2, height: radius * 0.34);
    canvas.drawOval(floor, Paint()..shader = RadialGradient(
      colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
    ).createShader(floor));
    final orbit = Rect.fromCenter(center: center, width: radius * 2.4, height: radius * 1.75);
    canvas.drawArc(orbit, math.pi * 1.05, math.pi * 0.9, false, Paint()
      ..color = color.withValues(alpha: 0.13)..style = PaintingStyle.stroke..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _AvatarDepthPainter oldDelegate) => oldDelegate.color != color || oldDelegate.time != time || oldDelegate.reducedMotion != reducedMotion;
}

class _AvatarHaloPainter extends CustomPainter {
  const _AvatarHaloPainter(this.phase, this.time, this.color, this.pointer, this.reducedMotion);
  final VoiceAvatarPhase phase;
  final double time;
  final Color color;
  final Offset pointer;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) * 0.42;
    if (radius <= 0) return;
    final center = Offset(size.width / 2, size.height * 0.47);
    final pulse = reducedMotion || phase == VoiceAvatarPhase.error ? 0.0 : math.sin(time * math.pi * 2);
    final intensity = switch (phase) {
      VoiceAvatarPhase.idle => 0.28,
      VoiceAvatarPhase.listening => 0.43,
      VoiceAvatarPhase.thinking => 0.34,
      VoiceAvatarPhase.speaking => 0.40,
      VoiceAvatarPhase.error => 0.20,
    };
    final light = center + Offset(pointer.dx * radius * 0.14 + pulse * radius * 0.06, pointer.dy * radius * 0.10 - radius * 0.12);
    final glow = Rect.fromCircle(center: light, radius: radius * 1.2);
    canvas.drawCircle(light, radius * 1.2, Paint()..shader = RadialGradient(colors: [color.withValues(alpha: intensity + pulse * 0.04), color.withValues(alpha: 0.10), color.withValues(alpha: 0.0)]).createShader(glow));
    final rim = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < 2; i++) {
      canvas.drawCircle(center, radius * (0.93 + i * 0.09), Paint()
        ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: 0.32 + pulse * 0.05), color.withValues(alpha: 0.06)]).createShader(rim)
        ..style = PaintingStyle.stroke..strokeWidth = i == 0 ? 1.5 : 1.0);
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarHaloPainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.time != time || oldDelegate.color != color || oldDelegate.pointer != pointer || oldDelegate.reducedMotion != reducedMotion;
}

class _AvatarActivityPainter extends CustomPainter {
  const _AvatarActivityPainter(this.phase, this.time, this.color, this.reducedMotion);
  final VoiceAvatarPhase phase;
  final double time;
  final Color color;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) * 0.42;
    if (radius <= 0) return;
    final center = Offset(size.width / 2, size.height * 0.47);
    if (phase == VoiceAvatarPhase.listening || phase == VoiceAvatarPhase.speaking) {
      final speaking = phase == VoiceAvatarPhase.speaking;
      final line = Paint()..color = color.withValues(alpha: 0.85)..strokeCap = StrokeCap.round..strokeWidth = math.max(1.5, radius * 0.025);
      for (final side in [-1.0, 1.0]) {
        for (var bar = 0; bar < 5; bar++) {
          final x = center.dx + side * radius * (0.85 + bar * 0.07);
          final envelope = 1 - (bar - 2).abs() * 0.18;
          final wave = reducedMotion ? 0.5 : (1 + math.sin(time * (speaking ? 12 : 8) * math.pi + bar * 0.9)) / 2;
          // Activity indicator only; the speech service does not expose audio amplitudes.
          final height = radius * envelope * (0.06 + (speaking ? 0.28 : 0.20) * wave);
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
  bool shouldRepaint(covariant _AvatarActivityPainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.time != time || oldDelegate.color != color || oldDelegate.reducedMotion != reducedMotion;
}

class VoiceRobotMascot extends StatefulWidget {
  const VoiceRobotMascot({super.key, required this.phase});
  final VoiceAvatarPhase phase;

  @override
  State<VoiceRobotMascot> createState() => _VoiceRobotMascotState();
}

class _VoiceRobotMascotState extends State<VoiceRobotMascot> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(child: RepaintBoundary(child: AnimatedBuilder(animation: _pulse, builder: (context, _) => CustomPaint(
      painter: _RobotPainter(widget.phase, reduced ? 0 : _pulse.value, reduced),
      child: const SizedBox.expand(),
    ))));
  }
}

class _RobotPainter extends CustomPainter {
  const _RobotPainter(this.phase, this.time, this.reduced);
  final VoiceAvatarPhase phase;
  final double time;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 200;
    canvas.save();
    canvas.translate((size.width - 200 * scale) / 2, (size.height - 200 * scale) / 2);
    canvas.scale(scale);
    final breath = reduced ? 0.0 : math.sin(time * math.pi * 2) * 2.4;
    final blink = !reduced && time > 0.82 && time < 0.91;
    const emerald = Color(0xFF087344);
    const mint = Color(0xFF8CF0B7);
    const dark = Color(0xFF06382A);
    final accent = phase == VoiceAvatarPhase.error ? const Color(0xFFFFB7AD) : mint;
    Paint fill(Color color) => Paint()..color = color;
    void rounded(Rect rect, double radius, Paint paint) => canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)), paint);
    canvas.drawOval(const Rect.fromLTWH(43, 181, 114, 12), fill(dark.withValues(alpha: 0.20)));
    canvas.translate(0, breath);
    final body = const Rect.fromLTWH(57, 115, 86, 57);
    rounded(const Rect.fromLTWH(39, 120, 22, 40), 11, fill(emerald));
    rounded(const Rect.fromLTWH(139, 120, 22, 40), 11, fill(emerald));
    rounded(const Rect.fromLTWH(70, 162, 25, 18), 8, fill(dark));
    rounded(const Rect.fromLTWH(105, 162, 25, 18), 8, fill(dark));
    rounded(body, 22, Paint()..shader = const LinearGradient(colors: [Color(0xFF1FA56B), emerald, dark], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(body));
    rounded(const Rect.fromLTWH(79, 133, 42, 24), 9, fill(const Color(0xFFF3FFF8)));
    for (var i = 0; i < 3; i++) {
      rounded(Rect.fromLTWH(87.0 + i * 9.0, 140, 5, 10), 2, fill(emerald));
    }
    canvas.drawLine(const Offset(100, 21), const Offset(100, 34), Paint()..color = emerald..strokeWidth = 5..strokeCap = StrokeCap.round);
    canvas.drawCircle(const Offset(100, 17), 7, fill(emerald));
    canvas.drawCircle(const Offset(100, 17), 3, fill(accent));
    rounded(const Rect.fromLTWH(27, 62, 24, 40), 11, fill(emerald));
    rounded(const Rect.fromLTWH(149, 62, 24, 40), 11, fill(emerald));
    final shell = const Rect.fromLTWH(40, 31, 120, 94);
    rounded(shell, 32, Paint()..shader = const LinearGradient(colors: [Colors.white, Color(0xFFD6F3E3)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(shell));
    rounded(shell, 32, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = emerald);
    final visor = const Rect.fromLTWH(50, 47, 100, 62);
    rounded(visor, 23, Paint()..shader = const LinearGradient(colors: [Color(0xFF125C46), dark], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(visor));
    final glance = phase == VoiceAvatarPhase.thinking && !reduced ? math.sin(time * 2 * math.pi) * 4 : 0.0;
    final eyeHeight = blink ? 3.0 : phase == VoiceAvatarPhase.listening ? 19.0 : 15.0;
    for (final x in [76.0, 124.0]) {
      rounded(Rect.fromCenter(center: Offset(x + glance, 72), width: 13, height: eyeHeight), 7, fill(accent));
      if (!blink) canvas.drawCircle(Offset(x + glance - 2, 68), 2.4, fill(Colors.white));
    }
    if (phase == VoiceAvatarPhase.speaking) {
      final mouthHeight = reduced ? 9.0 : 5.0 + (1.0 + math.sin(time * math.pi * 2 * 5)) * 6.0;
      rounded(Rect.fromCenter(center: const Offset(100, 92), width: 23, height: mouthHeight), 10, fill(mint));
    } else if (phase == VoiceAvatarPhase.thinking) {
      for (var i = 0; i < 3; i++) {
        canvas.drawCircle(Offset(92.0 + i * 8.0, 94), 2.5, fill(mint.withValues(alpha: reduced || (time * 6).floor() % 3 == i ? 1 : 0.42)));
      }
    } else {
      final smile = Path()..moveTo(90, phase == VoiceAvatarPhase.error ? 96 : 89)..quadraticBezierTo(100, phase == VoiceAvatarPhase.error ? 85 : 101, 110, phase == VoiceAvatarPhase.error ? 96 : 89);
      canvas.drawPath(smile, Paint()..color = accent..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round);
    }
    if (phase == VoiceAvatarPhase.listening) {
      final pulse = reduced ? 0.7 : 0.5 + 0.4 * math.sin(time * math.pi * 4);
      final ring = Paint()..color = emerald.withValues(alpha: pulse)..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round;
      canvas.drawArc(const Rect.fromLTWH(14, 50, 44, 62), math.pi * 0.65, math.pi * 0.7, false, ring);
      canvas.drawArc(const Rect.fromLTWH(142, 50, 44, 62), -math.pi * 0.35, math.pi * 0.7, false, ring);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RobotPainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.time != time || oldDelegate.reduced != reduced;
}
