import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../owner/providers/owner_provider.dart';
import '../data/bookings_repository.dart';
import '../providers/bookings_provider.dart';

class BookingsListScreen extends ConsumerWidget {
  final bool asOwner;
  const BookingsListScreen({super.key, this.asOwner = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(asOwner ? ownerBookingsProvider : renterBookingsProvider);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => EmptyStateCard(
        icon: Icons.error_outline_rounded,
        title: 'Could not load bookings',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(asOwner ? ownerBookingsProvider : renterBookingsProvider),
      ),
      data: (items) {
        if (items.isEmpty) {
          return EmptyStateCard(
            icon: Icons.calendar_today_outlined,
            title: asOwner ? 'No rental requests yet' : 'No bookings yet',
            subtitle: asOwner
                ? 'Requests for your listed items will appear here.'
                : 'Find cameras, laptops & tools nearby and send your first booking request.',
          );
        }

        return RefreshIndicator(
          onRefresh: () => ref.refresh((asOwner ? ownerBookingsProvider : renterBookingsProvider).future),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final b = items[i] as Map<String, dynamic>;
              final status = b['status']?.toString() ?? 'PENDING';
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(color: UsrexoColors.ivoryBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(b['code']?.toString() ?? '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54)),
                          StatusBadge(status: status),
                        ],
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => context.push('/bookings/${b['id']}'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(mapVal(b['product'], 'name')?.toString() ?? 'Item', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                            const SizedBox(height: 4),
                            Text(
                              asOwner
                                  ? 'Earn ${formatINR(b['ownerEarnings'] as num?)} • Renter: ${mapVal(b['renter'], 'name') ?? ''}'
                                  : 'Total ${formatINR(b['totalPayable'] as num?)} • Owner: ${mapVal(b['owner'], 'name') ?? ''}',
                              style: const TextStyle(fontSize: 12, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                      if (asOwner && status == 'PENDING') ...[
                        const Divider(height: 18, color: UsrexoColors.ivoryBorder),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () async {
                                  await ref.read(bookingsRepositoryProvider).ownerRespond(b['id'].toString(), 'reject');
                                  if (!context.mounted) return;
                                  DataSync.refreshAfterBookingChange(ref, b['id'].toString());
                                },
                                child: const Text('Reject'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () async {
                                  await ref.read(bookingsRepositoryProvider).ownerRespond(b['id'].toString(), 'accept');
                                  if (!context.mounted) return;
                                  DataSync.refreshAfterBookingChange(ref, b['id'].toString());
                                },
                                child: const Text('Accept'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
