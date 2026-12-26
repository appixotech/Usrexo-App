import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/data_sync.dart';
import '../../core/services/firebase_service.dart';
import '../../core/storage/token_storage.dart';
import '../../core/theme/usrexo_theme.dart';
import '../auth/providers/auth_provider.dart';
import '../bookings/presentation/bookings_list_screen.dart';
import '../chat/presentation/chat_screens.dart';
import '../home/presentation/home_screen.dart';
import '../notifications/presentation/notifications_screen.dart';
import '../owner/presentation/owner_dashboard_screen.dart';
import '../owner/presentation/owner_listings_screen.dart';
import '../owner/providers/owner_provider.dart';
import '../profile/presentation/profile_screens.dart';
import '../search/presentation/search_screen.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  AppLifecycleListener? _lifecycleListener;
  Timer? _autoRefreshTimer;
  StreamSubscription<RemoteMessage>? _fcmSub;
  StreamSubscription<RemoteMessage>? _fcmTapSub;
  bool _isForeground = true;

  void _handleNotificationTap(RemoteMessage msg) {
    if (!mounted) return;
    if (kDebugMode) {
      debugPrint('[PushTap] data=${msg.data} title=${msg.notification?.title}');
    }
    final type = msg.data['type']?.toString();
    if (type == 'CHAT') {
      ref.invalidate(conversationsProvider);
    } else {
      DataSync.refreshAfterBookingChange(ref, msg.data['bookingId']?.toString());
    }
    ref.invalidate(notificationsProvider);

    final target = FirebaseService.resolveDeepLink(
      msg.data,
      notificationTitle: msg.notification?.title,
    );
    if (target.switchToOwner) {
      ref.read(appModeProvider.notifier).state = AppMode.owner;
    }
    if (target.tabIndex != null) {
      ref.read(selectedTabProvider.notifier).state = target.tabIndex!;
      DataSync.refreshForTab(
        ref,
        target.switchToOwner ? AppMode.owner : ref.read(appModeProvider),
        target.tabIndex!,
      );
      return;
    }
    if (target.route != null && target.route!.isNotEmpty) {
      context.push(target.route!, extra: target.extra);
    }
  }

  @override
  void initState() {
    super.initState();

    // Auto-refresh active screen whenever the user returns from background / Razorpay / camera
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        _isForeground = true;
        if (!mounted) return;
        DataSync.refreshForTab(ref, ref.read(appModeProvider), ref.read(selectedTabProvider));
        ref.invalidate(ownerBookingsProvider);
        ref.invalidate(conversationsProvider);
        ref.invalidate(notificationsProvider);
      },
      onPause: () => _isForeground = false,
      onInactive: () => _isForeground = false,
    );

    // Silent foreground auto-refresh every 20s for live status tabs & badges
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || !_isForeground) return;
      final mode = ref.read(appModeProvider);
      final tab = ref.read(selectedTabProvider);
      if (tab == 2 || tab == 3 || (mode == AppMode.owner && tab == 0)) {
        DataSync.refreshForTab(ref, mode, tab);
      }
      ref.invalidate(ownerBookingsProvider);
      ref.invalidate(conversationsProvider);
      ref.invalidate(notificationsProvider);
    });

    // Immediately sync UI & badges whenever a live FCM push notification arrives in foreground
    if (FirebaseService.isInitialized) {
      _fcmSub = FirebaseMessaging.onMessage.listen((msg) {
        if (!mounted) return;
        final type = msg.data['type']?.toString();
        if (type == 'CHAT') {
          ref.invalidate(conversationsProvider);
        } else {
          DataSync.refreshAfterBookingChange(ref, msg.data['bookingId']?.toString());
        }
        ref.invalidate(notificationsProvider);
      });

      // Handle tapping a push notification while app is in background
      _fcmTapSub = FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      // Handle tapping a push notification that launched the app from terminated state
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final initialMsg = await FirebaseService.takeInitialMessage(ref.read(tokenStorageProvider));
        if (initialMsg != null && mounted) {
          _handleNotificationTap(initialMsg);
        }
      });
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _lifecycleListener?.dispose();
    _fcmSub?.cancel();
    _fcmTapSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(appModeProvider);
    final tab = ref.watch(selectedTabProvider);
    final isOwner = mode == AppMode.owner;

    final myId = ref.watch(authProvider).user?['id']?.toString() ?? '';
    final pendingOwnerCount = (ref.watch(ownerBookingsProvider).valueOrNull ?? [])
        .where((b) => (b as Map)['status'] == 'PENDING')
        .length;
    final unreadChatCount = (ref.watch(conversationsProvider).valueOrNull ?? []).fold<int>(0, (sum, raw) {
      final c = raw as Map;
      final count = c['unreadCount'];
      if (count is num) return sum + count.toInt();
      final msgs = (c['messages'] as List?) ?? const [];
      if (msgs.isNotEmpty) {
        final last = msgs.first as Map;
        if (last['senderId']?.toString() != myId && last['read'] != true) return sum + 1;
      }
      return sum;
    });

    Widget countBadge(int count, IconData icon) => Badge(
          isLabelVisible: count > 0,
          backgroundColor: UsrexoColors.orange,
          label: Text(
            count > 99 ? '99+' : '$count',
            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
          ),
          child: Icon(icon),
        );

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
      ChatListScreen(),
      ProfileScreen(),
    ];

    final items = isOwner
        ? [
            const BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
            const BottomNavigationBarItem(icon: Icon(Icons.inventory_2_rounded), label: 'My Items'),
            BottomNavigationBarItem(
              icon: countBadge(pendingOwnerCount, Icons.inbox_rounded),
              label: 'Requests',
            ),
            BottomNavigationBarItem(
              icon: countBadge(unreadChatCount, Icons.chat_bubble_rounded),
              label: 'Inbox',
            ),
            const BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
          ]
        : [
            const BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
            const BottomNavigationBarItem(icon: Icon(Icons.search_rounded), label: 'Search'),
            const BottomNavigationBarItem(icon: Icon(Icons.calendar_today_rounded), label: 'Bookings'),
            BottomNavigationBarItem(
              icon: countBadge(unreadChatCount, Icons.chat_bubble_rounded),
              label: 'Chat',
            ),
            const BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
          ];

    final safeIndex = tab.clamp(0, 4);
    final canExitApp = !isOwner && safeIndex == 0;

    final unreadNotifications = (ref.watch(notificationsProvider).valueOrNull ?? [])
        .where((n) => (n as Map)['read'] != true)
        .length;

    return PopScope(
      canPop: canExitApp,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (safeIndex != 0) {
          ref.read(selectedTabProvider.notifier).state = 0;
          DataSync.refreshForTab(ref, mode, 0);
        } else if (isOwner) {
          ref.read(appModeProvider.notifier).state = AppMode.renter;
          ref.read(selectedTabProvider.notifier).state = 0;
          DataSync.refreshForTab(ref, AppMode.renter, 0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Image.asset('assets/images/usrexo-logo.png', height: 25),
          actions: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () {
                ref.invalidate(notificationsProvider);
                context.push('/notifications');
              },
              icon: Badge(
                isLabelVisible: unreadNotifications > 0,
                backgroundColor: UsrexoColors.orange,
                label: Text(
                  unreadNotifications > 99 ? '99+' : '$unreadNotifications',
                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800),
                ),
                child: Icon(
                  unreadNotifications > 0
                      ? Icons.notifications_rounded
                      : Icons.notifications_none_rounded,
                ),
              ),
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
                  final nextMode = isOwner ? AppMode.renter : AppMode.owner;
                  ref.read(appModeProvider.notifier).state = nextMode;
                  ref.read(selectedTabProvider.notifier).state = 0;
                  DataSync.refreshForTab(ref, nextMode, 0);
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
          onTap: (i) {
            ref.read(selectedTabProvider.notifier).state = i;
            DataSync.refreshForTab(ref, mode, i);
          },
          items: items,
        ),
      ),
    );
  }
}
