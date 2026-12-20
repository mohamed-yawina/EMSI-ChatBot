import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

String emsiGreeting({Object? displayName, String? email}) {
  final name = displayName is String ? displayName.trim() : '';
  final validName = RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿ][A-Za-zÀ-ÖØ-öø-ÿ '\-]{0,39}$");
  if (validName.hasMatch(name)) return 'Bonjour, $name';
  final handle = email?.split('@').first.split(RegExp(r'[._-]')).first ?? '';
  if (email?.contains('@') == true && RegExp(r'^[A-Za-zÀ-ÖØ-öø-ÿ]{2,24}$').hasMatch(handle)) {
    return 'Bonjour, ${handle[0].toUpperCase()}${handle.substring(1)}';
  }
  return 'Bonjour !';
}

class EmsiBrandMark extends StatelessWidget {
  const EmsiBrandMark({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: AppTheme.brandGradient,
      borderRadius: BorderRadius.circular(size * 0.29),
      border: Border.all(color: Colors.white24),
    ),
    child: Icon(Icons.school_rounded, color: Colors.white, size: size * 0.54),
  );
}

class EmsiSectionCard extends StatelessWidget {
  const EmsiSectionCard({super.key, required this.title, required this.icon, required this.child});
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(child: Padding(
      padding: const EdgeInsets.all(AppTheme.space),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: theme.colorScheme.primaryContainer, borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: theme.colorScheme.onPrimaryContainer)),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: AppTheme.space),
        child,
      ]),
    ));
  }
}
