import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/bookings_repository.dart';

final renterBookingsProvider = FutureProvider<List<dynamic>>(
  (ref) => ref.watch(bookingsRepositoryProvider).listBookings(role: 'renter'),
);

final bookingDetailProvider = FutureProvider.family<Map<String, dynamic>, String>(
  (ref, id) => ref.watch(bookingsRepositoryProvider).getBookingDetail(id),
);
