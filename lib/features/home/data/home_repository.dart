import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class HomeRepository {
  final Dio _dio;
  HomeRepository(this._dio);

  Future<Map<String, dynamic>> fetchHome() async {
    final res = await _dio.get('/home');
    return Map<String, dynamic>.from(res.data);
  }
}

final homeRepositoryProvider = Provider<HomeRepository>((ref) => HomeRepository(ref.watch(dioProvider)));

final homeDataProvider = FutureProvider<Map<String, dynamic>>(
  (ref) => ref.watch(homeRepositoryProvider).fetchHome(),
);
