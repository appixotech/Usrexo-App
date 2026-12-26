import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
        loading: () => const UsrexoLoader(size: 60),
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
                                            label: Text(status == 'REJECTED' ? 'Fix' : 'Edit', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                          ),
                                        ),
                                        Expanded(
                                          child: TextButton.icon(
                                            onPressed: isBusy
                                                ? null
                                                : () => showModalBottomSheet(
                                                      context: context,
                                                      isScrollControlled: true,
                                                      backgroundColor: UsrexoColors.white,
                                                      shape: const RoundedRectangleBorder(
                                                        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                                                      ),
                                                      builder: (_) => _BlockDatesSheet(
                                                        productId: id,
                                                        productName: p['name']?.toString() ?? 'Item',
                                                      ),
                                                    ),
                                            icon: const Icon(Icons.event_busy_rounded, size: 15),
                                            label: const Text('Dates', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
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

class _BlockDatesSheet extends ConsumerStatefulWidget {
  final String productId;
  final String productName;
  const _BlockDatesSheet({required this.productId, required this.productName});

  @override
  ConsumerState<_BlockDatesSheet> createState() => _BlockDatesSheetState();
}

class _BlockDatesSheetState extends ConsumerState<_BlockDatesSheet> {
  final _reasonCtrl = TextEditingController();
  List<dynamic> _blocked = const [];
  List<dynamic> _booked = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ref.read(ownerRepositoryProvider).fetchBlockedDates(widget.productId);
      if (!mounted) return;
      setState(() {
        _blocked = (res['blockedDates'] as List?) ?? const [];
        _booked = (res['bookedRanges'] as List?) ?? const [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = extractApiError(e);
      });
    }
  }

  Future<void> _blockRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: UsrexoColors.navy,
                secondary: UsrexoColors.orange,
              ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;

    setState(() => _saving = true);
    final df = DateFormat('yyyy-MM-dd');
    try {
      await ref.read(ownerRepositoryProvider).addBlockedDates(
            widget.productId,
            startDate: df.format(picked.start),
            endDate: df.format(picked.end),
            reason: _reasonCtrl.text.trim().isEmpty ? 'Personal use' : _reasonCtrl.text.trim(),
          );
      _reasonCtrl.clear();
      DataSync.refreshAfterListingChange(ref);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dates blocked on your calendar!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _unblock(String dateId) async {
    setState(() => _saving = true);
    try {
      await ref.read(ownerRepositoryProvider).removeBlockedDate(widget.productId, dateId);
      DataSync.refreshAfterListingChange(ref);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final dayFmt = DateFormat('EEE, d MMM yyyy');
    final shortFmt = DateFormat('d MMM');

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.78),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(999)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Manage Availability',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                      ),
                      Text(
                        widget.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'e.g. Personal trip, Maintenance',
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: UsrexoColors.navy,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              onPressed: _saving ? null : _blockRange,
              icon: const Icon(Icons.date_range_rounded, size: 17),
              label: Text(_saving ? 'Updating...' : 'Block Date Range'),
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: UsrexoLoader(size: 46),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: const TextStyle(color: Color(0xFFBE123C), fontSize: 12)),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (_booked.isNotEmpty) ...[
                      const Text(
                        'ACTIVE BOOKINGS (CANNOT BLOCK)',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.black45, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _booked.map((raw) {
                          final b = raw as Map;
                          final s = DateTime.tryParse(b['startDate']?.toString() ?? '')?.toLocal();
                          final e = DateTime.tryParse(b['endDate']?.toString() ?? '')?.toLocal();
                          final range = (s != null && e != null)
                              ? '${shortFmt.format(s)} – ${shortFmt.format(e)}'
                              : 'Booked';
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: UsrexoColors.navySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${b['code']} • $range',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],
                    const Text(
                      'BLOCKED BY YOU',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.black45, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 6),
                    if (_blocked.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          'No blocked dates yet. Your item is open for booking.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      )
                    else
                      ..._blocked.map((raw) {
                        final item = raw as Map;
                        final dt = DateTime.tryParse(item['date']?.toString() ?? '')?.toLocal();
                        final reason = item['reason']?.toString() ?? 'Blocked';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: UsrexoColors.ivory,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: UsrexoColors.ivoryBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.event_busy_rounded, size: 16, color: UsrexoColors.orangeDeep),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dt != null ? dayFmt.format(dt) : item['date'].toString(),
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                                    ),
                                    Text(reason, style: const TextStyle(fontSize: 10.5, color: Colors.black54)),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Unblock date',
                                onPressed: _saving ? null : () => _unblock(item['id'].toString()),
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
