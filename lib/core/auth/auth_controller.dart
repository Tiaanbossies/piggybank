import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../features/detection/native/notification_listener_channel.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_error.dart';
import 'auth_api.dart';
import 'auth_state.dart';
import 'biometric_preference.dart';
import 'onboarding_store.dart';
import 'secure_storage.dart';
import 'user.dart';

class AuthController extends StateNotifier<AuthState> {
  AuthController({
    required this._authApi,
    required this._secureStorage,
    required this._localAuth,
    required this._onboardingStore,
    bool Function()? biometricPreferred,
    this._bindNotificationOwner,
  })  : _biometricPreferred = biometricPreferred ?? _biometricOnByDefault,
        super(AuthState.initial) {
    restoreSession();
  }

  static bool _biometricOnByDefault() => true;

  final AuthApi _authApi;
  final SecureStorage _secureStorage;
  final LocalAuthentication _localAuth;
  final OnboardingStore _onboardingStore;

  /// Whether the user has biometric unlock switched on (Security screen).
  final bool Function() _biometricPreferred;

  /// Binds the native notification queue to the signed-in user (F-02). Null in tests.
  final Future<void> Function(String? userId)? _bindNotificationOwner;

  /// Binds the phone's notification queue to [userId], or unbinds it with null.
  /// Errors are swallowed: with no native queue (tests, iOS) there is nothing to
  /// bind. A failed sign-out wipe still cannot leak data across users, because
  /// the next sign-in binds its own owner, and any change of owner wipes.
  void _bindOwner(String? userId) {
    final bind = _bindNotificationOwner;
    if (bind == null) return;
    // Dispatched, not awaited: platform-channel calls are handled in order, so the
    // owner is set before any later flush, and sign-in state is never held back for it.
    unawaited(bind(userId).catchError((_) {}));
  }

  Future<TokenPair?>? _rotationInFlight;

  /// Swaps [refreshToken] for a new pair and stores the new token. Callers that
  /// overlap share one request: each token works once, and the server revokes
  /// the whole session if it sees the same one twice.
  Future<TokenPair?> _rotateRefreshToken(String refreshToken) {
    Future<TokenPair?> rotate() async {
      final pair = await _authApi.refresh(refreshToken);
      if (pair != null) await _secureStorage.writeRefreshToken(pair.refreshToken);
      return pair;
    }

    return _rotationInFlight ??= rotate().whenComplete(() => _rotationInFlight = null);
  }

  /// Called once at app startup: if a refresh token is already stored,
  /// silently re-authenticate and require an app-lock unlock before the UI
  /// unblurs. Otherwise the user lands on the login screen.
  Future<void> restoreSession() async {
    final refreshToken = await _secureStorage.readRefreshToken();
    if (refreshToken == null) {
      _bindOwner(null);
      state = AuthState.unauthenticated(
        biometricLoginAvailable: await _secureStorage.readBiometricRefreshToken() != null,
      );
      return;
    }
    final TokenPair? pair;
    try {
      pair = await _rotateRefreshToken(refreshToken);
    } on ApiError {
      // No signal: keep the stored token so the next open restores the session.
      state = AuthState.unauthenticated();
      return;
    }
    if (pair == null) {
      await _secureStorage.clearRefreshToken();
      _bindOwner(null);
      state = AuthState.unauthenticated();
      return;
    }
    final user = await _authApi.me(pair.accessToken);
    final consentsRequired = await _checkConsentsRequired(pair.accessToken);
    _bindOwner(user.id);
    state = AuthState(
      status: AuthStatus.authenticated,
      accessToken: pair.accessToken,
      user: user,
      locked: await _lockRequired(user),
      consentsRequired: consentsRequired,
      onboardingRequired: _onboardingStore.isPending(user.id),
    );
  }

