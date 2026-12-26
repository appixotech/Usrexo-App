import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/services/location_service.dart';
import '../../home/data/home_repository.dart';
import '../providers/search_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _queryCtrl = TextEditingController();
  Timer? _debounce;
  bool _filtersOpen = false;
  double? _draftMaxPrice;

  static const _trending = ['Camera', 'Laptop', 'Drill', 'Tent', 'Chair'];

  @override
  void dispose() {
    _debounce?.cancel();
    _queryCtrl.dispose();
    super.dispose();
  }

  void _applyQuery(String val) {
    final current = ref.read(searchFilterProvider);
    ref.read(searchFilterProvider.notifier).state = current.copyWith(query: val);
  }

  void _resetAll() {
    _debounce?.cancel();
    _queryCtrl.clear();
    setState(() => _draftMaxPrice = null);
    ref.read(activeLocationProvider.notifier).state = 'All cities';
    ref.read(activeLocationCoordsProvider.notifier).state = SelectedLocation.allCities;
    ref.read(searchFilterProvider.notifier).state = const SearchFilter();
  }

  Future<void> _pickSearchLocation() async {
    final currentLabel = ref.read(activeLocationProvider);
    final picked = await showLocationPickerSheet(
      context,
      title: 'Search near location',
      allowAllCities: true,
      currentLabel: currentLabel,
    );
    if (picked == null || !mounted) return;
    ref.read(activeLocationProvider.notifier).state = picked.label;
    ref.read(activeLocationCoordsProvider.notifier).state = picked;
    final current = ref.read(searchFilterProvider);
    ref.read(searchFilterProvider.notifier).state = current.copyWith(
      city: picked.isAllCities ? 'All' : (picked.city.isNotEmpty ? picked.city : picked.label),
      lat: picked.lat,
      lng: picked.lng,
      clearCoords: !picked.hasCoords,
      clearRadius: !picked.hasCoords,
      sort: picked.hasCoords ? 'nearest' : 'popular',
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(searchFilterProvider);
    final resultsAsync = ref.watch(searchResultsProvider);
    final homeAsync = ref.watch(homeDataProvider);
    final categories = ((mapVal(homeAsync.valueOrNull, 'categories') as List?) ?? [])
        .where((c) => (c as Map)['active'] == true)
        .toList();

    final sliderVal = (_draftMaxPrice ?? filter.maxPrice.toDouble()).clamp(200.0, kSearchMaxPriceCap.toDouble());
    final isCapped = sliderVal < kSearchMaxPriceCap;
    final extraCount = filter.activeExtraFilterCount;

    return Column(
      children: [
        // Sticky search & filter header
        Container(
          color: UsrexoColors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _queryCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (val) {
                        _debounce?.cancel();
                        _applyQuery(val);
                      },
                      onChanged: (val) {
                        setState(() {});
                        _debounce?.cancel();
                        _debounce = Timer(const Duration(milliseconds: 350), () {
                          if (!mounted) return;
                          _applyQuery(val);
                        });
                      },
                      decoration: InputDecoration(
                        hintText: 'Search cameras, laptops, tools...',
                        prefixIcon: const Icon(Icons.search_rounded, color: Colors.black45),
                        suffixIcon: _queryCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _debounce?.cancel();
                                  _queryCtrl.clear();
                                  setState(() {});
                                  _applyQuery('');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: UsrexoColors.ivory,
                        contentPadding: const EdgeInsets.symmetric(vertical: 11),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: UsrexoColors.ivoryBorder),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Badge(
                    isLabelVisible: extraCount > 0,
                    label: Text('$extraCount'),
                    backgroundColor: UsrexoColors.orange,
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: (_filtersOpen || extraCount > 0) ? UsrexoColors.navy : UsrexoColors.ivory,
                          foregroundColor: (_filtersOpen || extraCount > 0) ? Colors.white : UsrexoColors.navy,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                        icon: const Icon(Icons.tune_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Category & Date pills
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        avatar: Icon(
                          Icons.date_range_rounded,
                          size: 14,
                          color: filter.hasDates ? Colors.white : UsrexoColors.orangeDeep,
                        ),
                        label: Text(
                          filter.hasDates
                              ? '${DateFormat('d MMM').format(filter.startDate!)} – ${DateFormat('d MMM').format(filter.endDate!)}'
                              : 'Dates',
                        ),
                        selected: filter.hasDates,
                        selectedColor: UsrexoColors.orange,
                        backgroundColor: UsrexoColors.orangeSoft,
                        side: BorderSide(
                          color: filter.hasDates
                              ? UsrexoColors.orange
                              : UsrexoColors.orange.withValues(alpha: 0.4),
                        ),
                        showCheckmark: false,
                        deleteIconColor: Colors.white,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: filter.hasDates ? Colors.white : UsrexoColors.orangeDeep,
                        ),
                        onDeleted: filter.hasDates
                            ? () => ref.read(searchFilterProvider.notifier).state =
                                filter.copyWith(clearDates: true)
                            : null,
                        onPressed: () async {
                          final now = DateTime.now();
                          final today = DateTime(now.year, now.month, now.day);
                          final picked = await showDateRangePicker(
                            context: context,
                            firstDate: today,
                            lastDate: today.add(const Duration(days: 365)),
                            initialDateRange: filter.hasDates
                                ? DateTimeRange(start: filter.startDate!, end: filter.endDate!)
                                : null,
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
                          ref.read(searchFilterProvider.notifier).state = filter.copyWith(
                            startDate: picked.start,
                            endDate: picked.end,
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('All'),
                        selected: filter.categoryId == 'all',
                        selectedColor: UsrexoColors.navy,
                        backgroundColor: UsrexoColors.ivory,
                        side: const BorderSide(color: UsrexoColors.ivoryBorder),
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: filter.categoryId == 'all' ? Colors.white : UsrexoColors.navy,
                        ),
                        onSelected: (_) => ref.read(searchFilterProvider.notifier).state = filter.copyWith(categoryId: 'all'),
                      ),
                    ),
                    ...categories.map((c) {
                      final cat = c as Map<String, dynamic>;
                      final id = cat['id'].toString();
                      final selected = filter.categoryId == id;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(cat['name'].toString().split('&').first.trim()),
                          selected: selected,
                          selectedColor: UsrexoColors.orange,
                          backgroundColor: UsrexoColors.ivory,
                          side: const BorderSide(color: UsrexoColors.ivoryBorder),
                          showCheckmark: false,
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : UsrexoColors.navy,
                          ),
                          onSelected: (_) => ref.read(searchFilterProvider.notifier).state = filter.copyWith(categoryId: id),
                        ),
                      );
                    }),
                  ],
                ),
              ),

              // Trending quick searches when input is empty
              if (_queryCtrl.text.isEmpty && !_filtersOpen) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: 28,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _trending.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, i) => InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        _queryCtrl.text = _trending[i];
                        setState(() {});
                        _applyQuery(_trending[i]);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: UsrexoColors.navySoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.trending_up_rounded, size: 12, color: UsrexoColors.orangeDeep),
                            const SizedBox(width: 4),
                            Text(_trending[i], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: UsrexoColors.navy)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              // Collapsible extra filters
              if (_filtersOpen) ...[
                const Divider(height: 22, color: UsrexoColors.ivoryBorder),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Max price / day', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
                    Text(
                      isCapped ? formatINR(sliderVal.round()) : 'Any price',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep),
                    ),
                  ],
                ),
                Slider(
                  min: 200,
                  max: kSearchMaxPriceCap.toDouble(),
                  divisions: 49,
                  value: sliderVal,
                  activeColor: UsrexoColors.orange,
                  onChanged: (v) => setState(() => _draftMaxPrice = v),
                  onChangeEnd: (v) {
                    setState(() => _draftMaxPrice = null);
                    ref.read(searchFilterProvider.notifier).state = filter.copyWith(maxPrice: v.round());
                  },
                ),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _pickSearchLocation,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                          decoration: BoxDecoration(
                            color: UsrexoColors.ivory,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: UsrexoColors.ivoryBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 15, color: UsrexoColors.orangeDeep),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  ref.watch(activeLocationProvider),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: UsrexoColors.navy),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.black45),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('sort_${filter.sort}_${filter.hasCoords}'),
                        initialValue: (!filter.hasCoords && filter.sort == 'nearest') ? 'popular' : filter.sort,
                        decoration: const InputDecoration(labelText: 'Sort by', contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                        items: [
                          if (filter.hasCoords)
                            const DropdownMenuItem(value: 'nearest', child: Text('Nearest first', style: TextStyle(fontSize: 12))),
                          const DropdownMenuItem(value: 'popular', child: Text('Popular', style: TextStyle(fontSize: 12))),
                          const DropdownMenuItem(value: 'price_low', child: Text('Price: Low → High', style: TextStyle(fontSize: 12))),
                          const DropdownMenuItem(value: 'price_high', child: Text('Price: High → Low', style: TextStyle(fontSize: 12))),
                        ],
                        onChanged: (v) {
                          if (v != null) ref.read(searchFilterProvider.notifier).state = filter.copyWith(sort: v);
                        },
                      ),
                    ),
                  ],
                ),
                if (filter.hasCoords) ...[
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text('Radius:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.black54)),
                        const SizedBox(width: 8),
                        for (final r in const <int?>[5, 10, 25, null]) ...[
                          ChoiceChip(
                            label: Text(r == null ? 'Any' : '$r km', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            selected: filter.radiusKm == r,
                            showCheckmark: false,
                            selectedColor: UsrexoColors.navy,
                            labelStyle: TextStyle(color: filter.radiusKm == r ? Colors.white : UsrexoColors.navy),
                            onSelected: (_) {
                              ref.read(searchFilterProvider.notifier).state = r == null
                                  ? filter.copyWith(clearRadius: true)
                                  : filter.copyWith(radiusKm: r);
                            },
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),

        // Results area
        Expanded(
          child: resultsAsync.when(
            loading: () => const UsrexoLoader(size: 60),
            error: (_, __) => EmptyStateCard(
              icon: Icons.wifi_off_rounded,
              title: 'Could not load results',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(searchResultsProvider),
            ),
            data: (items) {
              return Column(
                children: [
                  // Result count & quick Reset bar
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${items.length} ${items.length == 1 ? 'rental' : 'rentals'} found',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54),
                        ),
                        if (filter.hasAnyFilter)
                          InkWell(
                            onTap: _resetAll,
                            child: const Text(
                              'Reset all',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: UsrexoColors.orangeDeep),
                            ),
                          ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: items.isEmpty
                        ? RefreshIndicator(
                            onRefresh: () => ref.refresh(searchResultsProvider.future),
                            child: ListView(
                              children: [
                                const SizedBox(height: 36),
                                EmptyStateCard(
                                  icon: Icons.search_off_rounded,
                                  title: 'No matching rentals',
                                  subtitle: 'Try a broader keyword, different city, or clear filters.',
                                  actionLabel: 'Reset filters',
                                  onAction: _resetAll,
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: () => ref.refresh(searchResultsProvider.future),
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: items.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (_, i) {
                                final p = items[i] as Map<String, dynamic>;
                                final imgs = (p['images'] as List?) ?? [];
                                final thumb = imgs.isNotEmpty ? (imgs.first as Map)['url']?.toString() : null;
                                final catName = mapStr(p['category'], 'name', '').split('&').first.trim();
                                final rawCond = (p['condition']?.toString() ?? '').replaceAll('_', ' ').trim();
                                final condition = rawCond.isEmpty
                                    ? ''
                                    : rawCond
                                        .toLowerCase()
                                        .split(' ')
                                        .where((w) => w.isNotEmpty)
                                        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
                                        .join(' ');
                                final reviewCount = (p['reviewCount'] as num?)?.toInt() ?? 0;
                                final rating = (p['rating'] as num?) ?? 0;
                                final dailyPrice = (p['dailyPrice'] as num?) ?? 0;
                                final weeklyPrice = (p['weeklyPrice'] as num?) ?? 0;
                                final hasWeeklyDeal = dailyPrice > 0 && weeklyPrice > 0 && weeklyPrice < dailyPrice * 7;
                                final myId = mapVal(ref.watch(authProvider).user, 'id')?.toString();
                                final isMine = myId != null && p['ownerId']?.toString() == myId;
                                final isBookedNow = p['isBookedNow'] == true;
                                final freeDt = p['nextAvailableDate'] != null
                                    ? DateTime.tryParse(p['nextAvailableDate'].toString())?.toLocal()
                                    : null;
                                final bookedLabel = freeDt != null
                                    ? 'Booked • Free ${DateFormat('d MMM').format(freeDt)}'
                                    : 'Booked today';

                                return Material(
                                  color: UsrexoColors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    side: const BorderSide(color: UsrexoColors.ivoryBorder),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () => context.push('/products/${p['id']}'),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Stack(
                                            children: [
                                              UsrexoImage(
                                                url: thumb,
                                                width: 96,
                                                height: 96,
                                                borderRadius: 14,
                                              ),
                                              if (hasWeeklyDeal)
                                                Positioned(
                                                  top: 6,
                                                  left: 6,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF059669),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text(
                                                      'Weekly deal',
                                                      style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w800),
                                                    ),
                                                  ),
                                                ),
                                              if (isMine)
                                                Positioned(
                                                  bottom: 6,
                                                  left: 6,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: UsrexoColors.navy.withValues(alpha: 0.9),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: const Text(
                                                      'Your item',
                                                      style: TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w800),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: SizedBox(
                                              height: 96,
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      if (catName.isNotEmpty)
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: UsrexoColors.navySoft,
                                                            borderRadius: BorderRadius.circular(6),
                                                          ),
                                                          child: Text(catName, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: UsrexoColors.navy)),
                                                        ),
                                                      if (condition.isNotEmpty) ...[
                                                        const SizedBox(width: 5),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: UsrexoColors.ivory,
                                                            borderRadius: BorderRadius.circular(6),
                                                          ),
                                                          child: Text(condition, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Colors.black54)),
                                                        ),
                                                      ],
                                                      const Spacer(),
                                                      if (reviewCount > 0) ...[
                                                        const Icon(Icons.star_rounded, size: 14, color: UsrexoColors.orange),
                                                        Text(
                                                          ' ${rating.toStringAsFixed(1)}',
                                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                                                        ),
                                                      ] else
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: UsrexoColors.navySoft,
                                                            borderRadius: BorderRadius.circular(6),
                                                          ),
                                                          child: const Text(
                                                            'New',
                                                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    p['name']?.toString() ?? '',
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: UsrexoColors.navy, height: 1.2),
                                                  ),
                                                  const Spacer(),
                                                  Row(
                                                    crossAxisAlignment: CrossAxisAlignment.end,
                                                    children: [
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Row(
                                                              children: [
                                                                const Icon(Icons.location_on_outlined, size: 12, color: Colors.black45),
                                                                const SizedBox(width: 2),
                                                                Expanded(
                                                                  child: Text(
                                                                    p['distanceKm'] != null
                                                                        ? '${p['location']} • ${p['distanceKm']} km away'
                                                                        : (p['location']?.toString() ?? ''),
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            Row(
                                                              children: [
                                                                Flexible(
                                                                  child: Text(
                                                                    'Deposit ${formatINR(p['securityDeposit'] as num?)}',
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                    style: const TextStyle(fontSize: 10.5, color: Colors.black45),
                                                                  ),
                                                                ),
                                                                if (isBookedNow) ...[
                                                                  const SizedBox(width: 6),
                                                                  Container(
                                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                                    decoration: BoxDecoration(
                                                                      color: const Color(0xFFFFFBEB),
                                                                      borderRadius: BorderRadius.circular(5),
                                                                      border: Border.all(color: const Color(0xFFFDE68A)),
                                                                    ),
                                                                    child: Text(
                                                                      bookedLabel,
                                                                      style: const TextStyle(
                                                                        fontSize: 8.5,
                                                                        fontWeight: FontWeight.w800,
                                                                        color: Color(0xFF92400E),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      RichText(
                                                        text: TextSpan(
                                                          children: [
                                                            TextSpan(
                                                              text: formatINR(p['dailyPrice'] as num?),
                                                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep),
                                                            ),
                                                            const TextSpan(
                                                              text: '/day',
                                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.black45),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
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
          ),
        ),
      ],
    );
  }
}
