import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';

final notificationsProvider = FutureProvider<List<dynamic>>((ref) async {
  final res = await ref.watch(dioProvider).get('/notifications');
  return List<dynamic>.from(res.data);
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(dioProvider).patch('/notifications/read-all');
              ref.invalidate(notificationsProvider);
            },
            child: const Text('Mark all read', style: TextStyle(color: UsrexoColors.orangeDeep, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => EmptyStateCard(
          icon: Icons.notifications_off_outlined,
          title: 'Could not load notifications',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(notificationsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateCard(
              icon: Icons.notifications_none_rounded,
              title: 'All caught up',
              subtitle: 'Booking requests, payment confirmations, and return reminders will show up here.',
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(notificationsProvider),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final n = items[i] as Map<String, dynamic>;
                final read = n['read'] == true;
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  color: read ? UsrexoColors.white : UsrexoColors.orangeSoft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: UsrexoColors.ivoryBorder),
                  ),
                  child: ListTile(
                    onTap: () async {
                      await ref.read(dioProvider).patch('/notifications/${n['id']}/read');
                      ref.invalidate(notificationsProvider);
                      final bookingId = n['bookingId']?.toString();
                      if (bookingId != null && context.mounted) {
                        context.push('/bookings/$bookingId');
                      }
                    },
                    leading: Icon(
                      n['type'] == 'PAYMENT' ? Icons.account_balance_wallet_rounded : Icons.notifications_active_rounded,
                      color: read ? Colors.black45 : UsrexoColors.orangeDeep,
                    ),
                    title: Text(n['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    subtitle: Text(n['message']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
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
