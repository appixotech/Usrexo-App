import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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

    final isInitialLoading =
        (listingsAsync.isLoading && !listingsAsync.hasValue) ||
        (bookingsAsync.isLoading && !bookingsAsync.hasValue) ||
        (earningsAsync.isLoading && !earningsAsync.hasValue);
    final hasError = listingsAsync.hasError || bookingsAsync.hasError || earningsAsync.hasError;

    if (isInitialLoading && !hasError) {
      return const _OwnerDashboardSkeleton();
    }

    final listings = listingsAsync.valueOrNull ?? [];
    final bookings = bookingsAsync.valueOrNull ?? [];
    final payouts = earningsAsync.valueOrNull ?? [];

    final pendingReqCount = bookings.where((b) => (b as Map)['status'] == 'PENDING').length;
    final ongoingCount = bookings
        .where((b) => ['CONFIRMED', 'ACTIVE', 'RETURN_PENDING'].contains((b as Map)['status']))
        .length;
    // Live ledger math (avoids stale auth.user.totalEarnings cache)
    final lifetimeEarnings = payouts
        .where((p) => ['PAID', 'PENDING', 'PROCESSING'].contains((p as Map)['status']))
        .fold<num>(0, (sum, p) => sum + ((p as Map)['netPayout'] as num? ?? 0));
    final pendingPayout = payouts
        .where((p) => ['PENDING', 'PROCESSING'].contains((p as Map)['status']))
        .fold<num>(0, (sum, p) => sum + ((p as Map)['netPayout'] as num? ?? 0));

    final payoutMethod = mapVal(user, 'payoutMethod')?.toString() ?? '';
    final hasPayoutAccount = (payoutMethod == 'UPI' &&
            (mapVal(user, 'payoutUpiId')?.toString().trim().isNotEmpty ?? false)) ||
        (payoutMethod == 'BANK' &&
            (mapVal(user, 'payoutAccountNumber')?.toString().trim().isNotEmpty ?? false));

    // Prioritize PENDING requests first while preserving newest-first order
    final sortedRecent = [
      ...bookings.where((b) => (b as Map)['status'] == 'PENDING'),
      ...bookings.where((b) => (b as Map)['status'] != 'PENDING'),
    ];

    return RefreshIndicator(
      onRefresh: () => Future.wait([
        ref.refresh(ownerListingsProvider.future),
        ref.refresh(ownerBookingsProvider.future),
        ref.refresh(ownerEarningsProvider.future),
      ]),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (hasError) ...[
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                ref.invalidate(ownerListingsProvider);
                ref.invalidate(ownerBookingsProvider);
                ref.invalidate(ownerEarningsProvider);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 17, color: Color(0xFFBE123C)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Some dashboard data could not load. Tap to retry.',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFFBE123C), fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(Icons.refresh_rounded, size: 17, color: Color(0xFFBE123C)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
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
                              Text(formatINR(lifetimeEarnings), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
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
                              const Text('Pending Payout', style: TextStyle(color: Colors.white70, fontSize: 11)),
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
          if (!hasPayoutAccount) ...[
            Material(
              color: const Color(0xFFFFFBF0),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push('/owner/earnings'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: UsrexoColors.orange.withValues(alpha: 0.45)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.account_balance_wallet_outlined, size: 19, color: UsrexoColors.orangeDeep),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add your UPI or Bank Account',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                            ),
                            SizedBox(height: 1),
                            Text(
                              'Link a payout account to receive rental earnings seamlessly.',
                              style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'Add',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep),
                      ),
                      Icon(Icons.chevron_right_rounded, size: 18, color: UsrexoColors.orangeDeep),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (pendingReqCount > 0) ...[
            Material(
              color: UsrexoColors.orangeSoft,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => ref.read(selectedTabProvider.notifier).state = 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: UsrexoColors.orange.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active_rounded, size: 18, color: UsrexoColors.orangeDeep),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pendingReqCount == 1
                              ? '1 rental request waiting for your response'
                              : '$pendingReqCount rental requests waiting for your response',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: UsrexoColors.orangeDeep),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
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
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Recent Rental Requests',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy),
                ),
              ),
              if (bookings.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: UsrexoColors.orangeDeep,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => ref.read(selectedTabProvider.notifier).state = 2,
                  icon: const Text('View all', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  label: const Icon(Icons.arrow_forward_rounded, size: 14),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (sortedRecent.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(
                color: UsrexoColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: UsrexoColors.ivoryBorder),
              ),
              child: const Column(
                children: [
                  Icon(Icons.inbox_outlined, size: 28, color: Colors.black38),
                  SizedBox(height: 8),
                  Text(
                    'No booking requests yet',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: UsrexoColors.navy),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'List an item to start receiving requests and earning.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: Colors.black54),
                  ),
                ],
              ),
            )
          else
            ...sortedRecent.take(4).map((item) {
              final b = item as Map<String, dynamic>;
              final product = b['product'] as Map<String, dynamic>?;
              final imgs = (product?['images'] as List?) ?? [];
              final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
              final renterName = mapVal(b['renter'], 'name')?.toString() ?? 'Renter';
              final status = b['status']?.toString() ?? 'PENDING';
              final isPending = status == 'PENDING';
              final startDt = DateTime.tryParse(b['startDate']?.toString() ?? '');
              final endDt = DateTime.tryParse(b['endDate']?.toString() ?? '');
              final dateFmt = DateFormat('d MMM');
              final dateRange = (startDt != null && endDt != null)
                  ? (DateUtils.isSameDay(startDt, endDt)
                      ? dateFmt.format(startDt)
                      : '${dateFmt.format(startDt)} – ${dateFmt.format(endDt)}')
                  : '';

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: isPending ? const Color(0xFFFFFBF5) : UsrexoColors.white,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => context.push('/bookings/${b['id']}'),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isPending
                              ? UsrexoColors.orange.withValues(alpha: 0.45)
                              : UsrexoColors.ivoryBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          UsrexoImage(url: thumb, width: 48, height: 48, borderRadius: 12),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product?['name']?.toString() ?? b['code'].toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: UsrexoColors.navy),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  dateRange.isNotEmpty ? '$renterName • $dateRange' : '$renterName • ${b['code']}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w500),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Earn ${formatINR(b['ownerEarnings'] as num?)}',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              StatusBadge(status: status),
                              const SizedBox(height: 6),
                              const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.black38),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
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

class _OwnerDashboardSkeleton extends StatelessWidget {
  const _OwnerDashboardSkeleton();

  Widget _box({double? width, required double height, double radius = 16}) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFEDE8DF),
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _box(height: 176, radius: 22),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: _box(height: 82)),
            const SizedBox(width: 10),
            Expanded(child: _box(height: 82)),
            const SizedBox(width: 10),
            Expanded(child: _box(height: 82)),
          ],
        ),
        const SizedBox(height: 16),
        _box(height: 48, radius: 14),
        const SizedBox(height: 20),
        _box(width: 170, height: 18, radius: 8),
        const SizedBox(height: 10),
        _box(height: 76),
        const SizedBox(height: 10),
        _box(height: 76),
      ],
    );
  }
}
