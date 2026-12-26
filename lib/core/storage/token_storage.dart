import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  static const _tokenKey = 'usrexo_app_token';
  static const _lastFcmMsgKey = 'usrexo_last_initial_fcm_id';

  // resetOnError recovers cleanly when Android Auto Backup or OEM Keystore
  // resets the encryption key (common on MIUI/Xiaomi and after reinstalls).
  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
      resetOnError: true,
    ),
  );

  Future<String?> readToken() async {
    try {
      return await _storage.read(key: _tokenKey);
    } catch (_) {
      try {
        await _storage.deleteAll();
      } catch (_) {}
      return null;
    }
  }

  Future<void> saveToken(String token) async {
    try {
      await _storage.write(key: _tokenKey, value: token);
    } catch (_) {
      try {
        await _storage.deleteAll();
        await _storage.write(key: _tokenKey, value: token);
      } catch (_) {}
    }
  }

  Future<void> clearToken() async {
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }

  Future<String?> readLastInitialFcmId() async {
    try {
      return await _storage.read(key: _lastFcmMsgKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLastInitialFcmId(String messageId) async {
    try {
      await _storage.write(key: _lastFcmMsgKey, value: messageId);
    } catch (_) {}
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());
