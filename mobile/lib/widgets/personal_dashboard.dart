import 'package:flutter/material.dart';

import '../models/conversation_models.dart';
import '../theme/app_theme.dart';
import 'emsi_brand.dart';

class PersonalDashboard extends StatelessWidget {
  const PersonalDashboard({
    super.key,
    required this.email,
    required this.stats,
    required this.recentConversations,
    required this.isLoading,
    this.errorMessage,
    required this.onNewConversation,
    required this.onOpenConversation,
    required this.onHistory,
    required this.onRetry,
    this.onVoiceAvatar,
    this.onCampusMap,
    this.onConnectivity,
    this.onNfc,
    this.onCamera,
    this.displayName,
  });

  final String? email;
  final DashboardStats? stats;
  final List<ConversationSummary> recentConversations;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onNewConversation;
  final ValueChanged<ConversationSummary> onOpenConversation;
  final VoidCallback onHistory;
  final VoidCallback onRetry;
  final VoidCallback? onVoiceAvatar;
  final VoidCallback? onCampusMap;
  final VoidCallback? onConnectivity;
  final VoidCallback? onNfc;
  final VoidCallback? onCamera;
  final Object? displayName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.contentWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 36),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(gradient: AppTheme.brandGradient, borderRadius: BorderRadius.circular(24)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const EmsiBrandMark(size: 42), const SizedBox(width: 12), Expanded(child: Text('Votre espace EMSI', style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)))]),
            const SizedBox(height: 12),
            Text(emsiGreeting(displayName: displayName, email: email), style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(
              key: const ValueKey('dashboard-user-email'),
              email ?? 'votre espace EMSI',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Reprenez une conversation ou interrogez la brochure EMSI.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 22),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('dashboard-new-conversation'),
                onPressed: isLoading ? null : onNewConversation,
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppTheme.greenDark),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Nouvelle conversation'),
              ),
            ),
              ]),
            ),
            const SizedBox(height: 26),
            if (isLoading && stats == null)
              const Center(child: CircularProgressIndicator())
            else if (errorMessage != null && stats == null)
              Card(
                child: ListTile(
                  leading: Icon(Icons.cloud_off_outlined, color: colors.error),
                  title: Text(errorMessage!),
                  trailing: TextButton(
                    onPressed: onRetry,
                    child: const Text('Réessayer'),
                  ),
                ),
              )
            else if (stats != null)
              LayoutBuilder(
                builder: (context, constraints) {
                  final count = constraints.maxWidth < 560 ? 2 : 4;
                  final gap = 10.0;
                  final width =
                      (constraints.maxWidth - gap * (count - 1)) / count;
                  final items = [
                    (
                      'Conversations',
                      stats!.conversationCount,
                      Icons.forum_outlined,
                    ),
                    ('Messages', stats!.messageCount, Icons.chat_outlined),
                    (
                      'Favoris',
                      stats!.favoriteCount,
                      Icons.star_outline_rounded,
                    ),
                    (
                      'Dernière activité',
                      stats!.lastActivity == null
                          ? '—'
                          : _formatDate(stats!.lastActivity!),
                      Icons.schedule_rounded,
                    ),
                  ];
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final item in items)
                        SizedBox(
                          width: width,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(15),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(item.$3, color: colors.primary),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${item.$2}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    item.$1,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 28),
            LayoutBuilder(
              builder: (context, constraints) {
                final title = Text(
                  'Conversations récentes',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                );
                final historyButton = TextButton.icon(
                  onPressed: onHistory,
                  icon: const Icon(Icons.history_rounded),
                  label: const Text('Historique dans la barre latérale'),
                );
                if (constraints.maxWidth < 540) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [title, historyButton],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: title),
                    historyButton,
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            if (recentConversations.isEmpty && !isLoading)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Vos conversations enregistrées apparaîtront ici.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              for (final conversation in recentConversations.take(5))
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey('dashboard-conversation-${conversation.id}'),
                    leading: Icon(
                      conversation.isFavorite
                          ? Icons.star_rounded
                          : Icons.chat_bubble_outline_rounded,
                      color: conversation.isFavorite
                          ? colors.tertiary
                          : colors.primary,
                    ),
                    title: Text(
                      conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      conversation.lastMessage ?? 'Aucun message',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(_formatDate(conversation.updatedAt)),
                    onTap: () => onOpenConversation(conversation),
                  ),
                ),
            if (onVoiceAvatar != null || onCampusMap != null || onConnectivity != null || onCamera != null || onNfc != null) ...[
              const SizedBox(height: 28),
              Text('Accès rapide', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth >= 720 ? 3 : constraints.maxWidth >= 440 ? 2 : 1;
                final width = (constraints.maxWidth - 12 * (columns - 1)) / columns;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final item in [
                    ('Assistant IA', 'Nouvelle conversation', Icons.chat_bubble_outline, isLoading ? null : onNewConversation),
                    ('Assistant vocal', 'Dicter une question', Icons.mic, onVoiceAvatar),
                    ('Caméra', 'Interroger une image', Icons.photo_camera, onCamera),
                    ('Carte des campus', 'Localisation et itinéraires', Icons.map, onCampusMap),
                    ('Bluetooth BLE', 'Rechercher des appareils', Icons.bluetooth, onConnectivity),
                    ('NFC', 'Lire un tag', Icons.nfc, onNfc),
                  ])
                    if (item.$4 != null)
                      SizedBox(width: width, child: Card(child: ListTile(
                        key: ValueKey('dashboard-shortcut-${item.$1}'),
                        leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(10)), child: Icon(item.$3, color: colors.onPrimaryContainer)),
                        title: Text(item.$1), subtitle: Text(item.$2),
                        trailing: const Icon(Icons.arrow_forward_rounded), onTap: item.$4,
                      ))),
                ]);
              }),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }
}
