import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/auth_repository.dart';

enum AppMode { renter, owner }

class AuthSessionState {
  final bool initialized;
  final bool authenticated;
  final bool isNewUser;
  final Map<String, dynamic>? user;

  const AuthSessionState({
    this.initialized = false,
    this.authenticated = false,
    this.isNewUser = false,
    this.user,
  });

  bool get needsProfileSetup {
    if (!authenticated || !isNewUser) return false;
    final name = user?['name']?.toString().trim() ?? '';
    return name.isEmpty || name == 'Usrexo Member';
  }

  AuthSessionState copyWith({
    bool? initialized,
    bool? authenticated,
    bool? isNewUser,
    Map<String, dynamic>? user,
  }) {
    return AuthSessionState(
      initialized: initialized ?? this.initialized,
      authenticated: authenticated ?? this.authenticated,
      isNewUser: isNewUser ?? this.isNewUser,
      user: user ?? this.user,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthSessionState> {
  final AuthRepository _repo;
  final Ref _ref;

  AuthNotifier(this._repo, this._ref) : super(const AuthSessionState()) {
    bootstrap();
  }

  void _resetNavigationState() {
    _ref.read(appModeProvider.notifier).state = AppMode.renter;
    _ref.read(selectedTabProvider.notifier).state = 0;
  }

  Future<void> bootstrap() async {
    bool hasTok = false;
    try {
      hasTok = await _repo.hasToken();
    } catch (_) {
      hasTok = false;
    }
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
      _resetNavigationState();
      state = const AuthSessionState(initialized: true, authenticated: false);
    }
  }

  void setUserSession(Map<String, dynamic> user, {bool isNewUser = false}) {
    _resetNavigationState();
    state = AuthSessionState(
      initialized: true,
      authenticated: true,
      isNewUser: isNewUser,
      user: user,
    );
  }

  void completeProfileSetup() {
    state = state.copyWith(isNewUser: false);
  }

  Future<void> refreshUser() async {
    try {
      final user = await _repo.fetchMe();
      state = state.copyWith(user: user, authenticated: true);
    } catch (_) {}
  }

  Future<void> logout() async {
    await _repo.logout();
    _resetNavigationState();
    state = const AuthSessionState(initialized: true, authenticated: false);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthSessionState>(
  (ref) => AuthNotifier(ref.watch(authRepositoryProvider), ref),
);

/// Bridges Riverpod auth state to GoRouter.refreshListenable without recreating the router.
class AuthRefreshListenable extends ChangeNotifier {
  AuthRefreshListenable(Ref ref) {
    ref.listen<AuthSessionState>(authProvider, (_, __) => notifyListeners());
  }
}

final authRefreshListenableProvider = Provider<AuthRefreshListenable>(
  (ref) => AuthRefreshListenable(ref),
);

/// Controls unified account mode switch: Renter ↔ Owner
final appModeProvider = StateProvider<AppMode>((ref) => AppMode.renter);
final selectedTabProvider = StateProvider<int>((ref) => 0);
final activeLocationProvider = StateProvider<String>((ref) => 'Noida Sector 62');
