import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/auth_repository.dart';

enum AppMode { renter, owner }

class AuthSessionState {
  final bool initialized;
  final bool authenticated;
  final Map<String, dynamic>? user;

  const AuthSessionState({
    this.initialized = false,
    this.authenticated = false,
    this.user,
  });

  AuthSessionState copyWith({bool? initialized, bool? authenticated, Map<String, dynamic>? user}) {
    return AuthSessionState(
      initialized: initialized ?? this.initialized,
      authenticated: authenticated ?? this.authenticated,
      user: user ?? this.user,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthSessionState> {
  final AuthRepository _repo;

  AuthNotifier(this._repo) : super(const AuthSessionState()) {
    bootstrap();
  }

  Future<void> bootstrap() async {
    final hasTok = await _repo.hasToken();
    if (!hasTok) {
      state = const AuthSessionState(initialized: true, authenticated: false);
      return;
    }
    try {
      final user = await _repo.fetchMe();
      state = AuthSessionState(initialized: true, authenticated: true, user: user);
      await _repo.syncFcmToken();
    } catch (_) {
      await _repo.logout();
      state = const AuthSessionState(initialized: true, authenticated: false);
    }
  }

  void setUserSession(Map<String, dynamic> user) {
    state = AuthSessionState(initialized: true, authenticated: true, user: user);
  }

  Future<void> refreshUser() async {
    try {
      final user = await _repo.fetchMe();
      state = state.copyWith(user: user, authenticated: true);
    } catch (_) {}
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AuthSessionState(initialized: true, authenticated: false);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthSessionState>(
  (ref) => AuthNotifier(ref.watch(authRepositoryProvider)),
);

/// Controls unified account mode switch: Renter ↔ Owner
final appModeProvider = StateProvider<AppMode>((ref) => AppMode.renter);
final selectedTabProvider = StateProvider<int>((ref) => 0);
final activeLocationProvider = StateProvider<String>((ref) => 'Noida Sector 62');
