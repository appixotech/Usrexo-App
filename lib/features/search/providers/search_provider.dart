import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class SearchFilter {
  final String query;
  final String categoryId;
  final String city;
  final int maxPrice;
  final String sort;

  const SearchFilter({
    this.query = '',
    this.categoryId = 'all',
    this.city = 'All',
    this.maxPrice = 2000,
    this.sort = 'popular',
  });

  SearchFilter copyWith({
    String? query,
    String? categoryId,
    String? city,
    int? maxPrice,
    String? sort,
  }) {
    return SearchFilter(
      query: query ?? this.query,
      categoryId: categoryId ?? this.categoryId,
      city: city ?? this.city,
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
    if (filter.city != 'All') 'city': filter.city,
    'maxPrice': filter.maxPrice,
    'sort': filter.sort,
  });
  return List<dynamic>.from(res.data);
});
