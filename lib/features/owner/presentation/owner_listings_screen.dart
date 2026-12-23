import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/data_sync.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/owner_repository.dart';
import '../providers/owner_provider.dart';

class OwnerListingsScreen extends ConsumerWidget {
  const OwnerListingsScreen({super.key});

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Map<String, dynamic> p) async {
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
    if (ok != true) return;
    try {
      await ref.read(ownerRepositoryProvider).deleteListing(p['id'].toString());
      if (!context.mounted) return;
      DataSync.refreshAfterListingChange(ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listingsAsync = ref.watch(ownerListingsProvider);

    return Scaffold(
      backgroundColor: UsrexoColors.ivory,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: UsrexoColors.orange,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/owner/listings/new'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Item', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: listingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => EmptyStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Could not load listings',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(ownerListingsProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateCard(
              icon: Icons.inventory_2_outlined,
              title: 'No items listed yet',
              subtitle: 'List your camera, laptop, drill, or outdoor gear to start earning.',
              actionLabel: 'Add First Product',
              onAction: () => context.push('/owner/listings/new'),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.refresh(ownerListingsProvider.future),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final p = items[i] as Map<String, dynamic>;
                final imgs = (p['images'] as List?) ?? [];
                final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
                final status = p['status']?.toString() ?? 'PENDING_APPROVAL';
                final canToggle = status == 'APPROVED' || status == 'PAUSED';

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          UsrexoImage(url: thumb, width: 74, height: 64),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p['name']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: UsrexoColors.navy)),
                                const SizedBox(height: 4),
                                StatusBadge(status: status),
                                const SizedBox(height: 4),
                                Text('${formatINR(p['dailyPrice'])}/day • Deposit ${formatINR(p['securityDeposit'])}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (status == 'REJECTED' && (p['rejectionReason']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(10)),
                          child: Text('Admin note: ${p['rejectionReason']}', style: const TextStyle(fontSize: 11, color: Color(0xFFBE123C))),
                        ),
                      ],
                      const Divider(height: 18, color: UsrexoColors.ivoryBorder),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () => context.push('/owner/listings/new', extra: p),
                              icon: const Icon(Icons.edit_rounded, size: 15),
                              label: const Text('Edit', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          if (canToggle)
                            Expanded(
                              child: TextButton.icon(
                                onPressed: () async {
                                  try {
                                    await ref.read(ownerRepositoryProvider).toggleListingStatus(
                                          p['id'].toString(),
                                          status == 'PAUSED' ? 'APPROVED' : 'PAUSED',
                                        );
                                    if (!context.mounted) return;
                                    DataSync.refreshAfterListingChange(ref);
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
                                    }
                                  }
                                },
                                icon: Icon(status == 'PAUSED' ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 16),
                                label: Text(status == 'PAUSED' ? 'Resume' : 'Pause', style: const TextStyle(fontSize: 12)),
                              ),
                            ),
                          Expanded(
                            child: TextButton.icon(
                              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                              onPressed: () => _confirmDelete(context, ref, p),
                              icon: const Icon(Icons.delete_outline_rounded, size: 15),
                              label: const Text('Delete', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      ),
                    ],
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
