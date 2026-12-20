import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chat_models.dart';
import '../widgets/chat_message_bubble.dart';
import '../theme/app_theme.dart';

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
              constraints: const BoxConstraints(maxWidth: AppTheme.utilityWidth),
              child: LayoutBuilder(builder: (context, constraints) {
                final compact = constraints.maxHeight < 520 || constraints.maxWidth < 420;
                final status = switch (phase) {
                  VoiceAvatarPhase.idle => 'Prêt à vous écouter',
                  VoiceAvatarPhase.listening => 'Écoute en cours',
                  VoiceAvatarPhase.thinking => 'Recherche documentaire en cours',
                  VoiceAvatarPhase.speaking => 'Lecture en cours',
                  VoiceAvatarPhase.error => 'Une erreur est survenue',
                };
                final identity = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('EMSI ChatBot', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: theme.colorScheme.primary)),
                  Text(greeting, style: theme.textTheme.bodyMedium),
                  Semantics(liveRegion: true, child: Text(audioStarting ? 'Préparation audio…' : status, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                  if (!compact) const Text('Assistant documentaire · Mode agentique'),
                ]);
                return Column(children: [
                  Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Card(child: Padding(
                    padding: const EdgeInsets.all(10), child: Row(children: [
                      SizedBox(width: compact ? 94 : 160, height: compact ? 94 : 160, child: VoiceRobotMascot(phase: phase)),
                      const SizedBox(width: 12), Expanded(child: identity),
                    ]),
                  ))),
                  Expanded(child: ListView(key: const ValueKey('avatar-conversation-scroll'), padding: const EdgeInsets.fromLTRB(20, 10, 20, 20), children: [
                if (error != null) Text(error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
                if (!voiceSupported) const Text('Audio indisponible sur cette plateforme. Vous pouvez saisir votre question.', textAlign: TextAlign.center),
                if (authenticated) TextField(
                  controller: controller,
                  enabled: authenticated && !thinking,
                  minLines: 2,
                  maxLines: 5,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.4, color: theme.colorScheme.onSurface),
                  onChanged: (_) { if (listening || audioStarting || continuous) onStop(); },
                  decoration: const InputDecoration(labelText: 'Votre question', hintText: 'Dictez ou saisissez votre question', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.primary, foregroundColor: theme.colorScheme.onPrimary), onPressed: authenticated && voiceSupported && !thinking && !playing && !listening && !audioStarting ? onMicrophone : null, icon: const Icon(Icons.mic), label: const Text('Dicter')),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.primary), onPressed: listening || playing || audioStarting || (thinking && onAutoSpeakChanged != null) || continuous ? onStop : null, icon: const Icon(Icons.stop), label: const Text('Arrêter audio')),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) => FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.secondaryContainer, foregroundColor: theme.colorScheme.onSecondaryContainer), onPressed: !authenticated || thinking || value.text.trim().isEmpty ? null : onSend, icon: const Icon(Icons.send), label: const Text('Envoyer')),
                  ),
                ]),
                if (onAutoSpeakChanged != null) SwitchListTile.adaptive(value: autoSpeak, onChanged: authenticated && voiceSupported ? onAutoSpeakChanged : null, title: const Text('Lire automatiquement les réponses'), contentPadding: EdgeInsets.zero),
                if (onContinuousChanged != null) SwitchListTile.adaptive(value: continuous, onChanged: authenticated && voiceSupported && (!thinking || continuous) ? onContinuousChanged : null, title: const Text('Conversation continue'), subtitle: const Text('Envoie la dictée terminée et réécoute après la réponse. Arrêter audio désactive ce mode.'), contentPadding: EdgeInsets.zero),
                const SizedBox(height: 24),
                if (messages.isNotEmpty) Text('Conversation', style: theme.textTheme.titleMedium),
                for (final message in messages.reversed)
                  ChatMessageBubble(
                    message: message,
                    speaking: speaking == message,
                    onRead: authenticated && voiceSupported && !thinking && !message.isUser && !message.isError && (speaking == null || speaking == message) ? () => onRead(message) : null,
                  ),
              ])),
                ]);
              }),
            ),
          ),
        ),
      ),
    );
  }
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
