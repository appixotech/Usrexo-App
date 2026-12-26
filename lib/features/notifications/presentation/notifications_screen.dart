import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';

final notificationsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/notifications');
  return List<dynamic>.from(res.data);
});

String _relativeTime(dynamic raw) {
  if (raw == null) return '';
  final dt = DateTime.tryParse(raw.toString())?.toLocal();
  if (dt == null) return '';
  final now = DateTime.now();
  final diff = now.difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24 && dt.day == now.day) return '${diff.inHours}h ago';
  final yesterday = now.subtract(const Duration(days: 1));
  if (dt.year == yesterday.year && dt.month == yesterday.month && dt.day == yesterday.day) {
    return 'Yesterday';
  }
  return DateFormat('d MMM').format(dt);
}

IconData _iconForType(String type) {
  return switch (type) {
    'PAYMENT' => Icons.account_balance_wallet_rounded,
    'CHAT' => Icons.chat_bubble_rounded,
    'BOOKING' => Icons.calendar_today_rounded,
    _ => Icons.notifications_active_rounded,
  };
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);
    final items = async.valueOrNull ?? [];
    final hasUnread = items.any((n) => (n as Map)['read'] != true);

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      appBar: AppBar(
        backgroundColor: UsrexoColors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Notifications',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
        ),
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref.read(dioProvider).patch('/notifications/read-all');
                  ref.invalidate(notificationsProvider);
                } catch (e) {
                  messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
                }
              },
              child: const Text(
                'Mark all read',
                style: TextStyle(color: UsrexoColors.orangeDeep, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
        error: (_, __) => EmptyStateCard(
          icon: Icons.notifications_off_outlined,
          title: 'Could not load notifications',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(notificationsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.refresh(notificationsProvider.future),
              child: ListView(
                children: const [
                  SizedBox(height: 64),
                  EmptyStateCard(
                    icon: Icons.notifications_none_rounded,
                    title: 'All caught up',
                    subtitle: 'Booking requests, payment confirmations, and return reminders will show up here.',
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.refresh(notificationsProvider.future),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final n = list[i] as Map<String, dynamic>;
                final read = n['read'] == true;
                final type = n['type']?.toString() ?? '';
                final timeLabel = _relativeTime(n['createdAt']);
                final bookingId = n['bookingId']?.toString();

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: read ? UsrexoColors.white : const Color(0xFFFFFBF5),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: read ? UsrexoColors.ivoryBorder : UsrexoColors.orange.withValues(alpha: 0.4),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      if (!read) {
                        try {
                          await ref.read(dioProvider).patch('/notifications/${n['id']}/read');
                          ref.invalidate(notificationsProvider);
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
                          }
                        }
                      }
                      if (!context.mounted) return;
                      if (bookingId != null && bookingId.isNotEmpty) {
                        final title = n['title']?.toString().toLowerCase() ?? '';
                        if (type == 'PAYMENT' && title.contains('payout')) {
                          context.push('/owner/earnings');
                        } else {
                          context.push('/bookings/$bookingId');
                        }
                      } else if (type == 'CHAT') {
                        ref.read(selectedTabProvider.notifier).state = 3;
                        context.pop();
                      } else if (type == 'SYSTEM') {
                        final title = n['title']?.toString().toLowerCase() ?? '';
                        if (title.contains('ticket')) {
                          context.push('/profile/support');
                        } else if (title.contains('listing')) {
                          ref.read(appModeProvider.notifier).state = AppMode.owner;
                          ref.read(selectedTabProvider.notifier).state = 1;
                          context.pop();
                        }
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 19,
                            backgroundColor: read ? UsrexoColors.ivory : UsrexoColors.orangeSoft,
                            child: Icon(
                              _iconForType(type),
                              size: 18,
                              color: read ? Colors.black45 : UsrexoColors.orangeDeep,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        n['title']?.toString() ?? '',
                                        style: TextStyle(
                                          fontWeight: read ? FontWeight.w700 : FontWeight.w800,
                                          fontSize: 13,
                                          color: UsrexoColors.navy,
                                        ),
                                      ),
                                    ),
                                    if (timeLabel.isNotEmpty)
                                      Text(
                                        timeLabel,
                                        style: const TextStyle(fontSize: 10.5, color: Colors.black45, fontWeight: FontWeight.w600),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  n['message']?.toString() ?? '',
                                  style: const TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                          if (!read) ...[
                            const SizedBox(width: 8),
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(top: 5),
                              decoration: const BoxDecoration(
                                color: UsrexoColors.orange,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
