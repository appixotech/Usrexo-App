import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../data/product_repository.dart';

class ProductDetailScreen extends ConsumerStatefulWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  ConsumerState<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  int _imgIndex = 0;

  void _openReportSheet(Map<String, dynamic> product) {
    final descCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Report this listing', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: UsrexoColors.navy)),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Briefly describe the issue for Usrexo Admin...'),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref.read(productRepositoryProvider).submitReport(
                        targetId: product['id'].toString(),
                        targetLabel: product['name'].toString(),
                        reason: 'Inaccurate or suspicious listing',
                        description: descCtrl.text.trim().isEmpty ? 'Flagged from mobile app' : descCtrl.text.trim(),
                      );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Report submitted to Usrexo Admin')),
                  );
                } catch (e) {
                  if (ctx.mounted) {
                    messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
                  }
                }
              },
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(productDetailProvider(widget.productId));

    return detailAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, __) => Scaffold(
        appBar: AppBar(),
        body: EmptyStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Could not load item',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(productDetailProvider(widget.productId)),
        ),
      ),
      data: (p) {
        final images = (p['images'] as List?) ?? [];
        final owner = (p['owner'] as Map?) ?? {};
        final reviews = (p['reviews'] as List?) ?? [];

        return Scaffold(
          appBar: AppBar(
            title: Text(mapVal(p['category'], 'name')?.toString() ?? 'Item Details', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            actions: [IconButton(onPressed: () => _openReportSheet(p), icon: const Icon(Icons.flag_outlined))],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Image Carousel
              SizedBox(
                height: 230,
                child: images.isEmpty
                    ? const UsrexoImage(url: null, height: 230, width: double.infinity, borderRadius: 20)
                    : Stack(
                        children: [
                          PageView.builder(
                            itemCount: images.length,
                            onPageChanged: (i) => setState(() => _imgIndex = i),
                            itemBuilder: (_, i) => UsrexoImage(
                              url: (images[i] as Map)['url']?.toString(),
                              height: 230,
                              width: double.infinity,
                              borderRadius: 20,
                            ),
                          ),
                          if (images.length > 1)
                            Positioned(
                              bottom: 12,
                              left: 0,
                              right: 0,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  images.length,
                                  (i) => Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    height: 6,
                                    width: i == _imgIndex ? 20 : 6,
                                    decoration: BoxDecoration(
                                      color: i == _imgIndex ? UsrexoColors.orange : Colors.white70,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: UsrexoColors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: UsrexoColors.ivoryBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.location_on_rounded, size: 15, color: UsrexoColors.orange),
                        const SizedBox(width: 4),
                        Text(p['location']?.toString() ?? '', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                        const Spacer(),
                        const Icon(Icons.star_rounded, size: 16, color: UsrexoColors.orange),
                        Text(' ${p['rating'] ?? 5.0} (${p['reviewCount'] ?? 0})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _RateBox(label: 'Hourly', value: p['hourlyPrice'] != null ? formatINR(p['hourlyPrice']) : '—', highlight: false),
                        const SizedBox(width: 8),
                        _RateBox(label: 'Daily', value: formatINR(p['dailyPrice']), highlight: true),
                        const SizedBox(width: 8),
                        _RateBox(label: 'Weekly', value: p['weeklyPrice'] != null ? formatINR(p['weeklyPrice']) : '—', highlight: false),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: UsrexoColors.navySoft, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.shield_rounded, size: 16, color: Colors.green),
                              SizedBox(width: 6),
                              Text('Refundable Security Deposit', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                            ],
                          ),
                          Text(formatINR(p['securityDeposit']), style: const TextStyle(fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: UsrexoColors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: UsrexoColors.ivoryBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('About this item', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                    const SizedBox(height: 6),
                    Text(p['description']?.toString() ?? '', style: const TextStyle(fontSize: 13, height: 1.5)),
                    const SizedBox(height: 12),
                    Text('Owner: ${owner['name'] ?? 'Verified member'} • Pickup: ${p['pickupMethod']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: UsrexoColors.navy)),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final res = await ref.read(dioProvider).post('/conversations', data: {
                            'productId': p['id'],
                            'ownerId': p['ownerId'],
                          });
                          final conv = Map<String, dynamic>.from(res.data);
                          if (!context.mounted) return;
                          context.push('/chat/${conv['id']}', extra: {
                            'name': owner['name']?.toString() ?? 'Owner',
                            'product': p['name']?.toString() ?? '',
                          });
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(e))));
                          }
                        }
                      },
                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                      label: const Text('Chat with Owner'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('Reviews (${reviews.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
              const SizedBox(height: 8),
              if (reviews.isEmpty)
                const Text('No reviews yet.', style: TextStyle(fontSize: 12, color: Colors.black54))
              else
                ...reviews.map((r) {
                  final rev = r as Map<String, dynamic>;
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: UsrexoColors.ivoryBorder)),
                    child: ListTile(
                      title: Text(mapVal(rev['reviewer'], 'name')?.toString() ?? 'User', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                      subtitle: Text(rev['comment']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                      trailing: Text('★ ${rev['rating']}.0', style: const TextStyle(fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep)),
                    ),
                  );
                }),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: UsrexoColors.white,
                border: Border(top: BorderSide(color: UsrexoColors.ivoryBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${formatINR(p['dailyPrice'])}/day', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                        Text('+ ${formatINR(p['securityDeposit'])} deposit', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.orange, padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14)),
                    onPressed: () => context.push('/bookings/new', extra: p),
                    child: const Text('Book Now'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RateBox extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  const _RateBox({required this.label, required this.value, required this.highlight});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: highlight ? UsrexoColors.orangeSoft : UsrexoColors.ivory,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: highlight ? UsrexoColors.orange : UsrexoColors.ivoryBorder),
        ),
        child: Column(
          children: [
            Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: highlight ? UsrexoColors.orangeDeep : Colors.black54)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
          ],
        ),
      ),
    );
  }
}
