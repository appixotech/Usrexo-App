import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/owner_repository.dart';

final ownerListingsProvider = FutureProvider<List<dynamic>>(
  (ref) => ref.watch(ownerRepositoryProvider).fetchMyListings(),
);

final ownerBookingsProvider = FutureProvider<List<dynamic>>(
  (ref) => ref.watch(ownerRepositoryProvider).fetchOwnerBookings(),
);

final ownerEarningsProvider = FutureProvider<List<dynamic>>(
  (ref) => ref.watch(ownerRepositoryProvider).fetchEarnings(),
);
