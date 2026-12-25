import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Manages optional Firebase initialization and FCM push notification tokens.
/// Safe to run before `GoogleService-Info.plist` / `google-services.json` are added.
class FirebaseService {
  static bool isInitialized = false;
  static String? _cachedToken;
  static bool _refreshListenerBound = false;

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

  static Future<String?> getFcmToken() async {
    if (!isInitialized) return null;
    final messaging = FirebaseMessaging.instance;
    try {
      await messaging.requestPermission(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('[FirebaseService] Permission request warning: $e');
    }

    // Retry briefly for transient Android SERVICE_NOT_AVAILABLE responses (common on MIUI/Xiaomi)
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final token = await messaging.getToken();
        if (token != null && token.isNotEmpty) {
          _cachedToken = token;
          debugPrint('[FirebaseService] FCM token acquired (attempt $attempt)');
          return token;
        }
      } catch (e) {
        debugPrint('[FirebaseService] Could not fetch FCM token (attempt $attempt/3): $e');
        if (attempt < 3) {
          await Future<void>.delayed(Duration(milliseconds: 1500 * attempt));
        }
      }
    }
    return null;
  }

  static Future<void> registerTokenWithBackend(Dio dio) async {
    if (!isInitialized) return;
    final token = await getFcmToken();
    if (token != null && token.isNotEmpty) {
      try {
        await dio.post('/me/fcm-token', data: {'token': token});
        debugPrint('[FirebaseService] FCM token registered with backend');
      } catch (e) {
        debugPrint('[FirebaseService] Token register failed: $e');
      }
    }

    if (!_refreshListenerBound) {
      _refreshListenerBound = true;
      FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
        _cachedToken = newToken;
        try {
          await dio.post('/me/fcm-token', data: {'token': newToken});
        } catch (_) {}
      });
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
