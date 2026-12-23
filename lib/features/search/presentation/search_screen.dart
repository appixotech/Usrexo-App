import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/usrexo_theme.dart';
import '../../../core/widgets/common_widgets.dart';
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

  @override
  void dispose() {
    _debounce?.cancel();
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(searchFilterProvider);
    final resultsAsync = ref.watch(searchResultsProvider);
    final homeAsync = ref.watch(homeDataProvider);
    final categories = ((mapVal(homeAsync.valueOrNull, 'categories') as List?) ?? [])
        .where((c) => (c as Map)['active'] == true)
        .toList();

    return Column(
      children: [
        Container(
          color: UsrexoColors.white,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _queryCtrl,
                      onChanged: (val) {
                        _debounce?.cancel();
                        _debounce = Timer(const Duration(milliseconds: 300), () {
                          ref.read(searchFilterProvider.notifier).state = filter.copyWith(query: val);
                        });
                      },
                      decoration: const InputDecoration(
                        hintText: 'Search product or area...',
                        prefixIcon: Icon(Icons.search_rounded),
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: _filtersOpen ? UsrexoColors.navy : UsrexoColors.ivory,
                      foregroundColor: _filtersOpen ? Colors.white : UsrexoColors.navy,
                    ),
                    onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Horizontal category filter pills
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('All'),
                        selected: filter.categoryId == 'all',
                        selectedColor: UsrexoColors.navy,
                        labelStyle: TextStyle(
                          fontSize: 11,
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
                          labelStyle: TextStyle(
                            fontSize: 11,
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
              if (_filtersOpen) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Max price / day', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    Text(formatINR(filter.maxPrice), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: UsrexoColors.orangeDeep)),
                  ],
                ),
                Slider(
                  min: 200,
                  max: 3000,
                  divisions: 28,
                  value: filter.maxPrice.toDouble(),
                  activeColor: UsrexoColors.orange,
                  onChanged: (v) => ref.read(searchFilterProvider.notifier).state = filter.copyWith(maxPrice: v.round()),
                ),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: filter.city,
                        decoration: const InputDecoration(labelText: 'City', contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                        items: const ['All', 'Noida', 'Bengaluru', 'New Delhi', 'Mumbai']
                            .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) ref.read(searchFilterProvider.notifier).state = filter.copyWith(city: v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: filter.sort,
                        decoration: const InputDecoration(labelText: 'Sort', contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                        items: const [
                          DropdownMenuItem(value: 'popular', child: Text('Popular', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'price_low', child: Text('Low → High', style: TextStyle(fontSize: 12))),
                          DropdownMenuItem(value: 'price_high', child: Text('High → Low', style: TextStyle(fontSize: 12))),
                        ],
                        onChanged: (v) {
                          if (v != null) ref.read(searchFilterProvider.notifier).state = filter.copyWith(sort: v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: resultsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator(color: UsrexoColors.navy)),
            error: (_, __) => EmptyStateCard(
              icon: Icons.wifi_off_rounded,
              title: 'Could not load results',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(searchResultsProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return EmptyStateCard(
                  icon: Icons.search_off_rounded,
                  title: 'No matching rentals',
                  subtitle: 'Try widening your price range or clearing filters.',
                  actionLabel: 'Reset filters',
                  onAction: () {
                    _queryCtrl.clear();
                    ref.read(searchFilterProvider.notifier).state = const SearchFilter();
                  },
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final p = items[i] as Map<String, dynamic>;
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
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
