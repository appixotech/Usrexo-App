import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/usrexo_theme.dart';
import '../auth/providers/auth_provider.dart';
import '../bookings/presentation/bookings_list_screen.dart';
import '../chat/presentation/chat_screens.dart';
import '../home/presentation/home_screen.dart';
import '../owner/presentation/owner_dashboard_screen.dart';
import '../owner/presentation/owner_earnings_screen.dart';
import '../owner/presentation/owner_listings_screen.dart';
import '../owner/providers/owner_provider.dart';
import '../profile/presentation/profile_screens.dart';
import '../search/presentation/search_screen.dart';

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appModeProvider);
    final tab = ref.watch(selectedTabProvider);
    final isOwner = mode == AppMode.owner;

    final pendingOwnerCount = (ref.watch(ownerBookingsProvider).valueOrNull ?? [])
        .where((b) => (b as Map)['status'] == 'PENDING')
        .length;

    const renterTabs = [
      HomeScreen(),
      SearchScreen(),
      BookingsListScreen(asOwner: false),
      ChatListScreen(),
      ProfileScreen(),
    ];

    const ownerTabs = [
      OwnerDashboardScreen(),
      OwnerListingsScreen(),
      BookingsListScreen(asOwner: true),
      OwnerEarningsScreen(),
      ProfileScreen(),
    ];

    final items = isOwner
        ? [
            const BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
            const BottomNavigationBarItem(icon: Icon(Icons.inventory_2_rounded), label: 'My Items'),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: pendingOwnerCount > 0,
                label: Text('$pendingOwnerCount'),
                backgroundColor: UsrexoColors.orange,
                child: const Icon(Icons.inbox_rounded),
              ),
              label: 'Requests',
            ),
            const BottomNavigationBarItem(icon: Icon(Icons.account_balance_wallet_rounded), label: 'Earnings'),
            const BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
          ]
        : const [
            BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
            BottomNavigationBarItem(icon: Icon(Icons.search_rounded), label: 'Search'),
            BottomNavigationBarItem(icon: Icon(Icons.calendar_today_rounded), label: 'Bookings'),
            BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_rounded), label: 'Chat'),
            BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
          ];

    final safeIndex = tab.clamp(0, 4);
    final canExitApp = !isOwner && safeIndex == 0;

    return PopScope(
      canPop: canExitApp,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Standard mobile UX: Back from any secondary tab returns to Home tab;
        // Back from Owner Dashboard returns to Renter Home.
        if (safeIndex != 0) {
          ref.read(selectedTabProvider.notifier).state = 0;
        } else if (isOwner) {
          ref.read(appModeProvider.notifier).state = AppMode.renter;
          ref.read(selectedTabProvider.notifier).state = 0;
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Image.asset('assets/images/usrexo-logo.png', height: 25),
          actions: [
            IconButton(
              onPressed: () => context.push('/notifications'),
              icon: const Icon(Icons.notifications_none_rounded),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ActionChip(
                backgroundColor: isOwner ? UsrexoColors.orangeSoft : UsrexoColors.navySoft,
                label: Text(
                  isOwner ? 'Owner Mode' : 'List Item',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isOwner ? UsrexoColors.orangeDeep : UsrexoColors.navy,
                  ),
                ),
                onPressed: () {
                  ref.read(appModeProvider.notifier).state = isOwner ? AppMode.renter : AppMode.owner;
                  ref.read(selectedTabProvider.notifier).state = 0;
                },
              ),
            ),
          ],
        ),
        body: IndexedStack(
          index: safeIndex,
          children: isOwner ? ownerTabs : renterTabs,
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: safeIndex,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: isOwner ? UsrexoColors.orangeDeep : UsrexoColors.navy,
          unselectedItemColor: Colors.black45,
          onTap: (i) => ref.read(selectedTabProvider.notifier).state = i,
          items: items,
        ),
      ),
    );
  }
}
