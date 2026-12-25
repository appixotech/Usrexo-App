import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class BookingsRepository {
  final Dio _dio;
  BookingsRepository(this._dio);

  Future<Map<String, dynamic>> fetchQuote({
    required String productId,
    required String startDate,
    required String endDate,
    String mode = 'DATE',
    int? hours,
  }) async {
    final res = await _dio.post('/bookings/quote', data: {
      'productId': productId,
      'startDate': startDate,
      'endDate': endDate,
      'mode': mode,
      if (hours != null) 'hours': hours,
    });
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> createBooking({
    required String productId,
    required String startDate,
    required String endDate,
    String mode = 'DATE',
    int? hours,
    String? rentalUnit,
    int? quantity,
    required String pickupMethod,
  }) async {
    final res = await _dio.post('/bookings', data: {
      'productId': productId,
      'startDate': startDate,
      'endDate': endDate,
      'mode': mode,
      if (hours != null) 'hours': hours,
      if (rentalUnit != null) 'rentalUnit': rentalUnit,
      if (quantity != null) 'quantity': quantity,
      'pickupMethod': pickupMethod,
    });
    return Map<String, dynamic>.from(res.data);
  }

  Future<List<dynamic>> listBookings({String role = 'renter'}) async {
    final res = await _dio.get('/bookings', queryParameters: {'as': role});
    return List<dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> getBookingDetail(String id) async {
    final res = await _dio.get('/bookings/$id');
    return Map<String, dynamic>.from(res.data);
  }

  Future<void> ownerRespond(String bookingId, String decision) =>
      _dio.post('/bookings/$bookingId/owner-respond', data: {'decision': decision});

  Future<Map<String, dynamic>> createRazorpayOrder(String bookingId) async {
    final res = await _dio.post('/bookings/$bookingId/razorpay-order');
    return Map<String, dynamic>.from(res.data);
  }

  Future<void> payBooking(
    String bookingId,
    String method, {
    String? razorpayOrderId,
    String? razorpayPaymentId,
    String? razorpaySignature,
  }) =>
      _dio.post('/bookings/$bookingId/pay', data: {
        'method': method,
        if (razorpayOrderId != null) 'razorpayOrderId': razorpayOrderId,
        if (razorpayPaymentId != null) 'razorpayPaymentId': razorpayPaymentId,
        if (razorpaySignature != null) 'razorpaySignature': razorpaySignature,
      });

  Future<void> confirmHandover(String bookingId, String otp, {String? photoUrl, String? notes}) =>
      _dio.post('/bookings/$bookingId/handover', data: {
        'otp': otp,
        if (photoUrl != null) 'photoUrl': photoUrl,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      });

  Future<void> initiateReturn(String bookingId) =>
      _dio.post('/bookings/$bookingId/return-initiate');

  Future<void> confirmReturn(String bookingId, String otp, {String? photoUrl, String? notes}) =>
      _dio.post('/bookings/$bookingId/return-confirm', data: {
        'otp': otp,
        if (photoUrl != null) 'photoUrl': photoUrl,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      });

  Future<void> cancelBooking(String bookingId, String reason) =>
      _dio.post('/bookings/$bookingId/cancel', data: {'reason': reason});

  Future<void> submitReview({required String bookingId, required int rating, required String comment}) =>
      _dio.post('/reviews', data: {'bookingId': bookingId, 'rating': rating, 'comment': comment});

  Future<void> raiseDispute({
    required String bookingId,
    required String targetLabel,
    required String reason,
    required String description,
  }) =>
      _dio.post('/reports', data: {
        'targetType': 'BOOKING',
        'targetId': bookingId,
        'targetLabel': targetLabel,
        'reason': reason,
        'description': description,
        'priority': 'HIGH',
      });
}

final bookingsRepositoryProvider = Provider<BookingsRepository>(
  (ref) => BookingsRepository(ref.watch(dioProvider)),
);