  Future<void> login({required String email, required String password}) async {
    var pair = await _authApi.login(email: email, password: password);
    // A password login starts a new session: any kept one is retired. Revoking
    // it makes the server reject every access token issued so far, including the
    // one just received, so swap the new refresh token for a working pair.
    if (await forgetBiometricLogin()) {
      pair = await _authApi.refresh(pair.refreshToken) ?? pair;
    }
    await _secureStorage.writeRefreshToken(pair.refreshToken);
    final user = await _authApi.me(pair.accessToken);
    final consentsRequired = await _checkConsentsRequired(pair.accessToken);
    _bindOwner(user.id);
    state = AuthState(
      status: AuthStatus.authenticated,
      accessToken: pair.accessToken,
      user: user,
      locked: false,
      consentsRequired: consentsRequired,
      onboardingRequired: _onboardingStore.isPending(user.id),
    );
  }

  /// Unlike [login], this is the only path that ever creates a pending
  /// onboarding flag — a brand-new account has, by definition, an unfinished
  /// tour the moment it's created (see [OnboardingStore]).
  Future<void> register({required String email, required String password, String? fullName}) async {
    final pair = await _authApi.register(email: email, password: password, fullName: fullName);
    await _secureStorage.writeRefreshToken(pair.refreshToken);
    final user = await _authApi.me(pair.accessToken);
    final consentsRequired = await _checkConsentsRequired(pair.accessToken);
    _bindOwner(user.id);
    await _onboardingStore.markPending(user.id);
    state = AuthState(
      status: AuthStatus.authenticated,
      accessToken: pair.accessToken,
      user: user,
      locked: false,
      consentsRequired: consentsRequired,
      onboardingRequired: true,
    );
  }

  /// Diffs `/consents/required` against `/consents/` to decide whether the
  /// `/consent` gate should show. Fails open (returns `false`) on a
  /// transient failure rather than blocking login entirely — the server
  /// still enforces consents on every gated call regardless, and
  /// [ApiClient]'s `onConsentsRequired` fallback catches it if the app
  /// proceeds without knowing.
  Future<bool> _checkConsentsRequired(String accessToken) async {
    try {
      final required = await _authApi.requiredConsents(accessToken);
      final accepted = await _authApi.acceptedConsents(accessToken);
      final acceptedPairs = accepted.map((c) => (c.documentType, c.documentVersion)).toSet();
      return required.any((doc) => !acceptedPairs.contains((doc.documentType, doc.documentVersion)));
    } catch (_) {
      return false;
    }
  }

  /// Re-runs the consents check and updates state — called after the
  /// consent screen submits its acceptances. The router's redirect listener
  /// clears the `/consent` gate automatically once this resolves to `false`.
  Future<void> refreshConsentStatus() async {
    final token = state.accessToken;
    if (token == null) return;
    final consentsRequired = await _checkConsentsRequired(token);
    state = state.copyWith(consentsRequired: consentsRequired);
  }

  /// Clears the onboarding gate — called by the tour screen on both "Get
  /// Started" and "Skip." Guarded on [AuthState.user] being non-null the same
  /// way [refreshConsentStatus] guards on [AuthState.accessToken].
  Future<void> completeOnboarding() async {
    final id = state.user?.id;
    if (id == null) return;
    await _onboardingStore.clearPending(id);
    state = state.copyWith(onboardingRequired: false);
  }

  /// Passed into [ApiClient] as its `onConsentsRequired` fallback: fires
  /// when any gated call surfaces a 403 consents-required response, even if
  /// [_checkConsentsRequired] missed it at login (e.g. the fail-open path,
  /// or a consent version bumped mid-session).
  void markConsentsRequired() {
    if (state.isAuthenticated) state = state.copyWith(consentsRequired: true);
  }

