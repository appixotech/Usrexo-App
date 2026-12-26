import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../../auth/providers/auth_provider.dart';
import '../../search/providers/search_provider.dart';
import '../data/home_repository.dart';

final locationPromptShownProvider = StateProvider<bool>((ref) => false);

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _autoDetecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initLocationFlow());
  }

  void _applySelectedLocation(SelectedLocation picked) {
    ref.read(activeLocationProvider.notifier).state = picked.label;
    ref.read(activeLocationCoordsProvider.notifier).state = picked;
    final currentFilter = ref.read(searchFilterProvider);
    ref.read(searchFilterProvider.notifier).state = currentFilter.copyWith(
      city: picked.isAllCities
          ? 'All'
          : (picked.city.isNotEmpty ? picked.city : picked.label),
      lat: picked.lat,
      lng: picked.lng,
      clearCoords: !picked.hasCoords,
      clearRadius: !picked.hasCoords,
      sort: picked.hasCoords ? 'nearest' : 'popular',
    );
  }

  Future<void> _initLocationFlow() async {
    if (!mounted) return;
    // Skip if user already picked a specific area in this session
    if (ref.read(activeLocationCoordsProvider).hasCoords) return;

    try {
      final gpsOn = await Geolocator.isLocationServiceEnabled();
      if (!gpsOn || !mounted) return;

      final perm = await Geolocator.checkPermission();
      if (!mounted) return;

      if (perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always) {
        // Permission already granted — silently detect real location on reopen
        await _detectLocationSilently();
      } else if (perm == LocationPermission.denied &&
          !ref.read(locationPromptShownProvider)) {
        // MNC-standard 1-time soft-ask sheet BEFORE showing raw OS permission dialog
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (!mounted || ref.read(locationPromptShownProvider)) return;
        ref.read(locationPromptShownProvider.notifier).state = true;
        await _showLocationSoftAsk();
      }
    } catch (_) {
      // Never block Home browsing if location check fails
    }
  }

  Future<void> _detectLocationSilently({bool showError = false}) async {
    if (_autoDetecting) return;
    setState(() => _autoDetecting = true);
    try {
      final resolved =
          await ref.read(locationServiceProvider).detectCurrentLocation();
      if (!mounted) return;
      _applySelectedLocation(resolved);
    } catch (e) {
      if (showError && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(extractApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _autoDetecting = false);
    }
  }

  Future<void> _showLocationSoftAsk() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: UsrexoColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: UsrexoColors.orangeSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.location_on_rounded,
                    size: 30, color: UsrexoColors.orangeDeep),
              ),
              const SizedBox(height: 14),
              const Text(
                'Find rentals near you',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: UsrexoColors.navy),
              ),
              const SizedBox(height: 6),
              const Text(
                'Share your location to discover nearby gear, distances in km, and easier pickup. You can always browse All cities.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5, color: Colors.black54, height: 1.45),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: UsrexoColors.orange,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => Navigator.pop(ctx, 'gps'),
                  icon: const Icon(Icons.my_location_rounded, size: 18),
                  label: const Text('Use Current Location',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: UsrexoColors.navy,
                    side: const BorderSide(color: UsrexoColors.ivoryBorder),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => Navigator.pop(ctx, 'manual'),
                  child: const Text('Choose Area Manually',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'skip'),
                child: const Text(
                  'Maybe later (All cities)',
                  style: TextStyle(
                      fontSize: 12,
                      color: Colors.black54,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;
    if (choice == 'gps') {
      await _detectLocationSilently(showError: true);
    } else if (choice == 'manual') {
      await _pickLocation(context, ref.read(activeLocationProvider));
    }
  }

  Future<void> _pickLocation(BuildContext context, String current) async {
    final picked = await showLocationPickerSheet(
      context,
      title: 'Choose rental location',
      allowAllCities: true,
      currentLabel: current,
    );
    if (picked == null || !mounted) return;
    _applySelectedLocation(picked);
  }

  void _openSearch({String categoryId = 'all', String? sort}) {
    final loc = ref.read(activeLocationCoordsProvider);
    final current = ref.read(searchFilterProvider);
    ref.read(searchFilterProvider.notifier).state = current.copyWith(
      categoryId: categoryId,
      city: loc.isAllCities
          ? 'All'
          : (loc.city.isNotEmpty ? loc.city : loc.label),
      lat: loc.lat,
      lng: loc.lng,
      clearCoords: !loc.hasCoords,
      sort: sort ?? (loc.hasCoords ? 'nearest' : current.sort),
    );
    ref.read(appModeProvider.notifier).state = AppMode.renter;
    ref.read(selectedTabProvider.notifier).state = 1;
  }

  bool _hasWeeklyDeal(Map<String, dynamic> p) {
    final daily = (p['dailyPrice'] as num?) ?? 0;
    final weekly = (p['weeklyPrice'] as num?) ?? 0;
    return daily > 0 && weekly > 0 && weekly < daily * 7;
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(activeLocationProvider);
    final homeAsync = ref.watch(homeDataProvider);

    return homeAsync.when(
      loading: () => const _HomeSkeleton(),
      error: (_, __) => EmptyStateCard(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load rentals',
        subtitle: 'Check your internet connection and try again.',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(homeDataProvider),
      ),
      data: (data) {
        final categories = (data['categories'] as List?) ?? [];
        final featured = (data['featuredProducts'] as List?) ?? [];
        final recent = (data['recentProducts'] as List?) ?? [];
        final banners = (data['banners'] as List?) ?? [];
        final settings = (data['settings'] as Map?) ?? {};

        final commissionPct =
            ((settings['commissionPercent'] as num?) ?? 10).toDouble();
        final keepPct = (100 - commissionPct).clamp(0, 100);
        final keepPctText = keepPct % 1 == 0
            ? '${keepPct.toInt()}'
            : keepPct.toStringAsFixed(1);

        final heroBanner = banners
            .cast<Map>()
            .where((b) =>
                b['active'] == true &&
                (b['placement'] == null || b['placement'] == 'HOME_HERO'))
            .firstOrNull;
        final heroTitle =
            heroBanner?['title']?.toString().trim().isNotEmpty == true
                ? heroBanner!['title'].toString()
                : 'Rent instead of buying.';
        final heroSubtitle =
            heroBanner?['subtitle']?.toString().trim().isNotEmpty == true
                ? heroBanner!['subtitle'].toString()
                : 'Verified cameras, laptops & tools from people near you.';
        final heroCta =
            heroBanner?['ctaLabel']?.toString().trim().isNotEmpty == true
                ? heroBanner!['ctaLabel'].toString()
                : 'Explore gear';
        final heroImageUrl = heroBanner?['imageUrl']?.toString().trim();
        final heroTargetCat = heroBanner?['targetCategory']?.toString();

        return RefreshIndicator(
          onRefresh: () => ref.refresh(homeDataProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              // Location selector (syncs directly with Search city filter)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _pickLocation(context, location),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on_rounded,
                          size: 16, color: UsrexoColors.orange),
                      const SizedBox(width: 4),
                      Text(
                        _autoDetecting ? 'Detecting location...' : location,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: UsrexoColors.navy,
                        ),
                      ),
                      if (_autoDetecting) ...[
                        const SizedBox(width: 6),
                        const SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: UsrexoColors.orange,
                          ),
                        ),
                      ] else
                        const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 16, color: Colors.black54),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Search bar entry
              InkWell(
                onTap: () => _openSearch(),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: UsrexoColors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: UsrexoColors.ivoryBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search_rounded,
                          size: 18, color: Colors.black45),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('Search cameras, laptops, drills, tents...',
                            style:
                                TextStyle(fontSize: 12, color: Colors.black45)),
                      ),
                      Icon(Icons.tune_rounded,
                          size: 18, color: UsrexoColors.orange),
                    ],
                  ),
                ),
              ),

              if (settings['announcementActive'] == true &&
                  settings['announcementText'] != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                      color: UsrexoColors.navySoft,
                      borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded,
                          size: 15, color: UsrexoColors.orange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          settings['announcementText'].toString(),
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: UsrexoColors.navy),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // Hero banner (uses active Admin HOME_HERO banner when configured, else default artwork)
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: (heroImageUrl != null &&
                              heroImageUrl.startsWith('http'))
                          ? UsrexoImage(
                              url: heroImageUrl,
                              fit: BoxFit.cover,
                              borderRadius: 0)
                          : Image.asset('assets/images/banner-hero.jpg',
                              fit: BoxFit.cover),
                    ),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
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
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                                color: UsrexoColors.orange,
                                borderRadius: BorderRadius.circular(999)),
                            child: const Text('RENT • SHARE • EARN',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(height: 10),
                          Text(heroTitle,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(heroSubtitle,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: UsrexoColors.white,
                              foregroundColor: UsrexoColors.navy,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                            ),
                            onPressed: () {
                              String matchedCatId = 'all';
                              if (heroTargetCat != null &&
                                  heroTargetCat.isNotEmpty) {
                                final match = categories
                                    .cast<Map>()
                                    .where((c) =>
                                        c['id']?.toString() == heroTargetCat ||
                                        c['slug']?.toString().toLowerCase() ==
                                            heroTargetCat.toLowerCase())
                                    .firstOrNull;
                                if (match != null && match['active'] == true) {
                                  matchedCatId = match['id'].toString();
                                }
                              }
                              _openSearch(categoryId: matchedCatId);
                            },
                            child: Text(heroCta,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (categories.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Text('Browse Categories',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: UsrexoColors.navy)),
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
                            SnackBar(
                                content: Text(cat['launchNote']?.toString() ??
                                    'Coming soon after verification rollout')),
                          );
                          return;
                        }
                        _openSearch(categoryId: cat['id']?.toString() ?? 'all');
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: active
                              ? UsrexoColors.white
                              : const Color(0xFFF2EDE4),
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
                                    UsrexoColors.navyDeep.withValues(
                                        alpha: active ? 0.82 : 0.72),
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Align(
                                    alignment: Alignment.topRight,
                                    child: active
                                        ? const SizedBox.shrink()
                                        : Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                                color: UsrexoColors.orange,
                                                shape: BoxShape.circle),
                                            child: const Icon(
                                                Icons.lock_rounded,
                                                size: 12,
                                                color: Colors.white),
                                          ),
                                  ),
                                  Text(
                                    cat['name']
                                        .toString()
                                        .split('&')
                                        .first
                                        .trim(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white),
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
              ],

              // Featured Gear (hidden cleanly when empty — no blank 204px gap)
              if (featured.isNotEmpty) ...[
                const SizedBox(height: 18),
                _SectionHeader(
                  title: 'Featured Gear',
                  onSeeAll: () => _openSearch(sort: 'popular'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 212,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: featured.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) {
                      final p = featured[i] as Map<String, dynamic>;
                      final imgs = (p['images'] as List?) ?? [];
                      final thumb = imgs.isNotEmpty
                          ? (imgs.first as Map)['url']?.toString()
                          : null;
                      final reviewCount =
                          ((p['reviewCount'] as num?)?.toInt() ?? 0);
                      final hasDeal = _hasWeeklyDeal(p);
                      final myId = mapVal(ref.watch(authProvider).user, 'id')
                          ?.toString();
                      final isMine =
                          myId != null && p['ownerId']?.toString() == myId;

                      return InkWell(
                        onTap: () => context.push('/products/${p['id']}'),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: 174,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: UsrexoColors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: UsrexoColors.ivoryBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Stack(
                                children: [
                                  UsrexoImage(
                                      url: thumb,
                                      height: 100,
                                      width: double.infinity,
                                      borderRadius: 12),
                                  if (hasDeal)
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF059669),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Weekly deal',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ),
                                  if (isMine)
                                    Positioned(
                                      bottom: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: UsrexoColors.navy
                                              .withValues(alpha: 0.9),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Your item',
                                          style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                p['name']?.toString() ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                    color: UsrexoColors.navy),
                              ),
                              const Spacer(),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${formatINR(p['dailyPrice'])}/day',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                        color: UsrexoColors.navy),
                                  ),
                                  if (reviewCount > 0)
                                    Row(
                                      children: [
                                        const Icon(Icons.star_rounded,
                                            size: 13.5,
                                            color: UsrexoColors.orange),
                                        Text(
                                          ((p['rating'] as num?) ?? 0)
                                              .toStringAsFixed(1),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 11),
                                        ),
                                      ],
                                    )
                                  else
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: UsrexoColors.navySoft,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        'New',
                                        style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: UsrexoColors.navy),
                                      ),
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
              ],

              const SizedBox(height: 18),

              // Earn CTA Banner (dynamic commission % from Admin settings)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [UsrexoColors.orange, UsrexoColors.orangeDeep]),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Earn from your unused gear',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(
                              'Same account. Keep $keepPctText% of every rental.',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: UsrexoColors.navy,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                      onPressed: () {
                        ref.read(appModeProvider.notifier).state =
                            AppMode.owner;
                        ref.read(selectedTabProvider.notifier).state = 0;
                        context.push('/owner/listings/new');
                      },
                      child: const Text('List Item',
                          style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),

              if (recent.isNotEmpty) ...[
                const SizedBox(height: 18),
                _SectionHeader(
                  title: 'Recently Added',
                  onSeeAll: () => _openSearch(),
                ),
                const SizedBox(height: 10),
                ...recent.take(5).map((item) {
                  final p = item as Map<String, dynamic>;
                  final imgs = (p['images'] as List?) ?? [];
                  final thumb = imgs.isNotEmpty
                      ? (imgs.first as Map)['url']?.toString()
                      : null;
                  final hasDeal = _hasWeeklyDeal(p);
                  final reviewCount =
                      ((p['reviewCount'] as num?)?.toInt() ?? 0);
                  final myId =
                      mapVal(ref.watch(authProvider).user, 'id')?.toString();
                  final isMine =
                      myId != null && p['ownerId']?.toString() == myId;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: UsrexoColors.white,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => context.push('/products/${p['id']}'),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: UsrexoColors.ivoryBorder),
                          ),
                          child: Row(
                            children: [
                              UsrexoImage(
                                  url: thumb,
                                  width: 64,
                                  height: 64,
                                  borderRadius: 12),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p['name']?.toString() ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: UsrexoColors.navy),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${p['location']} • Deposit ${formatINR(p['securityDeposit'])}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 11, color: Colors.black54),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        if (isMine) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: UsrexoColors.navy,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Your item',
                                              style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        if (hasDeal) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFECFDF5),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Weekly deal',
                                              style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF065F46)),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        if (reviewCount > 0) ...[
                                          const Icon(Icons.star_rounded,
                                              size: 12.5,
                                              color: UsrexoColors.orange),
                                          const SizedBox(width: 2),
                                          Text(
                                            '${((p['rating'] as num?) ?? 0).toStringAsFixed(1)} ($reviewCount)',
                                            style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.black87),
                                          ),
                                        ] else
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: UsrexoColors.navySoft,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'New',
                                              style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: UsrexoColors.navy),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${formatINR(p['dailyPrice'])}/day',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                        color: UsrexoColors.navy),
                                  ),
                                  const SizedBox(height: 6),
                                  const Icon(Icons.chevron_right_rounded,
                                      size: 18, color: Colors.black38),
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
            ],
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback onSeeAll;
  const _SectionHeader({required this.title, required this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title,
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: UsrexoColors.navy)),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: UsrexoColors.orangeDeep,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onSeeAll,
          iconAlignment: IconAlignment.end,
          label: const Text('See all',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          icon: const Icon(Icons.arrow_forward_rounded, size: 14),
        ),
      ],
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  Widget _box({double? width, required double height, double radius = 14}) =>
      Container(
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
        _box(width: 140, height: 18, radius: 8),
        const SizedBox(height: 12),
        _box(height: 44),
        const SizedBox(height: 14),
        _box(height: 152, radius: 20),
        const SizedBox(height: 18),
        _box(width: 130, height: 18, radius: 8),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.05,
          children: List.generate(6, (_) => _box(height: 90, radius: 16)),
        ),
        const SizedBox(height: 18),
        _box(width: 120, height: 18, radius: 8),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _box(height: 170, radius: 16)),
            const SizedBox(width: 12),
            Expanded(child: _box(height: 170, radius: 16)),
          ],
        ),
      ],
    );
  }
}
