import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../owner/providers/owner_provider.dart';

class OwnerEarningsScreen extends ConsumerWidget {
  const OwnerEarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final payoutsAsync = ref.watch(ownerEarningsProvider);

    return payoutsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => EmptyStateCard(
        icon: Icons.error_outline,
        title: 'Could not load earnings',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(ownerEarningsProvider),
      ),
      data: (payouts) {
        final gross = payouts.fold<num>(0, (s, p) => s + ((p as Map)['grossRental'] as num? ?? 0));
        final fee = payouts.fold<num>(0, (s, p) => s + ((p as Map)['commissionDeducted'] as num? ?? 0));
        final net = payouts.fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));

        return RefreshIndicator(
          onRefresh: () => ref.refresh(ownerEarningsProvider.future),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: UsrexoColors.navy, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Lifetime Net Earnings', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(formatINR((mapVal(user, 'totalEarnings') as num? ?? 0) + net), style: const TextStyle(color: UsrexoColors.orange, fontSize: 26, fontWeight: FontWeight.w800)),
                  const Divider(height: 22, color: Colors.white24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Gross: ${formatINR(gross)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      Text('Commission: ${formatINR(fee)}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Payout History', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
            const SizedBox(height: 10),
            if (payouts.isEmpty)
              const Text('No payouts yet.', style: TextStyle(fontSize: 12, color: Colors.black54))
            else
              ...payouts.map((item) {
                final po = item as Map<String, dynamic>;
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: UsrexoColors.ivoryBorder)),
                  child: ListTile(
                    title: Text(mapVal(po['booking'], 'code')?.toString() ?? po['id'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text('Gross ${formatINR(po['grossRental'] as num?)} − Fee ${formatINR(po['commissionDeducted'] as num?)}', style: const TextStyle(fontSize: 11)),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatINR(po['netPayout'] as num?), style: const TextStyle(fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                        StatusBadge(status: po['status']?.toString() ?? 'PENDING'),
                      ],
                    ),
                  ),
                );
              }),
          ],
          ),
        );
      },
    );
  }
}