  /// Signs out. With [keepBiometricLogin] (Settings → Log out, biometrics
  /// on, a device that can check them) the session isn't revoked: it moves
  /// to the biometric slot so the login screen can offer "Log in with
  /// fingerprint" (QA A5). Otherwise, and always from the lock screen and
  /// account deletion, it's revoked server-side and nothing is kept.
  Future<void> logout({bool keepBiometricLogin = false}) async {
    // Unbind first, so the phone's queue is wiped even if the server call below fails.
    _bindOwner(null);
    final refreshToken = await _secureStorage.readRefreshToken();
    if (keepBiometricLogin && refreshToken != null && await _canCheckBiometrics()) {
      await _secureStorage.writeBiometricRefreshToken(refreshToken);
      await _secureStorage.clearRefreshToken();
      state = AuthState.unauthenticated(biometricLoginAvailable: true);
      return;
    }
    await _authApi.logout(refreshToken);
    await _secureStorage.clearRefreshToken();
    await forgetBiometricLogin();
    state = AuthState.unauthenticated();
  }

  /// "Log in with fingerprint": the device's biometric check, then the kept
  /// session is refreshed like a cold start, minus the lock (the check just
  /// happened). Returns false if the check fails or is cancelled; a kept
  /// session the server no longer accepts is dropped and the button goes.
  Future<bool> loginWithBiometrics() async {
    final kept = await _secureStorage.readBiometricRefreshToken();
    if (kept == null) {
      state = AuthState.unauthenticated();
      return false;
    }
    final ok = await _authenticateDevice('Log in to Piggybank');
    if (!ok) return false;
    final pair = await _authApi.refresh(kept);
    await _secureStorage.clearBiometricRefreshToken();
    if (pair == null) {
      _bindOwner(null);
      state = AuthState.unauthenticated();
      return false;
    }
    await _secureStorage.writeRefreshToken(pair.refreshToken);
    final user = await _authApi.me(pair.accessToken);
    final consentsRequired = await _checkConsentsRequired(pair.accessToken);
    _bindOwner(user.id);
    state = AuthState(
      status: AuthStatus.authenticated,
      accessToken: pair.accessToken,
      user: user,
      locked: false,
      consentsRequired: consentsRequired,
      onboardingRequired: _onboardingStore.isPending(user.id),
    );
    return true;
  }

  /// Revokes and drops a kept biometric session: on a password login, when
  /// biometrics are switched off, and on a full log out. Returns whether there
  /// was one; if so, access tokens issued before this call may stop working.
  Future<bool> forgetBiometricLogin() async {
    final kept = await _secureStorage.readBiometricRefreshToken();
    if (kept == null) return false;
    await _secureStorage.clearBiometricRefreshToken();
    try {
      await _authApi.logout(kept);
    } catch (_) {
      // Best effort: it expires on its own.
    }
    if (!state.isAuthenticated && state.biometricLoginAvailable) state = AuthState.unauthenticated();
    return true;
  }

