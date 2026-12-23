import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../search/providers/search_provider.dart';
import '../data/home_repository.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _pickLocation(BuildContext context, WidgetRef ref, String current) {
    const locations = [
      'Noida Sector 62',
      'Noida Sector 18',
      'Hauz Khas, New Delhi',
      'Indiranagar, Bengaluru',
      'Bandra West, Mumbai',
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Choose rental location', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
            const SizedBox(height: 12),
            ...locations.map(
              (loc) => ListTile(
                leading: const Icon(Icons.location_on_rounded, color: UsrexoColors.orange),
                title: Text(loc, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                trailing: loc == current ? const Icon(Icons.check_rounded, color: UsrexoColors.navy) : null,
                onTap: () {
                  ref.read(activeLocationProvider.notifier).state = loc;
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSearch(WidgetRef ref, {String categoryId = 'all'}) {
    ref.read(searchFilterProvider.notifier).state =
        ref.read(searchFilterProvider).copyWith(categoryId: categoryId);
    ref.read(appModeProvider.notifier).state = AppMode.renter;
    ref.read(selectedTabProvider.notifier).state = 1;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = ref.watch(activeLocationProvider);
    final homeAsync = ref.watch(homeDataProvider);

    return homeAsync.when(
      loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
      error: (_, __) => EmptyStateCard(
        icon: Icons.cloud_off_rounded,
        title: 'Server unreachable',
        subtitle: 'Start Usrexo-Backend on port 4000 to load live rentals.',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(homeDataProvider),
      ),
      data: (data) {
        final categories = (data['categories'] as List?) ?? [];
        final featured = (data['featuredProducts'] as List?) ?? [];
        final recent = (data['recentProducts'] as List?) ?? [];
        final settings = (data['settings'] as Map?) ?? {};

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(homeDataProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              InkWell(
                onTap: () => _pickLocation(context, ref, location),
                child: Row(
                  children: [
                    const Icon(Icons.location_on_rounded, size: 16, color: UsrexoColors.orange),
                    const SizedBox(width: 4),
                    Text(location, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: UsrexoColors.navy)),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.black54),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () => _openSearch(ref),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search_rounded, size: 18, color: Colors.black45),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Search cameras, laptops, drills, tents...', style: TextStyle(fontSize: 12, color: Colors.black45)),
                      ),
                      Icon(Icons.tune_rounded, size: 18, color: UsrexoColors.orange),
                    ],
                  ),
                ),
              ),
              if (settings['announcementActive'] == true && settings['announcementText'] != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(color: UsrexoColors.navySoft, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 15, color: UsrexoColors.orange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          settings['announcementText'].toString(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: UsrexoColors.navy),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  image: const DecorationImage(
                    image: AssetImage('assets/images/banner-hero.jpg'),
                    fit: BoxFit.cover,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        UsrexoColors.navyDeep.withValues(alpha: 0.92),
                        UsrexoColors.navy.withValues(alpha: 0.72),
                        UsrexoColors.navy.withValues(alpha: 0.28),
                      ],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: UsrexoColors.orange, borderRadius: BorderRadius.circular(999)),
                        child: const Text('RENT • SHARE • EARN', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 10),
                      const Text('Rent instead of buying.', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      const Text('Verified cameras, laptops & tools from people near you.', style: TextStyle(color: Colors.white70, fontSize: 12)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: UsrexoColors.white,
                          foregroundColor: UsrexoColors.navy,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                        onPressed: () => _openSearch(ref),
                        child: const Text('Explore gear', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text('Browse Categories', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: categories.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (_, i) {
                  final cat = categories[i] as Map<String, dynamic>;
                  final active = cat['active'] == true;
                  final slug = (cat['slug'] ?? '').toString().toLowerCase();
                  final catAsset = switch (slug) {
                    'cameras' => 'assets/images/camera-canon-r50.jpg',
                    'electronics' => 'assets/images/electronics-laptop.jpg',
                    'tools' => 'assets/images/tools-drill.jpg',
                    'outdoor' => 'assets/images/outdoor-tent.jpg',
                    'home' => 'assets/images/home-chair.jpg',
                    'bikes' => 'assets/images/bikes-commuter.jpg',
                    _ => null,
                  };
                  return InkWell(
                    onTap: () {
                      if (!active) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(cat['launchNote']?.toString() ?? 'Coming soon after verification rollout')),
                        );
                        return;
                      }
                      _openSearch(ref, categoryId: cat['id']?.toString() ?? 'all');
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: active ? UsrexoColors.white : const Color(0xFFF2EDE4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: UsrexoColors.ivoryBorder),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (catAsset != null)
                            Opacity(
                              opacity: active ? 1.0 : 0.45,
                              child: Image.asset(catAsset, fit: BoxFit.cover),
                            ),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  UsrexoColors.navyDeep.withValues(alpha: active ? 0.82 : 0.72),
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Align(
                                  alignment: Alignment.topRight,
                                  child: active
                                      ? const SizedBox.shrink()
                                      : Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: const BoxDecoration(color: UsrexoColors.orange, shape: BoxShape.circle),
                                          child: const Icon(Icons.lock_rounded, size: 12, color: Colors.white),
                                        ),
                                ),
                                Text(
                                  cat['name'].toString().split('&').first.trim(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              const Text('Featured Gear', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
              const SizedBox(height: 10),
              SizedBox(
                height: 204,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: featured.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final p = featured[i] as Map<String, dynamic>;
                    final imgs = (p['images'] as List?) ?? [];
                    final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
                    return InkWell(
                      onTap: () => context.push('/products/${p['id']}'),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 172,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: UsrexoColors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: UsrexoColors.ivoryBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UsrexoImage(url: thumb, height: 96, width: double.infinity),
                            const SizedBox(height: 8),
                            Text(
                              p['name']?.toString() ?? '',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: UsrexoColors.navy),
                            ),
                            const Spacer(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('${formatINR(p['dailyPrice'])}/day', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: UsrexoColors.navy)),
                                Row(
                                  children: [
                                    const Icon(Icons.star_rounded, size: 14, color: UsrexoColors.orange),
                                    Text('${p['rating'] ?? 5.0}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11)),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [UsrexoColors.orange, UsrexoColors.orangeDeep]),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Earn from your unused gear', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                          SizedBox(height: 4),
                          Text('Same account. Keep 90% of every rental.', style: TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: UsrexoColors.navy,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      onPressed: () {
                        ref.read(appModeProvider.notifier).state = AppMode.owner;
                        ref.read(selectedTabProvider.notifier).state = 0;
                        context.push('/owner/listings/new');
                      },
                      child: const Text('List Item', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text('Recently Added', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: UsrexoColors.navy)),
                const SizedBox(height: 10),
                ...recent.take(5).map((item) {
                  final p = item as Map<String, dynamic>;
                  final imgs = (p['images'] as List?) ?? [];
                  final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: UsrexoColors.ivoryBorder),
                    ),
                    child: ListTile(
                      onTap: () => context.push('/products/${p['id']}'),
                      leading: UsrexoImage(url: thumb, width: 52, height: 52),
                      title: Text(p['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      subtitle: Text('${p['location']} • Deposit ${formatINR(p['securityDeposit'])}', style: const TextStyle(fontSize: 11)),
                      trailing: Text('${formatINR(p['dailyPrice'])}/d', style: const TextStyle(fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep)),
                    ),
                  );
                }),
              ],
            ],
          ),
        );
      },
    );
  }
}
