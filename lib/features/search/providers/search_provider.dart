import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

/// Default upper ceiling — treated as "Any price" so high-value gear is never hidden.
const int kSearchMaxPriceCap = 10000;

class SearchFilter {
  final String query;
  final String categoryId;
  final String city;
  final double? lat;
  final double? lng;
  final int? radiusKm;
  final int maxPrice;
  final String sort;

  const SearchFilter({
    this.query = '',
    this.categoryId = 'all',
    this.city = 'All',
    this.lat,
    this.lng,
    this.radiusKm,
    this.maxPrice = kSearchMaxPriceCap,
    this.sort = 'popular',
  });

  bool get hasCoords => lat != null && lng != null;

  int get activeExtraFilterCount {
    int count = 0;
    if (city != 'All' || hasCoords) count++;
    if (radiusKm != null) count++;
    if (maxPrice < kSearchMaxPriceCap) count++;
    if (sort != 'popular') count++;
    return count;
  }

  bool get hasAnyFilter =>
      query.trim().isNotEmpty || categoryId != 'all' || activeExtraFilterCount > 0;

  SearchFilter copyWith({
    String? query,
    String? categoryId,
    String? city,
    double? lat,
    double? lng,
    int? radiusKm,
    int? maxPrice,
    String? sort,
    bool clearCoords = false,
    bool clearRadius = false,
  }) {
    return SearchFilter(
      query: query ?? this.query,
      categoryId: categoryId ?? this.categoryId,
      city: city ?? this.city,
      lat: clearCoords ? null : (lat ?? this.lat),
      lng: clearCoords ? null : (lng ?? this.lng),
      radiusKm: clearRadius ? null : (radiusKm ?? this.radiusKm),
      maxPrice: maxPrice ?? this.maxPrice,
      sort: sort ?? this.sort,
    );
  }
}

final searchFilterProvider = StateProvider<SearchFilter>((ref) => const SearchFilter());

final searchResultsProvider = FutureProvider<List<dynamic>>((ref) async {
  final filter = ref.watch(searchFilterProvider);
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/products', queryParameters: {
    if (filter.query.trim().isNotEmpty) 'q': filter.query.trim(),
    if (filter.categoryId != 'all') 'categoryId': filter.categoryId,
    if (!filter.hasCoords && filter.city != 'All') 'city': filter.city,
    if (filter.hasCoords) 'lat': filter.lat,
    if (filter.hasCoords) 'lng': filter.lng,
    if (filter.hasCoords && filter.radiusKm != null) 'radiusKm': filter.radiusKm,
    if (filter.maxPrice < kSearchMaxPriceCap) 'maxPrice': filter.maxPrice,
    'sort': filter.sort,
  });
  return List<dynamic>.from(res.data);
});
