import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../owner/providers/owner_provider.dart';
import '../data/bookings_repository.dart';
import '../providers/bookings_provider.dart';

String _fmtDateRange(dynamic startRaw, dynamic endRaw) {
  final s = startRaw != null ? DateTime.tryParse(startRaw.toString())?.toLocal() : null;
  final e = endRaw != null ? DateTime.tryParse(endRaw.toString())?.toLocal() : null;
  if (s == null && e == null) return '';
  final fmt = DateFormat('d MMM');
  if (s != null && e != null) {
    if (s.year == e.year && s.month == e.month && s.day == e.day) return fmt.format(s);
    return '${fmt.format(s)} – ${fmt.format(e)}';
  }
  return fmt.format((s ?? e)!);
}

class BookingsListScreen extends ConsumerStatefulWidget {
  final bool asOwner;
  const BookingsListScreen({super.key, required this.asOwner});

  @override
  ConsumerState<BookingsListScreen> createState() => _BookingsListScreenState();
}

class _BookingsListScreenState extends ConsumerState<BookingsListScreen> {
  String _filter = 'all'; // all | pending | active | completed | closed
  final Set<String> _busyIds = {};

  bool _matchesFilter(String status) {
    return switch (_filter) {
      'pending' => status == 'PENDING' || status == 'ACCEPTED' || status == 'PAYMENT_PENDING',
      'active' => status == 'CONFIRMED' || status == 'ACTIVE' || status == 'RETURN_PENDING' || status == 'DISPUTED',
      'completed' => status == 'COMPLETED',
      'closed' => status == 'CANCELLED' || status == 'REJECTED',
      _ => true,
    };
  }

  String? _respondCountdown(dynamic raw) {
    if (raw == null) return null;
    final dt = DateTime.tryParse(raw.toString())?.toLocal();
    if (dt == null) return null;
    final diff = dt.difference(DateTime.now());
    if (diff.isNegative) return 'Response overdue';
    if (diff.inHours >= 1) return 'Respond in ${diff.inHours}h';
    final mins = diff.inMinutes.clamp(1, 59);
    return 'Respond in ${mins}m';
  }

