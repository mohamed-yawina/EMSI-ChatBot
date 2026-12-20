import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../widgets/chat_message_bubble.dart';

enum VoiceAvatarPhase { idle, listening, thinking, speaking, error }

class VoiceAvatarScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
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
      onPopInvokedWithResult: (didPop, _) { if (!didPop) onClose(); },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: 'Retour au chat', onPressed: onClose, icon: const Icon(Icons.arrow_back)),
          title: const Text('Assistant vocal'),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1440),
              child: LayoutBuilder(builder: (context, constraints) {
                final wide = constraints.maxWidth >= 850;
                final short = constraints.maxHeight < 430;
                final inset = wide ? 20.0 : 10.0;
                final transcript = Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                ]));
                Widget stage({required bool compact}) => _AvatarStage(phase: phase, greeting: greeting, status: audioStarting ? 'Préparation audio…' : status, compact: compact);
                final controls = Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (error != null) Semantics(liveRegion: true, child: Text(error!, textAlign: TextAlign.center, style: TextStyle(color: colors.error))),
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
                    if (wide) {
                      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(flex: 4, child: stage(compact: area.maxHeight < 180)), const SizedBox(width: 16), Expanded(flex: 6, child: transcript),
                      ]);
                    }
                    final stageHeight = math.min(area.maxHeight * (short ? 0.48 : 0.54), short ? 112.0 : 340.0);
                    return Column(children: [SizedBox(height: stageHeight, width: double.infinity, child: stage(compact: stageHeight < 180)), const SizedBox(height: 8), Expanded(child: transcript)]);
                  })),
                  const SizedBox(height: 8),
                  ConstrainedBox(constraints: BoxConstraints(maxHeight: constraints.maxHeight * (short ? 0.47 : 0.40)), child: SingleChildScrollView(child: controls)),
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
  const _AvatarStage({required this.phase, required this.greeting, required this.status, required this.compact});
  final VoiceAvatarPhase phase;
  final String greeting;
  final String status;
  final bool compact;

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
        Expanded(flex: 2, child: HumanAvatarPortrait(phase: phase)),
        Expanded(flex: 3, child: Padding(padding: const EdgeInsets.all(4), child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [identity, statusBadge])))),
      ]) : Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 8), child: Column(children: [
        identity,
        Expanded(child: HumanAvatarPortrait(phase: phase)),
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
  VoiceAvatarPhase.idle => !reducedMotion && progress > 0.82 && progress < 0.88 ? HumanAvatarFrame.blinking : HumanAvatarFrame.idle,
  VoiceAvatarPhase.listening => HumanAvatarFrame.listening,
  VoiceAvatarPhase.thinking => HumanAvatarFrame.thinking,
  VoiceAvatarPhase.speaking => reducedMotion ? HumanAvatarFrame.speakingClosed : const [HumanAvatarFrame.speakingClosed, HumanAvatarFrame.speakingHalf, HumanAvatarFrame.speakingOpen, HumanAvatarFrame.speakingHalf][(progress * 24).floor() % 4],
  VoiceAvatarPhase.error => HumanAvatarFrame.error,
};

class HumanAvatarPortrait extends StatefulWidget {
  const HumanAvatarPortrait({super.key, required this.phase, this.imageProvider});
  final VoiceAvatarPhase phase;
  final ImageProvider<Object> Function(String asset)? imageProvider;

  @override
  State<HumanAvatarPortrait> createState() => _HumanAvatarPortraitState();
}

class _HumanAvatarPortraitState extends State<HumanAvatarPortrait> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  final _frames = <HumanAvatarFrame, ImageInfo>{};
  final _subscriptions = <(ImageStream, ImageStreamListener)>[];
  bool _loadingStarted = false;
  bool _failed = false;
  bool _reducedMotion = false;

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
    if (oldWidget.phase != widget.phase) {
      if (widget.phase == VoiceAvatarPhase.speaking) _motion.value = 0;
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (_failed || _reducedMotion || widget.phase == VoiceAvatarPhase.error) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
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
    _releaseFrames();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || _frames.length != HumanAvatarFrame.values.length) {
      return VoiceRobotMascot(phase: widget.phase);
    }
    final accent = Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(child: RepaintBoundary(child: AnimatedBuilder(animation: _motion, builder: (context, _) {
      final progress = _reducedMotion ? 0.0 : _motion.value;
      final frame = humanAvatarFrame(widget.phase, progress, reducedMotion: _reducedMotion);
      final breath = widget.phase == VoiceAvatarPhase.idle && !_reducedMotion ? 1 + 0.007 * math.sin(progress * math.pi * 2) : 1.0;
      return Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: _AvatarHaloPainter(widget.phase, progress, accent)),
        ClipRect(child: Transform.scale(scale: breath, alignment: Alignment.bottomCenter, child: RawImage(
          key: const ValueKey('human-avatar-frame'), debugImageLabel: frame.asset, image: _frames[frame]!.image, fit: BoxFit.contain, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium,
        ))),
      ]);
    })));
  }
}

class _AvatarHaloPainter extends CustomPainter {
  const _AvatarHaloPainter(this.phase, this.time, this.color);
  final VoiceAvatarPhase phase;
  final double time;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(size.width, size.height) * 0.42;
    if (radius <= 0) return;
    final center = Offset(size.width / 2, size.height * 0.47);
    final glow = Rect.fromCircle(center: center, radius: radius * 1.12);
    canvas.drawCircle(center, radius * 1.12, Paint()..shader = RadialGradient(colors: [color.withValues(alpha: 0.46), color.withValues(alpha: 0.18), color.withValues(alpha: 0.0)]).createShader(glow));
    for (var i = 0; i < 2; i++) {
      canvas.drawCircle(center, radius * (0.93 + i * 0.09), Paint()..color = color.withValues(alpha: 0.24)..style = PaintingStyle.stroke..strokeWidth = 2);
    }
    if (phase == VoiceAvatarPhase.listening) {
      final line = Paint()..color = color.withValues(alpha: 0.75)..strokeCap = StrokeCap.round..strokeWidth = math.max(2.0, radius * 0.025);
      for (final side in [-1.0, 1.0]) {
        for (var bar = 0; bar < 5; bar++) {
          final x = center.dx + side * radius * (0.80 + bar * 0.075);
          final height = radius * (0.09 + 0.1 * (1 + math.sin(time * 4 * math.pi + bar)));
          canvas.drawLine(Offset(x, center.dy - height / 2), Offset(x, center.dy + height / 2), line);
        }
      }
    }
    if (phase == VoiceAvatarPhase.thinking) {
      for (var i = 0; i < 3; i++) {
        canvas.drawCircle(Offset(center.dx + radius * (0.70 + i * 0.11), center.dy - radius * 0.8), math.max(2.0, radius * 0.035), Paint()..color = color.withValues(alpha: (time * 8).floor() % 3 == i ? 1 : 0.3));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarHaloPainter oldDelegate) => oldDelegate.phase != phase || oldDelegate.time != time || oldDelegate.color != color;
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
