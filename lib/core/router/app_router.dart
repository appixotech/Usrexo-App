import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/auth_screens.dart';
import '../../features/bookings/presentation/booking_detail_screen.dart';
import '../../features/bookings/presentation/booking_request_screen.dart';
import '../../features/bookings/presentation/checkout_screen.dart';
import '../../features/chat/presentation/chat_screens.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/owner/presentation/add_edit_product_screen.dart';
import '../../features/product/presentation/product_detail_screen.dart';
import '../../features/profile/presentation/profile_screens.dart';
import '../../features/shell/main_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/splash',
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginOtpScreen()),
      GoRoute(path: '/profile-setup', builder: (_, __) => const ProfileSetupScreen()),
      GoRoute(path: '/home', builder: (_, __) => const MainShell()),
      GoRoute(
        path: '/products/:id',
        builder: (_, state) => ProductDetailScreen(productId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bookings/new',
        builder: (_, state) => BookingRequestScreen(product: state.extra as Map<String, dynamic>),
      ),
      GoRoute(
        path: '/bookings/:id',
        builder: (_, state) => BookingDetailScreen(bookingId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bookings/:id/checkout',
        builder: (_, state) => CheckoutScreen(booking: state.extra as Map<String, dynamic>),
      ),
      GoRoute(
        path: '/owner/listings/new',
        builder: (_, state) => AddEditProductScreen(
          existing: state.extra as Map<String, dynamic>?,
        ),
      ),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) {
          final extra = (state.extra as Map<String, dynamic>?) ?? {};
          return ChatRoomScreen(
            conversationId: state.pathParameters['id']!,
            counterpartName: extra['name']?.toString() ?? 'Member',
            productName: extra['product']?.toString() ?? '',
          );
        },
      ),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/profile/addresses', builder: (_, __) => const SavedAddressesScreen()),
      GoRoute(path: '/profile/payments', builder: (_, __) => const PaymentHistoryScreen()),
      GoRoute(path: '/profile/reviews', builder: (_, __) => const MyReviewsScreen()),
      GoRoute(path: '/profile/support', builder: (_, __) => const HelpSupportScreen()),
      GoRoute(path: '/profile/policies', builder: (_, __) => const PoliciesScreen()),
    ],
  );
});
