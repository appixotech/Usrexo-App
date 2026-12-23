import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class ProductRepository {
  final Dio _dio;
  ProductRepository(this._dio);

  Future<Map<String, dynamic>> fetchProduct(String id) async {
    final res = await _dio.get('/products/$id');
    return Map<String, dynamic>.from(res.data);
  }

  Future<void> submitReport({
    required String targetId,
    required String targetLabel,
    required String reason,
    required String description,
  }) =>
      _dio.post('/reports', data: {
        'targetType': 'PRODUCT',
        'targetId': targetId,
        'targetLabel': targetLabel,
        'reason': reason,
        'description': description,
      });
}

final productRepositoryProvider = Provider<ProductRepository>(
  (ref) => ProductRepository(ref.watch(dioProvider)),
);

final productDetailProvider = FutureProvider.family<Map<String, dynamic>, String>(
  (ref, id) => ref.watch(productRepositoryProvider).fetchProduct(id),
);
