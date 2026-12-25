import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/usrexo_theme.dart';
import '../../features/auth/presentation/auth_screens.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/bookings/presentation/booking_detail_screen.dart';
import '../../features/bookings/presentation/booking_request_screen.dart';
import '../../features/bookings/presentation/checkout_screen.dart';
import '../../features/chat/presentation/chat_screens.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/owner/presentation/add_edit_product_screen.dart';
import '../../features/owner/presentation/owner_earnings_screen.dart';
import '../../features/product/presentation/product_detail_screen.dart';
import '../../features/profile/presentation/profile_screens.dart';
import '../../features/shell/main_shell.dart';

const _authRoutes = {'/onboarding', '/login'};

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRefreshListenableProvider);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (_, state) {
      final session = ref.read(authProvider);
      final loc = state.matchedLocation;

      if (!session.initialized) {
        return loc == '/splash' ? null : '/splash';
      }

      if (!session.authenticated) {
        if (loc == '/splash') return '/onboarding';
        return _authRoutes.contains(loc) ? null : '/login';
      }

      if (session.needsProfileSetup) {
        return loc == '/profile-setup' ? null : '/profile-setup';
      }

      if (loc == '/splash' || _authRoutes.contains(loc)) {
        return '/home';
      }
      return null;
    },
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
        redirect: (_, state) => state.extra is Map<String, dynamic> ? null : '/home',
        builder: (_, state) => BookingRequestScreen(product: state.extra as Map<String, dynamic>),
      ),
      GoRoute(
        path: '/bookings/:id',
        builder: (_, state) => BookingDetailScreen(bookingId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bookings/:id/checkout',
        redirect: (_, state) => state.extra is Map<String, dynamic> ? null : '/home',
        builder: (_, state) => CheckoutScreen(booking: state.extra as Map<String, dynamic>),
      ),
      GoRoute(
        path: '/owner/listings/new',
        builder: (_, state) => AddEditProductScreen(
          existing: state.extra is Map<String, dynamic> ? state.extra as Map<String, dynamic> : null,
        ),
      ),
      GoRoute(
        path: '/owner/earnings',
        builder: (_, __) => Scaffold(
          backgroundColor: UsrexoColors.ivory,
          appBar: AppBar(
            backgroundColor: UsrexoColors.white,
            surfaceTintColor: Colors.transparent,
            title: const Text(
              'Earnings & Payouts',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: UsrexoColors.navy),
            ),
          ),
          body: const OwnerEarningsScreen(),
        ),
      ),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) {
          final extra = state.extra is Map<String, dynamic> ? state.extra as Map<String, dynamic> : <String, dynamic>{};
          return ChatRoomScreen(
            conversationId: state.pathParameters['id']!,
            counterpartName: extra['name']?.toString() ?? 'Member',
            productName: extra['product']?.toString() ?? '',
            avatarUrl: extra['avatarUrl']?.toString(),
            productThumb: extra['productThumb']?.toString(),
            roleLabel: extra['roleLabel']?.toString(),
          );
        },
      ),
      GoRoute(path: '/notifications', builder: (_, __) => const NotificationsScreen()),
      GoRoute(path: '/profile/edit', builder: (_, __) => const EditProfileScreen()),
      GoRoute(path: '/profile/addresses', builder: (_, __) => const SavedAddressesScreen()),
      GoRoute(path: '/profile/payments', builder: (_, __) => const PaymentHistoryScreen()),
      GoRoute(path: '/profile/reviews', builder: (_, __) => const MyReviewsScreen()),
      GoRoute(path: '/profile/support', builder: (_, __) => const HelpSupportScreen()),
      GoRoute(path: '/profile/policies', builder: (_, __) => const PoliciesScreen()),
    ],
  );
});
