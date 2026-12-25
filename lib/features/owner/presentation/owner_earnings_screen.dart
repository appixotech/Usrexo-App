import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../owner/providers/owner_provider.dart';

class OwnerEarningsScreen extends ConsumerStatefulWidget {
  const OwnerEarningsScreen({super.key});

  @override
  ConsumerState<OwnerEarningsScreen> createState() => _OwnerEarningsScreenState();
}

class _OwnerEarningsScreenState extends ConsumerState<OwnerEarningsScreen> {
  String _filter = 'all'; // all | pending | paid | on_hold

  bool _matchesFilter(String status) {
    return switch (_filter) {
      'pending' => status == 'PENDING' || status == 'PROCESSING',
      'paid' => status == 'PAID',
      'on_hold' => status == 'ON_HOLD',
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final payoutsAsync = ref.watch(ownerEarningsProvider);
    final dateFmt = DateFormat('d MMM yyyy');

    return payoutsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
      error: (_, __) => EmptyStateCard(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load earnings',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(ownerEarningsProvider),
      ),
      data: (payouts) {
        if (payouts.isEmpty) {
          return RefreshIndicator(
            onRefresh: () => ref.refresh(ownerEarningsProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                SizedBox(height: 60),
                EmptyStateCard(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'No payouts yet',
                  subtitle: 'Earnings from completed rentals will appear here automatically after return confirmation.',
                ),
              ],
            ),
          );
        }

        // Single source of truth: sum strictly from payouts ledger (fixes double-counting bug)
        final validPayouts = payouts.where((p) => ['PAID', 'PENDING', 'PROCESSING'].contains((p as Map)['status']));
        final gross = validPayouts.fold<num>(0, (s, p) => s + ((p as Map)['grossRental'] as num? ?? 0));
        final fee = validPayouts.fold<num>(0, (s, p) => s + ((p as Map)['commissionDeducted'] as num? ?? 0));
        final net = validPayouts.fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));

        final paidOut = payouts
            .where((p) => (p as Map)['status'] == 'PAID')
            .fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));
        final pendingAmt = payouts
            .where((p) => ['PENDING', 'PROCESSING'].contains((p as Map)['status']))
            .fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));
        final onHoldAmt = payouts
            .where((p) => (p as Map)['status'] == 'ON_HOLD')
            .fold<num>(0, (s, p) => s + ((p as Map)['netPayout'] as num? ?? 0));

        final pendingCount = payouts.where((p) => ['PENDING', 'PROCESSING'].contains((p as Map)['status'])).length;
        final paidCount = payouts.where((p) => (p as Map)['status'] == 'PAID').length;
        final onHoldCount = payouts.where((p) => (p as Map)['status'] == 'ON_HOLD').length;

        final filtered = payouts
            .where((p) => _matchesFilter((p as Map)['status']?.toString() ?? 'PENDING'))
            .toList();

        return RefreshIndicator(
          onRefresh: () => ref.refresh(ownerEarningsProvider.future),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Navy Hero Earnings Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: UsrexoColors.navy,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Lifetime Net Earnings', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(
                      formatINR(net),
                      style: const TextStyle(color: UsrexoColors.orange, fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Paid Out', style: TextStyle(color: Colors.white60, fontSize: 10.5)),
                                const SizedBox(height: 2),
                                Text(formatINR(paidOut), style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 14.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Pending Payout', style: TextStyle(color: Colors.white60, fontSize: 10.5)),
                                const SizedBox(height: 2),
                                Text(formatINR(pendingAmt), style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 22, color: Colors.white24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Gross Rental: ${formatINR(gross)}', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                        Text('Platform Fee: ${formatINR(fee)}', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ],
                ),
              ),

              if (onHoldAmt > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECDD3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.pause_circle_outline_rounded, size: 16, color: Color(0xFFBE123C)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${formatINR(onHoldAmt)} currently on hold pending review or dispute resolution.',
                          style: const TextStyle(fontSize: 11, color: Color(0xFFBE123C), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (pendingAmt > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: UsrexoColors.navySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 15, color: UsrexoColors.navy),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Completed payouts stay Pending for a 24h cooling window before settlement.',
                          style: TextStyle(fontSize: 11, color: UsrexoColors.navy, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              const Text('Payout History', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
              const SizedBox(height: 10),

              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _EarningsFilterChip(label: 'All (${payouts.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                    const SizedBox(width: 8),
                    _EarningsFilterChip(label: 'Pending ($pendingCount)', selected: _filter == 'pending', onTap: () => setState(() => _filter = 'pending')),
                    const SizedBox(width: 8),
                    _EarningsFilterChip(label: 'Paid ($paidCount)', selected: _filter == 'paid', onTap: () => setState(() => _filter = 'paid')),
                    if (onHoldCount > 0) ...[
                      const SizedBox(width: 8),
                      _EarningsFilterChip(label: 'On Hold ($onHoldCount)', selected: _filter == 'on_hold', onTap: () => setState(() => _filter = 'on_hold')),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: EmptyStateCard(
                    icon: Icons.filter_list_off_rounded,
                    title: 'No payouts in this filter',
                    subtitle: 'Switch back to All to see your complete payout history.',
                  ),
                )
              else
                ...filtered.map((item) {
                  final po = item as Map<String, dynamic>;
                  final bookingId = po['bookingId']?.toString();
                  final code = mapVal(po['booking'], 'code')?.toString() ?? po['id'].toString();
                  final prodName = mapVal(mapVal(po['booking'], 'product'), 'name')?.toString();
                  final dt = DateTime.tryParse(po['createdAt']?.toString() ?? '')?.toLocal();
                  final bank = po['bankAccount']?.toString().trim() ?? '';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: UsrexoColors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: UsrexoColors.ivoryBorder),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: (bookingId != null && bookingId.isNotEmpty)
                          ? () => context.push('/bookings/$bookingId')
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    prodName ?? code,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatINR(po['netPayout'] as num?),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Color(0xFF065F46)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [code, if (dt != null) dateFmt.format(dt), if (bank.isNotEmpty) bank].join(' • '),
                              style: const TextStyle(fontSize: 11, color: Colors.black54),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Gross ${formatINR(po['grossRental'] as num?)} − Fee ${formatINR(po['commissionDeducted'] as num?)}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.black54),
                                  ),
                                ),
                                StatusBadge(status: po['status']?.toString() ?? 'PENDING'),
                              ],
                            ),
                          ],
                        ),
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

class _EarningsFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _EarningsFilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? UsrexoColors.navy : UsrexoColors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? UsrexoColors.navy : UsrexoColors.ivoryBorder),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : UsrexoColors.navy),
        ),
      ),
    );
  }
}