  Future<void> _respond(Map<String, dynamic> b, String decision) async {
    final id = b['id'].toString();
    if (_busyIds.contains(id)) return;

    if (decision == 'reject') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject request?'),
          content: Text('Decline ${b['code']} from ${mapVal(b['renter'], 'name') ?? 'this renter'}? This cannot be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFBE123C)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    setState(() => _busyIds.add(id));
    try {
      await ref.read(bookingsRepositoryProvider).ownerRespond(id, decision);
      if (!mounted) return;
      DataSync.refreshAfterBookingChange(ref, id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'accept'
                ? 'Request accepted! The renter can now pay to confirm.'
                : 'Request rejected.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final asOwner = widget.asOwner;
    final async = ref.watch(asOwner ? ownerBookingsProvider : renterBookingsProvider);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
      error: (_, __) => EmptyStateCard(
        icon: Icons.error_outline_rounded,
        title: 'Could not load bookings',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(asOwner ? ownerBookingsProvider : renterBookingsProvider),
      ),
      data: (items) {
        final pendingCount = items.where((b) => ['PENDING', 'ACCEPTED', 'PAYMENT_PENDING'].contains((b as Map)['status']?.toString())).length;
        final activeCount = items.where((b) => ['CONFIRMED', 'ACTIVE', 'RETURN_PENDING', 'DISPUTED'].contains((b as Map)['status']?.toString())).length;
        final completedCount = items.where((b) => (b as Map)['status']?.toString() == 'COMPLETED').length;
        final closedCount = items.where((b) => ['CANCELLED', 'REJECTED'].contains((b as Map)['status']?.toString())).length;
        final matched = items.where((b) => _matchesFilter((b as Map)['status']?.toString() ?? 'PENDING')).toList();
        final filtered = asOwner
            ? [
                ...matched.where((b) => (b as Map)['status'] == 'PENDING'),
                ...matched.where((b) => (b as Map)['status'] != 'PENDING'),
              ]
            : matched;

        return Column(
          children: [
            // Header & filter pills
            Container(
              color: UsrexoColors.ivory,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        asOwner ? 'Rental Requests' : 'My Bookings',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                      ),
                      Text(
                        '${items.length} total',
                        style: const TextStyle(fontSize: 12, color: Colors.black45, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _BookingFilterChip(label: 'All (${items.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                        const SizedBox(width: 8),
                        _BookingFilterChip(label: 'Pending ($pendingCount)', selected: _filter == 'pending', onTap: () => setState(() => _filter = 'pending')),
                        const SizedBox(width: 8),
                        _BookingFilterChip(label: 'Active ($activeCount)', selected: _filter == 'active', onTap: () => setState(() => _filter = 'active')),
                        const SizedBox(width: 8),
                        _BookingFilterChip(label: 'Completed ($completedCount)', selected: _filter == 'completed', onTap: () => setState(() => _filter = 'completed')),
                        const SizedBox(width: 8),
                        _BookingFilterChip(label: 'Closed ($closedCount)', selected: _filter == 'closed', onTap: () => setState(() => _filter = 'closed')),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: filtered.isEmpty
                  ? RefreshIndicator(
                      onRefresh: () => ref.refresh((asOwner ? ownerBookingsProvider : renterBookingsProvider).future),
                      child: ListView(
                        children: [
                          const SizedBox(height: 48),
                          EmptyStateCard(
                            icon: Icons.calendar_today_outlined,
                            title: items.isEmpty
                                ? (asOwner ? 'No rental requests yet' : 'No bookings yet')
                                : 'No bookings in this filter',
                            subtitle: items.isEmpty
                                ? (asOwner
                                    ? 'Requests for your listed items will appear here.'
                                    : 'Find cameras, laptops & tools nearby and send your first booking request.')
                                : 'Try switching to All to see your full booking history.',
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () => ref.refresh((asOwner ? ownerBookingsProvider : renterBookingsProvider).future),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, i) {
                          final b = filtered[i] as Map<String, dynamic>;
                          final id = b['id'].toString();
                          final isBusy = _busyIds.contains(id);
                          final status = b['status']?.toString() ?? 'PENDING';
                          final isOwnerPending = asOwner && status == 'PENDING';
                          final respondHint = isOwnerPending ? _respondCountdown(b['respondBy']) : null;
                          final imgs = (mapVal(b['product'], 'images') as List?) ?? [];
                          final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
                          final counterpart = asOwner ? b['renter'] : b['owner'];
                          final dateRange = _fmtDateRange(b['startDate'], b['endDate']);

                          return Material(
                            color: isOwnerPending ? const Color(0xFFFFFBF5) : UsrexoColors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(
                                color: isOwnerPending
                                    ? UsrexoColors.orange.withValues(alpha: 0.45)
                                    : UsrexoColors.ivoryBorder,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => context.push('/bookings/${b['id']}'),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Code & Status row
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.receipt_long_outlined, size: 13, color: Colors.black45),
                                            const SizedBox(width: 4),
                                            Text(
                                              b['code']?.toString() ?? '',
                                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.black54, letterSpacing: 0.3),
                                            ),
                                          ],
                                        ),
                                        StatusBadge(status: status),
                                      ],
                                    ),
                                    const SizedBox(height: 12),

                                    // Product thumbnail + details
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        UsrexoImage(
                                          url: thumb,
                                          width: 68,
                                          height: 68,
                                          borderRadius: 14,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                mapVal(b['product'], 'name')?.toString() ?? 'Rental Item',
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: UsrexoColors.navy, height: 1.25),
                                              ),
                                              const SizedBox(height: 5),
                                              Row(
                                                children: [
                                                  const Icon(Icons.person_outline_rounded, size: 13, color: Colors.black45),
                                                  const SizedBox(width: 4),
                                                  Expanded(
                                                    child: Text(
                                                      '${asOwner ? 'Renter' : 'Owner'}: ${mapVal(counterpart, 'name') ?? 'Member'}',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (dateRange.isNotEmpty) ...[
                                                const SizedBox(height: 5),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: UsrexoColors.navySoft,
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      const Icon(Icons.calendar_today_rounded, size: 11, color: UsrexoColors.navy),
                                                      const SizedBox(width: 4),
                                                      Text(
                                                        dateRange,
                                                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 20, color: UsrexoColors.ivoryBorder),

                                    // Price & CTA footer
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              asOwner ? 'Your Net Earnings' : 'Total Payable',
                                              style: const TextStyle(fontSize: 10.5, color: Colors.black45, fontWeight: FontWeight.w600),
                                            ),
                                            Text(
                                              formatINR((asOwner ? b['ownerEarnings'] : b['totalPayable']) as num?),
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                color: asOwner ? UsrexoColors.orangeDeep : UsrexoColors.navy,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const Row(
                                          children: [
                                            Text('View details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
                                            SizedBox(width: 2),
                                            Icon(Icons.chevron_right_rounded, size: 18, color: UsrexoColors.navy),
                                          ],
                                        ),
                                      ],
                                    ),

                                    // Quick Owner Accept / Reject (safe: confirmation on Reject, busy lock, error handling)
                                    if (isOwnerPending) ...[
                                      if (respondHint != null) ...[
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.schedule_rounded,
                                              size: 13,
                                              color: respondHint == 'Response overdue'
                                                  ? const Color(0xFFBE123C)
                                                  : UsrexoColors.orangeDeep,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              respondHint,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: respondHint == 'Response overdue'
                                                    ? const Color(0xFFBE123C)
                                                    : UsrexoColors.orangeDeep,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton(
                                              onPressed: isBusy ? null : () => _respond(b, 'reject'),
                                              child: const Text('Reject'),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: ElevatedButton(
                                              onPressed: isBusy ? null : () => _respond(b, 'accept'),
                                              child: isBusy
                                                  ? const SizedBox(
                                                      width: 16,
                                                      height: 16,
                                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                                    )
                                                  : const Text('Accept'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _BookingFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BookingFilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
