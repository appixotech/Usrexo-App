import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/owner_provider.dart';

class OwnerDashboardScreen extends ConsumerWidget {
  const OwnerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final listingsAsync = ref.watch(ownerListingsProvider);
    final bookingsAsync = ref.watch(ownerBookingsProvider);
    final earningsAsync = ref.watch(ownerEarningsProvider);

    final listings = listingsAsync.valueOrNull ?? [];
    final bookings = bookingsAsync.valueOrNull ?? [];
    final payouts = earningsAsync.valueOrNull ?? [];

    final pendingReqCount = bookings.where((b) => (b as Map)['status'] == 'PENDING').length;
    final ongoingCount = bookings
        .where((b) => ['CONFIRMED', 'ACTIVE', 'RETURN_PENDING'].contains((b as Map)['status']))
        .length;
    final pendingPayout = payouts
        .where((p) => (p as Map)['status'] != 'PAID')
        .fold<num>(0, (sum, p) => sum + ((p as Map)['netPayout'] as num? ?? 0));

    return RefreshIndicator(
      onRefresh: () => Future.wait([
        ref.refresh(ownerListingsProvider.future),
        ref.refresh(ownerBookingsProvider.future),
        ref.refresh(ownerEarningsProvider.future),
      ]),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: UsrexoColors.navy,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('OWNER MODE', style: TextStyle(color: UsrexoColors.orange, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
                        const SizedBox(height: 2),
                        Text(mapVal(user, 'name')?.toString() ?? 'Usrexo Owner', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                      ],
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white12,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        ref.read(appModeProvider.notifier).state = AppMode.renter;
                        ref.read(selectedTabProvider.notifier).state = 0;
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                      label: const Text('Renter', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => context.push('/owner/earnings'),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(14)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Lifetime Earnings', style: TextStyle(color: Colors.white70, fontSize: 11)),
                              const SizedBox(height: 4),
                              Text(formatINR(mapVal(user, 'totalEarnings') as num?), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => context.push('/owner/earnings'),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(14)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Eligible Payout', style: TextStyle(color: Colors.white70, fontSize: 11)),
                              const SizedBox(height: 4),
                              Text(formatINR(pendingPayout), style: const TextStyle(color: UsrexoColors.orange, fontSize: 18, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => context.push('/owner/earnings'),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('View Earnings & Payouts', style: TextStyle(color: UsrexoColors.orange, fontSize: 12, fontWeight: FontWeight.w700)),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 15, color: UsrexoColors.orange),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _StatTile(
                icon: Icons.inventory_2_rounded,
                value: '${listings.length}',
                label: 'My Items',
                onTap: () => ref.read(selectedTabProvider.notifier).state = 1,
              ),
              const SizedBox(width: 10),
              _StatTile(
                icon: Icons.inbox_rounded,
                value: '$pendingReqCount',
                label: 'Pending Req',
                color: UsrexoColors.orangeDeep,
                onTap: () => ref.read(selectedTabProvider.notifier).state = 2,
              ),
              const SizedBox(width: 10),
              _StatTile(
                icon: Icons.timelapse_rounded,
                value: '$ongoingCount',
                label: 'Ongoing',
                color: const Color(0xFF065F46),
                onTap: () => ref.read(selectedTabProvider.notifier).state = 2,
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange),
            onPressed: () => context.push('/owner/listings/new'),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add New Product for Rent'),
          ),
          const SizedBox(height: 20),
          const Text('Recent Rental Requests', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
          const SizedBox(height: 10),
          if (bookings.isEmpty)
            const Text('No booking requests yet. List an item to start earning!', style: TextStyle(fontSize: 12, color: Colors.black54))
          else
            ...bookings.take(4).map((item) {
              final b = item as Map<String, dynamic>;
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: UsrexoColors.ivoryBorder)),
                child: ListTile(
                  title: Text(mapVal(b['product'], 'name')?.toString() ?? b['code'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  subtitle: Text('${b['code']} • Earn ${formatINR(b['ownerEarnings'] as num?)}', style: const TextStyle(fontSize: 11)),
                  trailing: StatusBadge(status: b['status']?.toString() ?? 'PENDING'),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    this.color = UsrexoColors.navy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: UsrexoColors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: UsrexoColors.ivoryBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
              Text(label, style: const TextStyle(fontSize: 10, color: Colors.black54, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}
