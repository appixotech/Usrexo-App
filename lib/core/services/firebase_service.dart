import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../storage/token_storage.dart';

/// Parsed navigation target for tapping an FCM push notification.
class NotificationDeepLink {
  final String? route;
  final Map<String, dynamic>? extra;
  final bool switchToOwner;
  final int? tabIndex;

  const NotificationDeepLink({
    this.route,
    this.extra,
    this.switchToOwner = false,
    this.tabIndex,
  });
}

/// Manages optional Firebase initialization and FCM push notification tokens.
/// Safe to run before `GoogleService-Info.plist` / `google-services.json` are added.
class FirebaseService {
  static bool isInitialized = false;
  static bool _initialMessageHandled = false;
  static String? _cachedToken;
  static bool _refreshListenerBound = false;
  static Future<String?>? _inFlightToken;

  /// Returns the cold-start notification ONLY once per messageId so Flutter
  /// Hot Restart or stale Android Activity intents never reopen an old screen.
  static Future<RemoteMessage?> takeInitialMessage(TokenStorage storage) async {
    if (!isInitialized || _initialMessageHandled) return null;
    _initialMessageHandled = true;
    try {
      final msg = await FirebaseMessaging.instance.getInitialMessage();
      if (msg == null) return null;
      final msgId = msg.messageId?.trim() ?? '';
      if (msgId.isEmpty) return null;
      final lastHandledId = await storage.readLastInitialFcmId();
      if (lastHandledId == msgId) {
        if (kDebugMode) {
          debugPrint('[FirebaseService] Skipping already-handled initial notification ($msgId)');
        }
        return null;
      }
      await storage.saveLastInitialFcmId(msgId);
      return msg;
    } catch (_) {
      return null;
    }
  }

  /// Maps backend FCM `data` payloads cleanly to GoRouter paths or shell tabs.
  static NotificationDeepLink resolveDeepLink(
    Map<String, dynamic> data, {
    String? notificationTitle,
  }) {
    final screen = data['screen']?.toString().trim() ?? '';
    final type = data['type']?.toString().trim().toUpperCase() ?? '';
    final bookingId = data['bookingId']?.toString().trim() ?? '';
    final conversationId = data['conversationId']?.toString().trim() ?? '';
    final productId = data['productId']?.toString().trim() ?? '';

    if (screen == 'earnings') {
      return const NotificationDeepLink(route: '/owner/earnings');
    }
    if (screen == 'my_items') {
      return const NotificationDeepLink(switchToOwner: true, tabIndex: 1);
    }
    if (screen == 'support') {
      return const NotificationDeepLink(route: '/profile/support');
    }
    if (conversationId.isNotEmpty) {
      return NotificationDeepLink(
        route: '/chat/$conversationId',
        extra: {
          if (notificationTitle != null && notificationTitle.trim().isNotEmpty)
            'product': notificationTitle.trim(),
        },
      );
    }
    if (bookingId.isNotEmpty) {
      return NotificationDeepLink(route: '/bookings/$bookingId');
    }
    if (productId.isNotEmpty) {
      return NotificationDeepLink(route: '/products/$productId');
    }
    if (type == 'CHAT') {
      return const NotificationDeepLink(tabIndex: 3);
    }
    if (type == 'SYSTEM') {
      return const NotificationDeepLink(route: '/profile/support');
    }
    return const NotificationDeepLink(route: '/notifications');
  }

  static Future<void> init() async {
    if (isInitialized) return;
    try {
      await Firebase.initializeApp();
      isInitialized = true;
      debugPrint('[FirebaseService] Initialized (Auth + FCM ready)');
    } catch (e) {
      isInitialized = false;
      debugPrint('[FirebaseService] Not configured yet ($e). Running without Firebase.');
    }
  }

  static Future<String?> getFcmToken() {
    if (!isInitialized) return Future.value(null);
    return _inFlightToken ??= _fetchFcmTokenInternal().whenComplete(() {
      _inFlightToken = null;
    });
  }

  static Future<String?> _fetchFcmTokenInternal() async {
    final messaging = FirebaseMessaging.instance;
    try {
      await messaging.requestPermission(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('[FirebaseService] Permission request warning: $e');
    }

    // Retry briefly for transient Android SERVICE_NOT_AVAILABLE responses (common on MIUI/Xiaomi)
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        final token = await messaging.getToken();
        if (token != null && token.isNotEmpty) {
          _cachedToken = token;
          debugPrint('[FirebaseService] FCM token acquired (attempt $attempt)');
          if (kDebugMode) {
            debugPrint('[FirebaseService] FCM Token: $token');
          }
          return token;
        }
      } catch (e) {
        final msg = e.toString();
        debugPrint('[FirebaseService] Could not fetch FCM token (attempt $attempt/2): $msg');
        if (msg.contains('SERVICE_NOT_AVAILABLE')) {
          debugPrint(
            '[FirebaseService] Hint: SERVICE_NOT_AVAILABLE comes from Google Play Services on this device '
            '(check Private DNS/VPN/Wi-Fi, auto date & time, Play Services, or FCM API V1 in Google Cloud).',
          );
        }
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    }
    return null;
  }

  static Future<void> registerTokenWithBackend(Dio dio) async {
    if (!isInitialized) return;

    // Bind refresh listener FIRST so late token recovery after SERVICE_NOT_AVAILABLE still registers
    if (!_refreshListenerBound) {
      _refreshListenerBound = true;
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
        _cachedToken = newToken;
        if (kDebugMode) {
          debugPrint('[FirebaseService] Refreshed FCM Token: $newToken');
        }
        try {
          await dio.post('/me/fcm-token', data: {'token': newToken});
          debugPrint('[FirebaseService] Refreshed FCM token registered with backend');
        } catch (e) {
          debugPrint('[FirebaseService] Refreshed token register failed: $e');
        }
      });
    }

    final token = await getFcmToken();
    if (token != null && token.isNotEmpty) {
      try {
        await dio.post('/me/fcm-token', data: {'token': token});
        debugPrint('[FirebaseService] FCM token registered with backend');
      } catch (e) {
        debugPrint('[FirebaseService] Token register failed: $e');
      }
    }
  }

  static Future<void> removeTokenFromBackend(Dio dio) async {
    final token = _cachedToken;
    if (!isInitialized || token == null || token.isEmpty) return;
    try {
      await dio.delete('/me/fcm-token', data: {'token': token});
    } catch (_) {}
    _cachedToken = null;
  }
}
