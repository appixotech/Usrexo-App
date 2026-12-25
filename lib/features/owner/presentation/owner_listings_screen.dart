import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/owner_repository.dart';
import '../providers/owner_provider.dart';

class OwnerListingsScreen extends ConsumerStatefulWidget {
  const OwnerListingsScreen({super.key});

  @override
  ConsumerState<OwnerListingsScreen> createState() => _OwnerListingsScreenState();
}

class _OwnerListingsScreenState extends ConsumerState<OwnerListingsScreen> {
  String _filter = 'all'; // all | live | pending | paused | rejected
  final Set<String> _busyIds = {};

  bool _matchesFilter(String status) {
    return switch (_filter) {
      'live' => status == 'APPROVED',
      'pending' => status == 'PENDING_APPROVAL',
      'paused' => status == 'PAUSED',
      'rejected' => status == 'REJECTED' || status == 'SUSPENDED',
      _ => true,
    };
  }

  Future<void> _toggleStatus(Map<String, dynamic> p) async {
    final id = p['id'].toString();
    if (_busyIds.contains(id)) return;
    final currentStatus = p['status']?.toString() ?? 'APPROVED';
    final nextStatus = currentStatus == 'PAUSED' ? 'APPROVED' : 'PAUSED';

    setState(() => _busyIds.add(id));
    try {
      await ref.read(ownerRepositoryProvider).toggleListingStatus(id, nextStatus);
      if (!mounted) return;
      DataSync.refreshAfterListingChange(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(nextStatus == 'PAUSED' ? 'Listing paused.' : 'Listing resumed and live.')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> p) async {
    final id = p['id'].toString();
    if (_busyIds.contains(id)) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete listing?'),
        content: Text('Remove "${p['name']}" permanently? Active bookings cannot be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busyIds.add(id));
    try {
      await ref.read(ownerRepositoryProvider).deleteListing(id);
      if (!mounted) return;
      DataSync.refreshAfterListingChange(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Listing deleted.')),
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
    final listingsAsync = ref.watch(ownerListingsProvider);
    final hasItems = (listingsAsync.valueOrNull ?? []).isNotEmpty;

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      floatingActionButton: hasItems
          ? FloatingActionButton.extended(
              backgroundColor: UsrexoColors.orange,
              foregroundColor: Colors.white,
              onPressed: () => context.push('/owner/listings/new'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Item', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          : null,
      body: listingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
        error: (_, __) => EmptyStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Could not load listings',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(ownerListingsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.refresh(ownerListingsProvider.future),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SizedBox(height: 60),
                  EmptyStateCard(
                    icon: Icons.inventory_2_outlined,
                    title: 'No items listed yet',
                    subtitle: 'List your camera, laptop, drill, or outdoor gear to start earning.',
                    actionLabel: 'Add First Product',
                    onAction: () => context.push('/owner/listings/new'),
                  ),
                ],
              ),
            );
          }

          final liveCount = items.where((x) => (x as Map)['status'] == 'APPROVED').length;
          final pendingCount = items.where((x) => (x as Map)['status'] == 'PENDING_APPROVAL').length;
          final pausedCount = items.where((x) => (x as Map)['status'] == 'PAUSED').length;
          final rejectedCount = items.where((x) => ['REJECTED', 'SUSPENDED'].contains((x as Map)['status'])).length;
          final filtered = items.where((x) => _matchesFilter((x as Map)['status']?.toString() ?? 'PENDING_APPROVAL')).toList();

          return Column(
            children: [
              // Sticky header & status filter pills
              Container(
                color: UsrexoColors.ivory,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'My Items',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                        ),
                        Text(
                          '${items.length} listed',
                          style: const TextStyle(fontSize: 12, color: Colors.black45, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FilterChip(label: 'All (${items.length})', selected: _filter == 'all', onTap: () => setState(() => _filter = 'all')),
                          const SizedBox(width: 8),
                          _FilterChip(label: 'Live ($liveCount)', selected: _filter == 'live', onTap: () => setState(() => _filter = 'live')),
                          const SizedBox(width: 8),
                          _FilterChip(label: 'Pending ($pendingCount)', selected: _filter == 'pending', onTap: () => setState(() => _filter = 'pending')),
                          const SizedBox(width: 8),
                          _FilterChip(label: 'Paused ($pausedCount)', selected: _filter == 'paused', onTap: () => setState(() => _filter = 'paused')),
                          if (rejectedCount > 0) ...[
                            const SizedBox(width: 8),
                            _FilterChip(label: 'Needs Fix ($rejectedCount)', selected: _filter == 'rejected', onTap: () => setState(() => _filter = 'rejected')),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: filtered.isEmpty
                    ? RefreshIndicator(
                        onRefresh: () => ref.refresh(ownerListingsProvider.future),
                        child: ListView(
                          children: [
                            const SizedBox(height: 48),
                            EmptyStateCard(
                              icon: Icons.filter_list_off_rounded,
                              title: 'No items in this filter',
                              subtitle: 'Try switching back to All to see your listings.',
                              actionLabel: 'Show All',
                              onAction: () => setState(() => _filter = 'all'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => ref.refresh(ownerListingsProvider.future),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final p = filtered[i] as Map<String, dynamic>;
                            final id = p['id'].toString();
                            final isBusy = _busyIds.contains(id);
                            final imgs = (p['images'] as List?) ?? [];
                            final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
                            final status = p['status']?.toString() ?? 'PENDING_APPROVAL';
                            final canToggle = status == 'APPROVED' || status == 'PAUSED';
                            final weeklyPrice = (p['weeklyPrice'] as num?) ?? 0;
                            final hourlyPrice = (p['hourlyPrice'] as num?) ?? 0;
                            final minDays = (p['minRentalDays'] as num?)?.toInt() ?? 1;
                            final bookingCount = (p['bookingCount'] as num?)?.toInt() ?? 0;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: UsrexoColors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: status == 'REJECTED'
                                      ? const Color(0xFFFECDD3)
                                      : UsrexoColors.ivoryBorder,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Tappable header to preview listing as a renter sees it
                                  InkWell(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                                    onTap: () => context.push('/products/$id'),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(12, 12, 10, 6),
                                      child: Row(
                                        children: [
                                          UsrexoImage(url: thumb, width: 76, height: 70, borderRadius: 12),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  p['name']?.toString() ?? '',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy),
                                                ),
                                                const SizedBox(height: 4),
                                                Row(
                                                  children: [
                                                    StatusBadge(status: status),
                                                    if (bookingCount > 0) ...[
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        '$bookingCount ${bookingCount == 1 ? 'booking' : 'bookings'}',
                                                        style: const TextStyle(fontSize: 10.5, color: Colors.black45, fontWeight: FontWeight.w600),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 5),
                                                Text(
                                                  '${formatINR(p['dailyPrice'])}/day • Dep ${formatINR(p['securityDeposit'])}',
                                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                                                ),
                                                if (weeklyPrice > 0 || hourlyPrice > 0 || minDays > 1) ...[
                                                  const SizedBox(height: 5),
                                                  Wrap(
                                                    spacing: 5,
                                                    runSpacing: 4,
                                                    children: [
                                                      if (weeklyPrice > 0)
                                                        _MiniTag(
                                                          label: 'Wk ${formatINR(weeklyPrice)}',
                                                          bg: const Color(0xFFECFDF5),
                                                          fg: const Color(0xFF065F46),
                                                        ),
                                                      if (hourlyPrice > 0)
                                                        _MiniTag(
                                                          label: 'Hr ${formatINR(hourlyPrice)}',
                                                          bg: UsrexoColors.navySoft,
                                                          fg: UsrexoColors.navy,
                                                        ),
                                                      if (minDays > 1)
                                                        _MiniTag(
                                                          label: 'Min ${minDays}d',
                                                          bg: UsrexoColors.orangeSoft,
                                                          fg: UsrexoColors.orangeDeep,
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.chevron_right_rounded, size: 18, color: Colors.black38),
                                        ],
                                      ),
                                    ),
                                  ),

                                  if (status == 'REJECTED' && (p['rejectionReason']?.toString() ?? '').isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFF1F2),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          'Admin note: ${p['rejectionReason']} — Edit and save to resubmit.',
                                          style: const TextStyle(fontSize: 11, color: Color(0xFFBE123C), fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ),

                                  const Divider(height: 14, color: UsrexoColors.ivoryBorder),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TextButton.icon(
                                            onPressed: isBusy ? null : () => context.push('/owner/listings/new', extra: p),
                                            icon: const Icon(Icons.edit_rounded, size: 15),
                                            label: Text(status == 'REJECTED' ? 'Fix & Resubmit' : 'Edit', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                          ),
                                        ),
                                        if (canToggle)
                                          Expanded(
                                            child: TextButton.icon(
                                              onPressed: isBusy ? null : () => _toggleStatus(p),
                                              icon: isBusy
                                                  ? const SizedBox(
                                                      width: 14,
                                                      height: 14,
                                                      child: CircularProgressIndicator(strokeWidth: 2),
                                                    )
                                                  : Icon(
                                                      status == 'PAUSED' ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                                      size: 16,
                                                    ),
                                              label: Text(
                                                status == 'PAUSED' ? 'Resume' : 'Pause',
                                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                                              ),
                                            ),
                                          ),
                                        Expanded(
                                          child: TextButton.icon(
                                            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                                            onPressed: isBusy ? null : () => _confirmDelete(p),
                                            icon: const Icon(Icons.delete_outline_rounded, size: 15),
                                            label: const Text('Delete', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.selected, required this.onTap});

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
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : UsrexoColors.navy,
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const _MiniTag({required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg)),
    );
  }
}