  /// Whether at least one biometric (fingerprint or face) is enrolled. Sensor
  /// hardware alone is not enough: [canCheckBiometrics] is true for a
  /// fingerprint sensor with nothing enrolled, the case that trapped users
  /// behind the lock screen.
  Future<bool> hasEnrolledBiometrics() async {
    try {
      return (await _localAuth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _canCheckBiometrics() async {
    try {
      return await _localAuth.canCheckBiometrics || await _localAuth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _authenticateDevice(String reason) async {
    try {
      if (!await _canCheckBiometrics()) return false;
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }

  /// Passed into [ApiClient] as its refresh callback — same rotation flow as
  /// [restoreSession], but returns success/failure instead of throwing, and
  /// only clears session on unrecoverable failure (matches
  /// `client.ts`'s `_silentRefresh`).
  Future<bool> refreshAccessToken() async {
    final refreshToken = await _secureStorage.readRefreshToken();
    if (refreshToken == null) return false;
    final pair = await _rotateRefreshToken(refreshToken);
    if (pair == null) {
      await handleSessionExpired();
      return false;
    }
    state = state.copyWith(accessToken: pair.accessToken);
    return true;
  }

  /// Re-fetches `/auth/me` and replaces [AuthState.user] — used after an
  /// action that changes server-side user state the client needs to see
  /// immediately (e.g. Security screen's set/remove PIN, which flips
  /// `User.hasPin`). No-op when not authenticated.
  Future<void> refreshUser() async {
    final token = state.accessToken;
    if (token == null) return;
    final user = await _authApi.me(token);
    state = state.copyWith(user: user);
  }

  Future<void> handleSessionExpired() async {
    _bindOwner(null);
    await _secureStorage.clearRefreshToken();
    state = AuthState.unauthenticated();
  }

  /// No-hardware is deliberately NOT an auto-unlock path (regression fix,
  /// blueprint Step 5a) — a device with no biometric/device-credential
  /// capability must fall back to PIN entry (see [unlockWithPin]), never be
  /// silently unlocked.
  Future<bool> unlockWithBiometrics() async {
    try {
      // Hardware with nothing enrolled cannot unlock: skip the prompt and let the caller show PIN entry.
      if (!await hasEnrolledBiometrics()) return false;
      final ok = await _localAuth.authenticate(
        localizedReason: 'Open Piggybank',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
      if (ok) state = state.copyWith(locked: false);
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// Verifies [pin] via [verifyPin] (typically `SecurityApi.verifyPin`,
  /// passed in rather than imported directly to avoid a circular import
  /// between core auth and the settings feature layer) and clears the lock
  /// flag on success. Returns `false` on a wrong PIN (401) without mutating
  /// state, matching [unlockWithBiometrics]'s failure contract.
  Future<bool> unlockWithPin(String pin, {required Future<void> Function(String pin) verifyPin}) async {
    try {
      await verifyPin(pin);
      state = state.copyWith(locked: false);
      return true;
    } on ApiError {
      return false;
    }
  }

  /// Locks the app after the background timer, but only when there is a
  /// working unlock method (see [_lockRequired]); otherwise it stays open.
  Future<void> lockApp() async {
    if (!state.isAuthenticated) return;
    if (!await _lockRequired(state.user)) return;
    state = state.copyWith(locked: true);
  }

  /// Whether a lock on this session has a way out: a PIN, or biometrics the
  /// user switched on and that are enrolled on this device. With neither, the
  /// lock screen could only offer "Log out", so the app opens unlocked.
  Future<bool> _lockRequired(User? user) async {
    if (user?.hasPin ?? false) return true;
    return _biometricPreferred() && await hasEnrolledBiometrics();
  }
}

final secureStorageProvider = Provider<SecureStorage>((ref) => SecureStorage());
final authApiProvider = Provider<AuthApi>((ref) => AuthApi());
final localAuthProvider = Provider<LocalAuthentication>((ref) => LocalAuthentication());

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(
    authApi: ref.read(authApiProvider),
    secureStorage: ref.read(secureStorageProvider),
    localAuth: ref.read(localAuthProvider),
    onboardingStore: ref.read(onboardingStoreProvider),
    biometricPreferred: () => ref.read(biometricPreferenceProvider),
    bindNotificationOwner: NotificationListenerChannel().setQueueOwner,
  );
});

/// Whether the login screen offers "Log in with fingerprint" (QA A5). False
/// when there's no auth state to read (a login screen pumped on its own).
final biometricLoginAvailableProvider = Provider<bool>((ref) {
  try {
    return ref.watch(authControllerProvider.select((s) => s.biometricLoginAvailable));
  } on Object {
    return false;
  }
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final controller = ref.read(authControllerProvider.notifier);
  return ApiClient(
    baseUrl: ApiConfig.baseUrl,
    getAccessToken: () => ref.read(authControllerProvider).accessToken,
    refreshAccessToken: controller.refreshAccessToken,
    onSessionExpired: controller.handleSessionExpired,
    onConsentsRequired: controller.markConsentsRequired,
  );
});
