import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/product_repository.dart';

String _formatPickup(dynamic raw) {
  return switch (raw?.toString()) {
    'OWNER_PICKUP' => 'Owner Pickup',
    'MEETUP_POINT' => 'Meetup Point',
    'BOTH_OPTIONS' => 'Pickup or Meetup',
    _ => 'Owner Pickup',
  };
}

String _formatCondition(dynamic raw) {
  return switch (raw?.toString()) {
    'BRAND_NEW' => 'Brand New',
    'LIKE_NEW' => 'Like New',
    'GOOD' => 'Good',
    'FAIR' => 'Fair',
    _ => 'Good',
  };
}

String _fmtShortDate(dynamic raw) {
  final dt = raw != null ? DateTime.tryParse(raw.toString())?.toLocal() : null;
  if (dt == null) return '';
  return DateFormat('d MMM').format(dt);
}

String _fmtReviewDate(dynamic raw) {
  final dt = raw != null ? DateTime.tryParse(raw.toString())?.toLocal() : null;
  if (dt == null) return '';
  return DateFormat('d MMM yyyy').format(dt);
}

class ProductDetailScreen extends ConsumerStatefulWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  ConsumerState<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  int _imgIndex = 0;

  void _openFullscreenGallery(List<dynamic> images, int initialIndex) {
    if (images.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullscreenGallery(images: images, initialIndex: initialIndex),
      ),
    );
  }

  void _openReportSheet(Map<String, dynamic> product) {
    String reason = 'Inaccurate or suspicious listing';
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
            const SizedBox(height: 6),
            const Text('Flag inaccurate details, suspicious pricing, or policy issues for Admin review.', style: TextStyle(fontSize: 11.5, color: Colors.black54)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: reason,
              items: const [
                DropdownMenuItem(value: 'Inaccurate or suspicious listing', child: Text('Inaccurate or suspicious listing')),
                DropdownMenuItem(value: 'Prohibited or illegal item', child: Text('Prohibited or illegal item')),
                DropdownMenuItem(value: 'Spam or duplicate listing', child: Text('Spam or duplicate listing')),
                DropdownMenuItem(value: 'Misleading pricing or deposit', child: Text('Misleading pricing or deposit')),
              ],
              onChanged: (v) => reason = v ?? reason,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Briefly describe the issue...'),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await ref.read(productRepositoryProvider).submitReport(
                        targetId: product['id'].toString(),
                        targetLabel: product['name'].toString(),
                        reason: reason,
                        description: descCtrl.text.trim().isEmpty ? reason : descCtrl.text.trim(),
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
    final currentUserId = mapVal(ref.watch(authProvider).user, 'id')?.toString();

    return detailAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator(color: UsrexoColors.navy))),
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
        final activeBookings = (p['bookings'] as List?) ?? [];
        final isMyListing = currentUserId != null && p['ownerId']?.toString() == currentUserId;
        final ownerName = owner['name']?.toString().trim().isNotEmpty == true ? owner['name'].toString() : 'Usrexo Member';
        final ownerAvatar = owner['avatarUrl']?.toString();
        final ownerVerified = owner['kycStatus'] == 'VERIFIED' || owner['verifiedMobile'] == true;
        final ownerReviewCount = (owner['reviewCount'] as num?)?.toInt() ?? 0;
        final productReviewCount = (p['reviewCount'] as num?)?.toInt() ?? 0;
        final rawLoc = p['location']?.toString().trim() ?? '';
        final rawCity = p['city']?.toString().trim() ?? '';
        final displayAddress = (rawCity.isNotEmpty && !rawLoc.toLowerCase().contains(rawCity.toLowerCase()))
            ? (rawLoc.isEmpty ? rawCity : '$rawLoc, $rawCity')
            : (rawLoc.isNotEmpty ? rawLoc : rawCity);
        final categoryName = mapVal(p['category'], 'name')?.toString() ?? 'Item Details';
        final firstThumb = images.isNotEmpty ? (images.first as Map)['url']?.toString() : null;
        final instructions = p['instructions']?.toString().trim() ?? '';
        final minDays = p['minRentalDays'] ?? 1;

        return Scaffold(
          backgroundColor: UsrexoColors.ivory,
          appBar: AppBar(
            backgroundColor: UsrexoColors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(categoryName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
            actions: [
              if (!isMyListing)
                IconButton(
                  tooltip: 'Report listing',
                  onPressed: () => _openReportSheet(p),
                  icon: const Icon(Icons.flag_outlined, size: 20),
                ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => ref.refresh(productDetailProvider(widget.productId).future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                // 1. Swipeable Image Carousel with tap-to-zoom & counter pill
                SizedBox(
                  height: 256,
                  child: images.isEmpty
                      ? const UsrexoImage(url: null, height: 256, width: double.infinity, borderRadius: 22)
                      : Stack(
                          children: [
                            PageView.builder(
                              itemCount: images.length,
                              onPageChanged: (i) => setState(() => _imgIndex = i),
                              itemBuilder: (_, i) => GestureDetector(
                                onTap: () => _openFullscreenGallery(images, i),
                                child: UsrexoImage(
                                  url: (images[i] as Map)['url']?.toString(),
                                  height: 256,
                                  width: double.infinity,
                                  borderRadius: 22,
                                ),
                              ),
                            ),
                            Positioned(
                              top: 12,
                              right: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.58),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.photo_library_outlined, size: 12, color: Colors.white),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${_imgIndex + 1} / ${images.length}',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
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
                                    (i) => AnimatedContainer(
                                      duration: const Duration(milliseconds: 200),
                                      margin: const EdgeInsets.symmetric(horizontal: 3),
                                      height: 6,
                                      width: i == _imgIndex ? 22 : 6,
                                      decoration: BoxDecoration(
                                        color: i == _imgIndex ? UsrexoColors.orange : Colors.white.withValues(alpha: 0.8),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: 14),

                // 2. Title, Pills & Soft Balanced Pricing Card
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
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: UsrexoColors.navySoft, borderRadius: BorderRadius.circular(7)),
                            child: Text(
                              _formatCondition(p['condition']),
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: UsrexoColors.ivory, borderRadius: BorderRadius.circular(7)),
                            child: Text(
                              _formatPickup(p['pickupMethod']),
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Colors.black54),
                            ),
                          ),
                          const Spacer(),
                          if (productReviewCount > 0) ...[
                            const Icon(Icons.star_rounded, size: 16, color: UsrexoColors.orange),
                            Text(
                              ' ${p['rating'] ?? 5.0} ($productReviewCount)',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: UsrexoColors.navy),
                            ),
                          ] else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(6)),
                              child: const Text('New', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        p['name']?.toString() ?? '',
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: UsrexoColors.navy, height: 1.25),
                      ),
                      if (displayAddress.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 15, color: UsrexoColors.orangeDeep),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                displayAddress,
                                style: const TextStyle(fontSize: 12.5, color: Colors.black54, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Clean Daily-first pricing + dynamic active-rate pills (no empty "—" boxes)
                      Builder(
                        builder: (_) {
                          final daily = (p['dailyPrice'] as num?) ?? 0;
                          final hourly = (p['hourlyPrice'] as num?) ?? 0;
                          final weekly = (p['weeklyPrice'] as num?) ?? 0;
                          final minD = ((p['minRentalDays'] as num?)?.toInt() ?? 1).clamp(1, 365);
                          final weeklySavings = (weekly > 0 && daily > 0 && weekly < daily * 7) ? (daily * 7 - weekly) : 0;
                          final showHourly = hourly > 0 && minD <= 1;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFAF4),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: UsrexoColors.orange.withValues(alpha: 0.4)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: RichText(
                                        text: TextSpan(
                                          children: [
                                            TextSpan(
                                              text: formatINR(daily),
                                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                                            ),
                                            const TextSpan(
                                              text: ' / day',
                                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black54),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (minD > 1)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: UsrexoColors.navySoft,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'Min. $minD days',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (weekly > 0 || showHourly) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (weekly > 0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: weeklySavings > 0 ? const Color(0xFFECFDF5) : UsrexoColors.ivory,
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(
                                            color: weeklySavings > 0 ? const Color(0xFFA7F3D0) : UsrexoColors.ivoryBorder,
                                          ),
                                        ),
                                        child: Text(
                                          weeklySavings > 0
                                              ? 'Weekly ${formatINR(weekly)} • Save ${formatINR(weeklySavings)} on 7+ days'
                                              : 'Weekly ${formatINR(weekly)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: weeklySavings > 0 ? const Color(0xFF065F46) : UsrexoColors.navy,
                                          ),
                                        ),
                                      ),
                                    if (showHourly)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: UsrexoColors.ivory,
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(color: UsrexoColors.ivoryBorder),
                                        ),
                                        child: Text(
                                          'Hourly ${formatINR(hourly)}/hr',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F8F5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFD1FAE5)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.verified_user_rounded, size: 16, color: Color(0xFF059669)),
                                SizedBox(width: 7),
                                Text('Refundable Security Deposit', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Color(0xFF065F46))),
                              ],
                            ),
                            Text(formatINR(p['securityDeposit']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF065F46))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Owner Profile Card with 1-tap Chat
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: UsrexoColors.navy),
                        clipBehavior: Clip.antiAlias,
                        child: (ownerAvatar != null && ownerAvatar.startsWith('http'))
                            ? Image.network(ownerAvatar, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(ownerName.substring(0, 1).toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))))
                            : Center(child: Text(ownerName.substring(0, 1).toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(ownerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                                ),
                                if (ownerVerified) ...[
                                  const SizedBox(width: 5),
                                  const Icon(Icons.verified_rounded, size: 15, color: Color(0xFF059669)),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                if (ownerReviewCount > 0) ...[
                                  const Icon(Icons.star_rounded, size: 13, color: UsrexoColors.orange),
                                  Text(
                                    ' ${owner['rating'] ?? 5.0} • $ownerReviewCount ${ownerReviewCount == 1 ? 'review' : 'reviews'}',
                                    style: const TextStyle(fontSize: 11.5, color: Colors.black54, fontWeight: FontWeight.w500),
                                  ),
                                ] else
                                  Text(
                                    ownerVerified ? 'Verified Owner • New' : 'Usrexo Member • New',
                                    style: const TextStyle(fontSize: 11.5, color: Colors.black54, fontWeight: FontWeight.w500),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!isMyListing)
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            backgroundColor: UsrexoColors.navySoft,
                            foregroundColor: UsrexoColors.navy,
                          ),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              final res = await ref.read(dioProvider).post('/conversations', data: {
                                'productId': p['id'],
                                'ownerId': p['ownerId'],
                              });
                              final conv = Map<String, dynamic>.from(res.data);
                              if (!context.mounted) return;
                              context.push('/chat/${conv['id']}', extra: {
                                'name': ownerName,
                                'product': p['name']?.toString() ?? '',
                                'avatarUrl': ownerAvatar,
                                'productThumb': firstThumb,
                                'roleLabel': 'RENTING',
                              });
                            } catch (e) {
                              if (context.mounted) {
                                messenger.showSnackBar(SnackBar(content: Text(extractApiError(e))));
                              }
                            }
                          },
                          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                          label: const Text('Chat', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4. About, Pickup Rules & Instructions Card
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
                      const Text('About this item', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: UsrexoColors.navy)),
                      const SizedBox(height: 6),
                      Text(p['description']?.toString() ?? '', style: const TextStyle(fontSize: 13, height: 1.5, color: Colors.black87)),
                      const Divider(height: 22, color: UsrexoColors.ivoryBorder),
                      _DetailLine(icon: Icons.schedule_rounded, label: 'Minimum rental', value: '$minDays ${minDays == 1 ? 'day' : 'days'}'),
                      if (instructions.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: UsrexoColors.ivory, borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Care & Handover Notes', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                              const SizedBox(height: 3),
                              Text(instructions, style: const TextStyle(fontSize: 12, color: Colors.black54, height: 1.4)),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // 5. Reserved Dates Preview (if any active bookings)
                if (activeBookings.isNotEmpty) ...[
                  const SizedBox(height: 12),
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
                        const Text('Already Booked Dates', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: activeBookings.map((raw) {
                            final bk = raw as Map;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFFECACA))),
                              child: Text(
                                '${_fmtShortDate(bk['startDate'])} – ${_fmtShortDate(bk['endDate'])}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFB91C1C)),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // 6. Reviews Section
                Text('Reviews (${reviews.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
                const SizedBox(height: 8),
                if (reviews.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: UsrexoColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: UsrexoColors.ivoryBorder)),
                    child: const Text('No reviews yet. Be the first to rent and share feedback!', style: TextStyle(fontSize: 12.5, color: Colors.black54)),
                  )
                else
                  ...reviews.map((r) {
                    final rev = r as Map<String, dynamic>;
                    final rName = mapVal(rev['reviewer'], 'name')?.toString() ?? 'Member';
                    final rDate = _fmtReviewDate(rev['createdAt']);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: UsrexoColors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: UsrexoColors.ivoryBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: UsrexoColors.navySoft,
                                child: Text(rName.substring(0, 1).toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(rName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: UsrexoColors.navy)),
                                    if (rDate.isNotEmpty) Text(rDate, style: const TextStyle(fontSize: 10.5, color: Colors.black45)),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(color: const Color(0xFFFFF8F0), borderRadius: BorderRadius.circular(999)),
                                child: Text('★ ${rev['rating']}.0', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(rev['comment']?.toString() ?? '', style: const TextStyle(fontSize: 12.5, color: Colors.black87, height: 1.4)),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),

          // Smart Sticky Bottom Bar (prevents self-booking!)
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: UsrexoColors.white,
                border: Border(top: BorderSide(color: UsrexoColors.ivoryBorder)),
              ),
              child: isMyListing
                  ? Row(
                      children: [
                        const Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Your Listing', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: UsrexoColors.navy)),
                              Text('Manage pricing, photos or status', style: TextStyle(fontSize: 11, color: Colors.black54)),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: UsrexoColors.navy, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13)),
                          onPressed: () => context.push('/owner/listings/new', extra: p),
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('Edit Item'),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              RichText(
                                text: TextSpan(
                                  children: [
                                    TextSpan(
                                      text: formatINR(p['dailyPrice']),
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                                    ),
                                    const TextSpan(
                                      text: ' / day',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black45),
                                    ),
                                  ],
                                ),
                              ),
                              Text('+ ${formatINR(p['securityDeposit'])} deposit', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                            ],
                          ),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: UsrexoColors.orange,
                            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                          ),
                          onPressed: () => context.push('/bookings/new', extra: p),
                          child: const Text('Book Now', style: TextStyle(fontWeight: FontWeight.w800)),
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

class _DetailLine extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _DetailLine({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: UsrexoColors.navy),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
        const Spacer(),
        Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
      ],
    );
  }
}

class _FullscreenGallery extends StatefulWidget {
  final List<dynamic> images;
  final int initialIndex;
  const _FullscreenGallery({required this.images, required this.initialIndex});

  @override
  State<_FullscreenGallery> createState() => _FullscreenGalleryState();
}

class _FullscreenGalleryState extends State<_FullscreenGallery> {
  late final PageController _ctrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${widget.images.length}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: PageView.builder(
        controller: _ctrl,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Center(
            child: UsrexoImage(
              url: (widget.images[i] as Map)['url']?.toString(),
              fit: BoxFit.contain,
              borderRadius: 0,
            ),
          ),
        ),
      ),
    );
  }
}
