import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/api_client.dart';

class OwnerRepository {
  final Dio _dio;
  OwnerRepository(this._dio);

  Future<List<dynamic>> fetchMyListings() async =>
      List<dynamic>.from((await _dio.get('/owner/listings')).data);

  Future<List<dynamic>> fetchOwnerBookings() async =>
      List<dynamic>.from((await _dio.get('/bookings', queryParameters: {'as': 'owner'})).data);

  Future<List<dynamic>> fetchEarnings() async =>
      List<dynamic>.from((await _dio.get('/owner/earnings')).data);

  Future<Map<String, dynamic>> presignUpload({
    required String fileName,
    required String contentType,
    String folder = 'products',
  }) async {
    final res = await _dio.post('/uploads/presign', data: {
      'fileName': fileName,
      'contentType': contentType,
      'folder': folder,
    });
    return Map<String, dynamic>.from(res.data);
  }

  /// Requests a server-side Cloudinary signature, uploads the real image bytes
  /// directly to Cloudinary, and returns the permanent HTTPS `secure_url`.
  Future<String> uploadImage(XFile file, {String folder = 'products'}) async {
    final ext = file.name.split('.').last.toLowerCase();
    final contentType = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

    final presign = await presignUpload(
      fileName: file.name,
      contentType: contentType,
      folder: folder,
    );

    final bytes = await file.readAsBytes();
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: file.name,
      ),
      'api_key': presign['apiKey'].toString(),
      'timestamp': presign['timestamp'].toString(),
      'signature': presign['signature'].toString(),
      'folder': presign['folder'].toString(),
      'public_id': presign['publicId'].toString(),
    });

    // Separate Dio client so the Usrexo Bearer JWT is never sent to Cloudinary.
    final uploadDio = Dio();
    final res = await uploadDio.post(
      presign['uploadUrl'].toString(),
      data: formData,
    );

    final data = Map<String, dynamic>.from(res.data as Map);
    final secureUrl = data['secure_url']?.toString();
    if (secureUrl == null || secureUrl.isEmpty) {
      throw Exception('Image upload succeeded but Cloudinary returned no URL.');
    }
    return secureUrl;
  }

  Future<Map<String, dynamic>> createListing(Map<String, dynamic> payload) async {
    final res = await _dio.post('/owner/listings', data: payload);
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> updateListing(String id, Map<String, dynamic> payload) async {
    final res = await _dio.patch('/owner/listings/$id', data: payload);
    return Map<String, dynamic>.from(res.data);
  }

  Future<void> toggleListingStatus(String id, String status) =>
      _dio.patch('/owner/listings/$id/status', data: {'status': status});

  Future<void> deleteListing(String id) => _dio.delete('/owner/listings/$id');

  Future<Map<String, dynamic>> fetchBlockedDates(String productId) async {
    final res = await _dio.get('/owner/listings/$productId/blocked-dates');
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<void> addBlockedDates(
    String productId, {
    required String startDate,
    required String endDate,
    String? reason,
  }) =>
      _dio.post('/owner/listings/$productId/blocked-dates', data: {
        'startDate': startDate,
        'endDate': endDate,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      });

  Future<void> removeBlockedDate(String productId, String dateId) =>
      _dio.delete('/owner/listings/$productId/blocked-dates/$dateId');
}

final ownerRepositoryProvider = Provider<OwnerRepository>(
  (ref) => OwnerRepository(ref.watch(dioProvider)),
);
