import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/bookings/providers/bookings_provider.dart';
import '../../features/chat/presentation/chat_screens.dart';
import '../../features/home/data/home_repository.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/owner/providers/owner_provider.dart';
import '../../features/profile/presentation/profile_screens.dart';
import '../../features/search/providers/search_provider.dart';

/// Centralized stale-while-revalidate & cross-provider invalidation helper.
/// Keeps all tabs fresh automatically on tab switch, app resume, push events,
/// and after every booking / listing / payment mutation.
class DataSync {
  static void refreshForTab(WidgetRef ref, AppMode mode, int tabIndex) {
    if (mode == AppMode.renter) {
      switch (tabIndex) {
        case 0:
          ref.invalidate(homeDataProvider);
          break;
        case 1:
          ref.invalidate(searchResultsProvider);
          break;
        case 2:
          ref.invalidate(renterBookingsProvider);
          break;
        case 3:
          ref.invalidate(conversationsProvider);
          break;
        case 4:
          ref.read(authProvider.notifier).refreshUser();
          ref.invalidate(myPaymentsProvider);
          ref.invalidate(myReviewsProvider);
          break;
      }
    } else {
      switch (tabIndex) {
        case 0:
          ref.invalidate(ownerListingsProvider);
          ref.invalidate(ownerBookingsProvider);
          ref.invalidate(ownerEarningsProvider);
          break;
        case 1:
          ref.invalidate(ownerListingsProvider);
          break;
        case 2:
          ref.invalidate(ownerBookingsProvider);
          break;
        case 3:
          ref.invalidate(ownerEarningsProvider);
          break;
        case 4:
          ref.read(authProvider.notifier).refreshUser();
          ref.invalidate(myPaymentsProvider);
          ref.invalidate(myReviewsProvider);
          break;
      }
    }
  }

  static void refreshAfterBookingChange(WidgetRef ref, [String? bookingId]) {
    if (bookingId != null && bookingId.isNotEmpty) {
      ref.invalidate(bookingDetailProvider(bookingId));
    }
    ref.invalidate(renterBookingsProvider);
    ref.invalidate(ownerBookingsProvider);
    ref.invalidate(ownerEarningsProvider);
    ref.invalidate(myPaymentsProvider);
    ref.invalidate(notificationsProvider);
  }

  static void refreshAfterListingChange(WidgetRef ref) {
    ref.invalidate(ownerListingsProvider);
    ref.invalidate(homeDataProvider);
    ref.invalidate(searchResultsProvider);
  }

  static void refreshAllOnLogout(WidgetRef ref) {
    ref.invalidate(renterBookingsProvider);
    ref.invalidate(ownerBookingsProvider);
    ref.invalidate(ownerListingsProvider);
    ref.invalidate(ownerEarningsProvider);
    ref.invalidate(conversationsProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(myPaymentsProvider);
    ref.invalidate(myReviewsProvider);
    ref.invalidate(searchResultsProvider);
  }
}
