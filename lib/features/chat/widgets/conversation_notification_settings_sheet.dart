import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/messaging_api_service.dart';

Future<void> showConversationNotificationSettingsSheet(
  BuildContext context, {
  required String conversationId,
}) async {
  final api = context.read<MessagingApiService>();
  Map<String, dynamic>? current;
  try {
    current = await api.getConversationNotificationSettings(conversationId);
  } catch (_) {
    // The sheet remains usable on older servers; selecting a duration will
    // still show the server's actionable error if the endpoint is unavailable.
  }
  if (!context.mounted) return;
  final muted = current?['muted'] == true;
  final until = current?['mutedUntil']?.toString();
  final status = muted
      ? (until == null ? 'Muted until you turn it back on' : 'Muted temporarily')
      : 'Notifications are on';

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = Theme.of(sheetContext).colorScheme;
      Future<void> setMute(DateTime? mutedUntil) async {
        try {
          await api.updateConversationNotificationSettings(
            conversationId,
            muted: mutedUntil != null,
            mutedUntil: mutedUntil,
          );
          if (sheetContext.mounted) Navigator.pop(sheetContext);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(mutedUntil == null
                    ? 'Conversation notifications turned on'
                    : 'Conversation notifications muted'),
              ),
            );
          }
        } catch (error) {
          if (sheetContext.mounted) {
            ScaffoldMessenger.of(sheetContext).showSnackBar(
              SnackBar(content: Text('Could not update notifications: $error')),
            );
          }
        }
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Message notifications', style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(status, style: TextStyle(color: colors.onSurfaceVariant)),
              const SizedBox(height: 14),
              if (muted) ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Turn notifications back on'),
                onTap: () => setMute(null),
              ),
              ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: const Text('Mute for 1 hour'),
                onTap: () => setMute(DateTime.now().add(const Duration(hours: 1))),
              ),
              ListTile(
                leading: const Icon(Icons.nightlight_outlined),
                title: const Text('Mute for 8 hours'),
                onTap: () => setMute(DateTime.now().add(const Duration(hours: 8))),
              ),
              ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: const Text('Mute for 1 week'),
                onTap: () => setMute(DateTime.now().add(const Duration(days: 7))),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_off_outlined),
                title: const Text('Mute until I turn it back on'),
                onTap: () async {
                  try {
                    await api.updateConversationNotificationSettings(conversationId, muted: true);
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                  } catch (error) {
                    if (sheetContext.mounted) ScaffoldMessenger.of(sheetContext).showSnackBar(SnackBar(content: Text('Could not update notifications: $error')));
                  }
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
