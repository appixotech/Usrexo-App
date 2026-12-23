import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/storage/token_storage.dart';

class AuthRepository {
  final Dio _dio;
  final TokenStorage _storage;
  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);

  AuthRepository(this._dio, this._storage);

  Future<Map<String, dynamic>> requestOtp(String phone) async {
    final res = await _dio.post('/auth/otp/request', data: {'phone': phone});
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> verifyOtp(String phone, String code) async {
    final res = await _dio.post('/auth/otp/verify', data: {'phone': phone, 'code': code});
    final data = Map<String, dynamic>.from(res.data);
    await _storage.saveToken(data['accessToken'] as String);
    await syncFcmToken();
    return data;
  }

  Future<Map<String, dynamic>?> signInWithGoogle() async {
    final account = await _googleSignIn.signIn();
    if (account == null) return null; // User cancelled picker
    final auth = await account.authentication;

    // Preferred path: verify via Firebase Auth (also powers FCM push notifications)
    if (FirebaseService.isInitialized) {
      final credential = fb.GoogleAuthProvider.credential(
        accessToken: auth.accessToken,
        idToken: auth.idToken,
      );
      final fbCred = await fb.FirebaseAuth.instance.signInWithCredential(credential);
      final fbIdToken = await fbCred.user?.getIdToken();
      if (fbIdToken == null || fbIdToken.isEmpty) {
        throw Exception('Firebase did not return an ID token.');
      }
      final fcmToken = await FirebaseService.getFcmToken();
      final res = await _dio.post('/auth/firebase', data: {
        'idToken': fbIdToken,
        if (account.displayName != null && account.displayName!.isNotEmpty) 'name': account.displayName,
        if (fcmToken != null && fcmToken.isNotEmpty) 'fcmToken': fcmToken,
      });
      final data = Map<String, dynamic>.from(res.data);
      await _storage.saveToken(data['accessToken'] as String);
      return data;
    }

    // Fallback path: direct Google ID token verification on backend
    final idToken = auth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw Exception('Google did not return an ID token. Check Firebase or Google OAuth setup.');
    }
    final res = await _dio.post('/auth/google', data: {'idToken': idToken});
    final data = Map<String, dynamic>.from(res.data);
    await _storage.saveToken(data['accessToken'] as String);
    return data;
  }

  Future<Map<String, dynamic>?> signInWithApple() async {
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final identityToken = credential.identityToken;
      if (identityToken == null || identityToken.isEmpty) {
        throw Exception('Apple did not return an identity token.');
      }
      final fullName = [credential.givenName, credential.familyName]
          .where((p) => p != null && p.trim().isNotEmpty)
          .join(' ')
          .trim();

      // Preferred path: verify via Firebase Auth
      if (FirebaseService.isInitialized) {
        final oauthCred = fb.OAuthProvider('apple.com').credential(
          idToken: identityToken,
          accessToken: credential.authorizationCode,
        );
        final fbCred = await fb.FirebaseAuth.instance.signInWithCredential(oauthCred);
        final fbIdToken = await fbCred.user?.getIdToken();
        if (fbIdToken == null || fbIdToken.isEmpty) {
          throw Exception('Firebase did not return an ID token.');
        }
        final fcmToken = await FirebaseService.getFcmToken();
        final res = await _dio.post('/auth/firebase', data: {
          'idToken': fbIdToken,
          if (fullName.isNotEmpty) 'name': fullName,
          if (fcmToken != null && fcmToken.isNotEmpty) 'fcmToken': fcmToken,
        });
        final data = Map<String, dynamic>.from(res.data);
        await _storage.saveToken(data['accessToken'] as String);
        return data;
      }

      // Fallback path: direct Apple JWKS verification on backend
      final res = await _dio.post('/auth/apple', data: {
        'identityToken': identityToken,
        if (fullName.isNotEmpty) 'name': fullName,
      });
      final data = Map<String, dynamic>.from(res.data);
      await _storage.saveToken(data['accessToken'] as String);
      return data;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }

  Future<void> syncFcmToken() => FirebaseService.registerTokenWithBackend(_dio);

  Future<Map<String, dynamic>> fetchMe() async {
    final res = await _dio.get('/me');
    return Map<String, dynamic>.from(res.data);
  }

  Future<Map<String, dynamic>> updateProfile({
    required String name,
    String? email,
    String? phone,
    required String location,
    required bool isOwnerEnabled,
  }) async {
    final res = await _dio.patch('/me', data: {
      'name': name,
      if (email != null && email.isNotEmpty) 'email': email,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      'location': location,
      'isOwnerEnabled': isOwnerEnabled,
    });
    return Map<String, dynamic>.from(res.data);
  }

  Future<bool> hasToken() async {
    final t = await _storage.readToken();
    return t != null && t.isNotEmpty;
  }

  Future<void> logout() async {
    await FirebaseService.removeTokenFromBackend(_dio);
    try {
      if (FirebaseService.isInitialized) {
        await fb.FirebaseAuth.instance.signOut();
      }
      await _googleSignIn.signOut();
    } catch (_) {}
    await _storage.clearToken();
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(dioProvider), ref.watch(tokenStorageProvider)),
);
