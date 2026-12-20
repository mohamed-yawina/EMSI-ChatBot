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
              child: ListView(padding: const EdgeInsets.all(20), children: [
                Text(greeting, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('Assistant documentaire · Mode agentique', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Card(child: Padding(padding: const EdgeInsets.all(AppTheme.space), child: Column(children: [
                VoiceAvatarOrb(phase: phase),
                Semantics(liveRegion: true, child: Text(switch (phase) {
                  VoiceAvatarPhase.idle => 'Prêt à vous écouter',
                  VoiceAvatarPhase.listening => 'Écoute en cours',
                  VoiceAvatarPhase.thinking => 'Recherche documentaire en cours',
                  VoiceAvatarPhase.speaking => 'Lecture en cours',
                  VoiceAvatarPhase.error => 'Une erreur est survenue',
                }, textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
                ]))),
                if (error != null) Text(error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
                if (!voiceSupported) const Text('Audio indisponible sur cette plateforme. Vous pouvez saisir votre question.', textAlign: TextAlign.center),
                const SizedBox(height: 20),
                TextField(
                  controller: controller,
                  enabled: !thinking,
                  minLines: 2,
                  maxLines: 5,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.4, color: theme.colorScheme.onSurface),
                  onChanged: (_) { if (listening) onStop(); },
                  decoration: const InputDecoration(labelText: 'Votre question', hintText: 'Dictez ou saisissez votre question', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.primary, foregroundColor: theme.colorScheme.onPrimary), onPressed: voiceSupported && !thinking && !playing && !listening ? onMicrophone : null, icon: const Icon(Icons.mic), label: const Text('Dicter')),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.primary), onPressed: listening || playing ? onStop : null, icon: const Icon(Icons.stop), label: const Text('Arrêter audio')),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) => FilledButton.tonalIcon(style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.secondaryContainer, foregroundColor: theme.colorScheme.onSecondaryContainer), onPressed: thinking || value.text.trim().isEmpty ? null : onSend, icon: const Icon(Icons.send), label: const Text('Envoyer')),
                  ),
                ]),
                const SizedBox(height: 24),
                if (messages.isNotEmpty) Text('Conversation', style: theme.textTheme.titleMedium),
                for (final message in messages.reversed)
                  ChatMessageBubble(
                    message: message,
                    speaking: speaking == message,
                    onRead: voiceSupported && !thinking && !message.isUser && !message.isError ? () => onRead(message) : null,
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class VoiceAvatarOrb extends StatefulWidget {
  const VoiceAvatarOrb({super.key, required this.phase});
  final VoiceAvatarPhase phase;

  @override
  State<VoiceAvatarOrb> createState() => _VoiceAvatarOrbState();
}

class _VoiceAvatarOrbState extends State<VoiceAvatarOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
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
    final colors = Theme.of(context).colorScheme;
    final (color, background, foreground, icon, strength) = switch (widget.phase) {
      VoiceAvatarPhase.idle => (colors.primary, colors.primaryContainer, colors.onPrimaryContainer, Icons.auto_awesome, 0.035),
      VoiceAvatarPhase.listening => (colors.tertiary, colors.tertiaryContainer, colors.onTertiaryContainer, Icons.mic, 0.12),
      VoiceAvatarPhase.thinking => (colors.secondary, colors.secondaryContainer, colors.onSecondaryContainer, Icons.hourglass_top, 0.07),
      VoiceAvatarPhase.speaking => (colors.primary, colors.primaryContainer, colors.onPrimaryContainer, Icons.graphic_eq, 0.15),
      VoiceAvatarPhase.error => (colors.error, colors.errorContainer, colors.onErrorContainer, Icons.error_outline, 0.0),
    };
    return SizedBox(height: 190, child: Center(
      child: AnimatedBuilder(animation: _pulse, builder: (context, _) {
        final speed = switch (widget.phase) { VoiceAvatarPhase.listening => 2, VoiceAvatarPhase.speaking => 3, _ => 1 };
        final wave = (1 + math.sin(_pulse.value * math.pi * 2 * speed)) / 2;
        return Stack(alignment: Alignment.center, children: [
          for (var i = 0; i < 3; i++)
            Container(width: 125 + i * 20 + wave * strength * 100, height: 125 + i * 20 + wave * strength * 100,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color.withValues(alpha: 0.32 - i * 0.08)))),
          Transform.scale(scale: 1 + wave * strength, child: Container(
            width: 120, height: 120,
            decoration: BoxDecoration(shape: BoxShape.circle,
              gradient: widget.phase == VoiceAvatarPhase.error ? null : const RadialGradient(center: Alignment(-0.5, -0.55), radius: 1.1, colors: [Color(0xFF16875B), Color(0xFF075C3D), Color(0xFF042D20)]),
              color: background,
              border: Border.all(color: color.withValues(alpha: 0.8), width: 2),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.38), blurRadius: 32, spreadRadius: 3)]),
            child: Icon(icon, size: 48, color: widget.phase == VoiceAvatarPhase.error ? foreground : Colors.white),
          )),
        ]);
      }),
    ));
  }
}
