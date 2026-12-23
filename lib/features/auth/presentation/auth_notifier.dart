import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../shared/providers/providers.dart';
import '../data/auth_api.dart';
import '../data/dto/login_request.dart';
import '../data/dto/register_request.dart';
import '../data/dto/email_activation_dto.dart';

enum AuthStatus { idle, loading, success, error, expired }

enum ActivationPhase { input, verifying, resending, verified, error }

final class PendingVerification {
  const PendingVerification({
    required this.email,
    required this.registrationId,
    required this.registrationToken,
    required this.registrationEndsAt,
    required this.challengeId,
    required this.expiresAt,
    required this.resendAt,
    this.verifyAt,
  });
  final String email, registrationId, registrationToken, challengeId;
  final DateTime registrationEndsAt, expiresAt, resendAt;
  final DateTime? verifyAt;

  PendingVerification limited({DateTime? resendAt, DateTime? verifyAt}) =>
      PendingVerification(
        email: email,
        registrationId: registrationId,
        registrationToken: registrationToken,
        registrationEndsAt: registrationEndsAt,
        challengeId: challengeId,
        expiresAt: expiresAt,
        resendAt: resendAt ?? this.resendAt,
        verifyAt: verifyAt ?? this.verifyAt,
      );
}

class AuthState {
  final AuthStatus status;
  final String? errorMessage, errorCode;
  final ApiFailureKind? failureKind;
  final bool deletingAccount;
  final PendingVerification? pending;
  final ActivationPhase phase;
  final String? emailHint, notice;
  final bool offerRecovery, editEmail;
  final DateTime? retryUntil;

  const AuthState({
    this.status = AuthStatus.idle,
    this.errorMessage,
    this.errorCode,
    this.failureKind,
    this.deletingAccount = false,
    this.pending,
    this.phase = ActivationPhase.input,
    this.emailHint,
    this.notice,
    this.offerRecovery = false,
    this.editEmail = false,
    this.retryUntil,
  });
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(
    this._api,
    this._storage, {
    DateTime Function()? now,
    String Function()? newRegistrationKey,
  }) : _newRegistrationKey = newRegistrationKey ?? _registrationKey,
       _now = now ?? DateTime.now,
       super(const AuthState());

  final AuthApi _api;
  final SecureStorage _storage;
  final DateTime Function() _now;
  final String Function() _newRegistrationKey;
  ({String email, String password, String displayName, String key})?
  _registerRetry;
  Timer? _registrationExpiry;
  Timer? _renewal;
  Timer? _expiration;
  int? _scheduledRevision;
  int _operation = 0;
  bool _locallySignedOut = false;
  bool _refreshing = false;
  SessionCredential? _deletingCredential;

  bool isDeletingCredential(SessionCredential credential) =>
      _deletingCredential == credential;

  /// Stop capture, polling, cached views and renewal before DELETE can revoke
  /// ordinary routes. The existing JWT is retained for explicit retries only.
  Future<SessionCredential?> beginAccountDeletion({
    bool Function()? isCurrent,
  }) async {
    final operation = ++_operation;
    _renewal?.cancel();
    _renewal = null;
    // A failed storage read must allow the next validity probe to rearm renewal.
    _scheduledRevision = null;
    // Fence refresh BEFORE reading. A credential CAS already queued in secure
    // storage drains before this read; a later refresh reply cannot enqueue one.
    final credential = await _storage.readCredential();
    if (!_current(operation) || _locallySignedOut || credential == null) {
      return null;
    }
    if (isCurrent?.call() == false) {
      // Preparation outlived its caller without starting server deletion.
      // Restore renewal for the unchanged live login session.
      final claims = _claims(credential.token);
      if (_deletingCredential == null && claims != null) {
        _scheduledRevision = null;
        _schedule(credential, claims.expiration);
      }
      return null;
    }
    _deletingCredential = credential;
    _expiration?.cancel();
    _scheduledRevision = null;
    final claims = _claims(credential.token);
    if (claims != null) {
      final remaining = claims.expiration.difference(_now());
      _expiration = Timer(
        remaining.isNegative ? Duration.zero : remaining,
        () => unawaited(_expire(credential)),
      );
    }
    state = const AuthState(status: AuthStatus.loading, deletingAccount: true);
    return credential;
  }

  /// Finish only the credential whose DELETE was authoritatively confirmed.
  /// A queued login must never be removed by a late deletion completion.
  Future<bool> finishAccountDeletion(SessionCredential credential) async {
    final operation = _operation;
    if (!_current(operation) || _deletingCredential != credential) return false;
    final bool removed;
    try {
      removed = await _storage.deleteCredentialIfCurrent(credential);
    } on AppException catch (error) {
      if (_current(operation) &&
          _deletingCredential == credential &&
          _storage.credentialCleanupPending) {
        _operation++;
        _locallySignedOut = true;
        _deletingCredential = null;
        _clearTimers();
        state = AuthState(
          status: AuthStatus.error,
          errorMessage: error.message,
        );
      }
      rethrow;
    }
    if (!removed || !_current(operation) || _deletingCredential != credential) {
      return false;
    }
    _operation++;
    _locallySignedOut = true;
    _deletingCredential = null;
    _clearTimers();
    state = const AuthState();
    return true;
  }

  static const _lead = Duration(minutes: 5);
  static const _expired = AuthState(
    status: AuthStatus.expired,
    errorMessage: 'Your session expired. Sign in again.',
  );

  DateTime get now => _now();

  bool _current(int operation) => mounted && _operation == operation;

  Future<bool> hasValidSession() async {
    if (_locallySignedOut || state.pending != null) return false;
    final operation = _operation;
    try {
      final credential = await _storage.readCredential();
      if (!_current(operation) || _locallySignedOut || credential == null) {
        return false;
      }
      final claims = _claims(credential.token);
      if (claims == null || !claims.expiration.isAfter(_now())) {
        unawaited(_expire(credential));
        return false;
      }
      if (_deletingCredential == null) _schedule(credential, claims.expiration);
      return true;
    } on AppException {
      return false;
    }
  }

  Future<Map<String, String>> prepareApple() => _api.appleChallenge();

  Future<void> appleLogin(
    Map<String, String>? credential,
    VoidCallback onSuccess,
  ) async {
    if (!mounted ||
        state.pending != null ||
        state.status == AuthStatus.loading ||
        (state.retryUntil?.isAfter(_now()) ?? false))
      return;
    if (credential == null) {
      state = const AuthState(
        status: AuthStatus.error,
        errorMessage: 'Could not sign in with Apple. Try again.',
      );
      return;
    }
    final operation = ++_operation;
    state = const AuthState(status: AuthStatus.loading);
    try {
      final result = await _api.apple(credential);
      if (!_current(operation)) return;
      final claims = _claims(result.token);
      if (claims == null || !claims.expiration.isAfter(_now())) {
        throw const ValidationException(
          'The server returned an invalid session.',
        );
      }
      final saved = await _storage.saveSessionIfCurrent(
        email: result.email,
        token: result.token,
        isCurrent: () => _current(operation),
      );
      if (!saved || !_current(operation)) return;
    } on AppException catch (error) {
      if (_current(operation))
        state = AuthState(
          status: AuthStatus.error,
          errorMessage: error.message,
          retryUntil: _retryDeadline(error),
        );
      return;
    }
    _locallySignedOut = false;
    _deletingCredential = null;
    state = const AuthState(status: AuthStatus.success);
    onSuccess();
  }

  Future<void> login({
    required String email,
    required String password,
    required VoidCallback onSuccess,
  }) async {
    if (state.pending != null ||
        state.status == AuthStatus.loading ||
        (state.retryUntil?.isAfter(_now()) ?? false)) {
      return;
    }
    final operation = ++_operation;
    state = const AuthState(status: AuthStatus.loading);
    try {
      final response = await _api.login(
        LoginRequest(email: email.trim(), password: password),
      );
      if (!_current(operation)) return;
      final claims = _claims(response.token);
      if (claims == null || !claims.expiration.isAfter(_now())) {
        throw const ValidationException(
          'The server returned an invalid session.',
        );
      }
      final saved = await _storage.saveSessionIfCurrent(
        email: email.trim(),
        token: response.token,
        isCurrent: () => _current(operation),
      );
      if (!saved) return;
    } on AppException catch (error) {
      if (_current(operation)) {
        final rejected =
            error is ApiFailure &&
            {
              ApiFailureKind.unauthorized,
              ApiFailureKind.notFound,
            }.contains(error.kind);
        state = AuthState(
          status: AuthStatus.error,
          failureKind: _kind(error),
          emailHint: email.trim(),
          offerRecovery:
              error is AuthFailure &&
              error.statusCode == 403 &&
              error.code == 'email_unverified',
          retryUntil: _retryDeadline(error),
          errorMessage: rejected
              ? 'Could not sign in. Check your email and password.'
              : error.message,
        );
      }
      return;
    }
    if (!_current(operation)) return;
    _locallySignedOut = false;
    _deletingCredential = null;
    state = const AuthState(status: AuthStatus.success);
    onSuccess();
  }

  Future<void> register({
    String displayName = "",
    required String email,
    required String password,
    required VoidCallback onSuccess,
  }) async {
    if (!mounted ||
        state.status == AuthStatus.loading ||
        state.pending != null ||
        (state.retryUntil?.isAfter(_now()) ?? false)) {
      return;
    }
    final normalized = email.trim();
    final retry = _registerRetry;
    final request =
        retry != null &&
            retry.displayName == displayName &&
            retry.email == normalized &&
            retry.password == password
        ? retry
        : (
            email: normalized,
            password: password,
            displayName: displayName,
            key: _newRegistrationKey(),
          );
    _registerRetry = request;
    final operation = ++_operation;
    _locallySignedOut = true;
    _clearTimers();
    state = const AuthState(status: AuthStatus.loading);
    try {
      final challenge = await _api.register(
        RegisterRequest(
          email: normalized,
          password: password,
          displayName: displayName,
        ),
        idempotencyKey: request.key,
      );
      if (!_current(operation)) {
        // A cancelled start may still have committed on the server. Its own
        // capability can only cancel that obsolete attempt, never its replacement.
        unawaited(_safeCancel(challenge.registrationToken));
        return;
      }
      _registerRetry = null; // No password retained throughout the OTP flow.
      final pending = _pending(normalized, challenge);
      if (!pending.registrationEndsAt.isAfter(_now())) {
        _finishRegistration('Your registration has expired. Sign up again.');
        return;
      }
      state = AuthState(
        pending: pending,
        emailHint: normalized,
        notice:
            'A verification code has been requested for this email. Check your inbox and spam folder.',
      );
      _armRegistrationExpiry();
      onSuccess();
    } on AppException catch (error) {
      if (!_current(operation)) return;
      if (_terminalRegistrationError(error)) return;
      final retryable =
          _uncertain(_kind(error)) ||
          {
            ApiFailureKind.serviceUnavailable,
            ApiFailureKind.rateLimited,
            ApiFailureKind.serverError,
            ApiFailureKind.badGateway,
          }.contains(_kind(error));
      if (!retryable) _registerRetry = null;
      state = AuthState(
        status: AuthStatus.error,
        editEmail: true,
        emailHint: normalized,
        failureKind: _kind(error),
        errorCode: error is AuthFailure ? error.code : null,
        retryUntil: _retryDeadline(error),
        errorMessage: retryable && _kind(error) != ApiFailureKind.rateLimited
            ? 'Registration could not be confirmed. Retry with the same email and password to safely continue this request.'
            : error.message,
      );
    }
  }

  static String _registrationKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  PendingVerification _pending(
    String email,
    EmailActivationChallenge challenge, {
    PendingVerification? previous,
  }) {
    var end = _earlier(
      challenge.registrationExpiresAt,
      _now().add(Duration(seconds: challenge.registrationExpiresIn)),
    );
    if (previous != null) end = _earlier(end, previous.registrationEndsAt);
    return PendingVerification(
      email: email,
      registrationId: challenge.registrationId,
      registrationToken: challenge.registrationToken,
      registrationEndsAt: end,
      challengeId: challenge.challengeId,
      expiresAt: _earlier(
        end,
        _now().add(Duration(seconds: challenge.expiresIn)),
      ),
      resendAt: _now().add(Duration(seconds: challenge.resendAfter)),
      verifyAt: previous?.verifyAt,
    );
  }

  static ApiFailureKind? _kind(AppException error) => switch (error) {
    ApiFailure e => e.kind,
    AuthFailure e => e.kind,
    _ => null,
  };
  static bool _uncertain(ApiFailureKind? kind) => {
    ApiFailureKind.timeout,
    ApiFailureKind.networkUnavailable,
    ApiFailureKind.cancelled,
    ApiFailureKind.invalidResponse,
  }.contains(kind);
  DateTime? _retryDeadline(AppException error) {
    final duration = switch (error) {
      AuthFailure e when e.statusCode == 429 => e.retryAfter,
      ApiFailure e when e.statusCode == 429 => e.retryAfter,
      _ => null,
    };
    return duration == null ? null : _now().add(duration);
  }

  void _armRegistrationExpiry() {
    _registrationExpiry?.cancel();
    final pending = state.pending;
    if (pending == null) return;
    final remaining = pending.registrationEndsAt.difference(_now());
    _registrationExpiry = Timer(
      remaining.isNegative ? Duration.zero : remaining,
      checkRegistrationExpiry,
    );
  }

  /// Local expiry only ends this RAM flow. Server authority still decides
  /// validity; no forced-termination callback or background cancel is required.
  void checkRegistrationExpiry() {
    if (!mounted) return;
    final pending = state.pending;
    if (pending != null && !pending.registrationEndsAt.isAfter(_now())) {
      _finishRegistration('Your registration has expired. Sign up again.');
    }
  }

  void _finishRegistration(String message, {bool signIn = false}) {
    _operation++;
    _registerRetry = null;
    _registrationExpiry?.cancel();
    state = AuthState(
      errorMessage: message,
      status: AuthStatus.error,
      editEmail: !signIn,
    );
  }

  bool _terminalRegistrationError(AppException error) {
    if (error is! AuthFailure) return false;
    if (error.statusCode == 410 ||
        error.code == 'registration_invalid' ||
        error.code == 'challenge_conflict' ||
        error.code == 'registration_completed') {
      _finishRegistration(
        error.message,
        signIn:
            error.code == 'confirmation_replay_expired' ||
            error.code == 'registration_completed',
      );
      return true;
    }
    return false;
  }

  bool _currentRegistration(int operation, PendingVerification pending) =>
      _current(operation) &&
      state.pending?.registrationId == pending.registrationId &&
      pending.registrationEndsAt.isAfter(_now());

  Future<void> resendCode({required VoidCallback onSuccess}) async {
    if (!mounted || state.status == AuthStatus.loading) return;
    checkRegistrationExpiry();
    final pending = state.pending;
    if (pending == null || pending.resendAt.isAfter(_now())) return;
    final operation = ++_operation;
    state = AuthState(
      status: AuthStatus.loading,
      pending: pending,
      phase: ActivationPhase.resending,
      emailHint: pending.email,
    );
    try {
      final challenge = await _api.resendCode(
        registrationToken: pending.registrationToken,
        challengeId: pending.challengeId,
      );
      if (!_currentRegistration(operation, pending)) {
        checkRegistrationExpiry();
        return;
      }
      if (challenge.registrationId != pending.registrationId ||
          challenge.registrationToken != pending.registrationToken) {
        throw const ValidationException(
          'Could not update this registration. Try again.',
        );
      }
      state = AuthState(
        pending: _pending(pending.email, challenge, previous: pending),
        emailHint: pending.email,
        notice:
            'A new code has been requested. Use the latest email if it arrives.',
      );
      checkRegistrationExpiry();
      if (state.pending == null) return;
      _armRegistrationExpiry();
      onSuccess();
    } on AppException catch (error) {
      if (!_currentRegistration(operation, pending)) {
        checkRegistrationExpiry();
        return;
      }
      if (_terminalRegistrationError(error)) return;
      state = AuthState(
        status: AuthStatus.error,
        pending: pending.limited(resendAt: _retryDeadline(error)),
        phase: ActivationPhase.error,
        emailHint: pending.email,
        failureKind: _kind(error),
        errorCode: error is AuthFailure ? error.code : null,
        errorMessage: _uncertain(_kind(error))
            ? 'The response was lost. Retry Resend code to recover the current code safely; this retry will not send a duplicate email.'
            : error.message,
      );
    }
  }

  Future<void> verifyEmail(String code) async {
    if (!mounted || state.status == AuthStatus.loading) return;
    checkRegistrationExpiry();
    final pending = state.pending;
    if (pending == null || (pending.verifyAt?.isAfter(_now()) ?? false)) return;
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) return;
    final operation = ++_operation;
    state = AuthState(
      status: AuthStatus.loading,
      pending: pending,
      phase: ActivationPhase.verifying,
      emailHint: pending.email,
    );
    try {
      final response = await _api.verifyEmail(
        registrationToken: pending.registrationToken,
        challengeId: pending.challengeId,
        code: code,
      );
      if (!_currentRegistration(operation, pending)) {
        checkRegistrationExpiry();
        return;
      }
      final claims = _claims(response.token);
      if (claims == null || !claims.expiration.isAfter(_now())) {
        throw const ValidationException(
          'The server returned an invalid session. Retry the same code.',
        );
      }
      final saved = await _storage.saveSessionIfCurrent(
        email: pending.email,
        token: response.token,
        isCurrent: () => _currentRegistration(operation, pending),
      );
      if (!saved || !_currentRegistration(operation, pending)) {
        checkRegistrationExpiry();
        return;
      }
      _registrationExpiry?.cancel();
      _locallySignedOut = false;
      _deletingCredential = null;
      state = const AuthState(
        status: AuthStatus.success,
        phase: ActivationPhase.verified,
      );
    } on AppException catch (error) {
      if (!_currentRegistration(operation, pending)) {
        checkRegistrationExpiry();
        return;
      }
      if (_terminalRegistrationError(error)) return;
      state = AuthState(
        status: AuthStatus.error,
        pending: pending.limited(verifyAt: _retryDeadline(error)),
        phase: ActivationPhase.error,
        emailHint: pending.email,
        failureKind: _kind(error),
        errorCode: error is AuthFailure ? error.code : null,
        errorMessage: _uncertain(_kind(error))
            ? 'Verification may have completed. Retry the same code to finish signing in.'
            : error.message,
      );
    }
  }

  Future<AppException?> _safeCancel(String token) async {
    try {
      await _api.cancelRegistration(token);
      return null;
    } on AppException catch (error) {
      return error;
    }
  }

  /// Explicit cancellation fences requests/storage before the first await.
  /// A failed remote cancel never retains a local pending attempt.
  Future<void> cancelRegistration() async {
    if (!mounted) return;
    final pending = state.pending;
    cancelActivation(editEmail: true);
    final operation = _operation;
    if (pending == null) return;
    final error = await _safeCancel(pending.registrationToken);
    if (!_current(operation) || error == null) return;
    state = AuthState(
      editEmail:
          !(error is AuthFailure && error.code == 'registration_completed'),
      errorMessage:
          error is AuthFailure && error.code == 'registration_completed'
          ? error.message
          : 'Registration was cleared on this device. Server cancellation could not be confirmed. Start a new registration to continue.',
    );
  }

  /// Abandon local intent; no password/capability is persisted for cold restart.
  void cancelActivation({bool editEmail = false, String? email}) {
    if (!mounted) return;
    _operation++;
    _registerRetry = null;
    _registrationExpiry?.cancel();
    state = AuthState(emailHint: email, editEmail: editEmail);
  }

  void abandonPublicPage({required bool verification}) {
    if (!mounted || state.deletingAccount) return;
    if (verification
        ? state.pending == null
        : state.pending != null ||
              (state.status != AuthStatus.loading && _registerRetry == null)) {
      return;
    }
    final operation = ++_operation;
    _registerRetry = null;
    _registrationExpiry?.cancel();
    scheduleMicrotask(() {
      if (_current(operation)) state = const AuthState();
    });
  }

  Future<void> logout() async {
    _registerRetry = null;
    _registrationExpiry?.cancel();
    final operation = ++_operation;
    _locallySignedOut = true;
    _deletingCredential = null;
    _clearTimers();
    state = const AuthState(status: AuthStatus.loading);
    try {
      await _storage.deleteToken();
      if (_current(operation)) state = const AuthState();
    } on AppException catch (error) {
      if (_current(operation)) {
        state = AuthState(
          status: AuthStatus.error,
          errorMessage: error.message,
        );
      }
    }
  }

  // A matched 401 already deleted the credential. A newer login may have won
  // while this notification was being delivered.
  Future<void> sessionExpired() async {
    final operation = _operation;
    try {
      if (await _storage.readCredential() != null) return;
    } on AppException {
      return;
    }
    if (_current(operation) &&
        !_locallySignedOut &&
        (state.status != AuthStatus.loading || state.deletingAccount)) {
      _locallySignedOut = true;
      _clearTimers();
      state = _storage.credentialCleanupPending
          ? const AuthState(
              status: AuthStatus.expired,
              errorMessage:
                  'You are signed out. Check access to secure storage to clear the saved data.',
            )
          : _expired;
    }
  }

  Future<void> _expire(SessionCredential credential) async {
    final operation = _operation;
    try {
      if (await _storage.deleteCredentialIfCurrent(credential) &&
          _current(operation) &&
          !_locallySignedOut &&
          (state.status != AuthStatus.loading || state.deletingAccount)) {
        _locallySignedOut = true;
        _deletingCredential = null;
        _clearTimers();
        state = _expired;
      }
    } on AppException catch (error) {
      if (_current(operation) &&
          !_locallySignedOut &&
          (state.status != AuthStatus.loading || state.deletingAccount)) {
        _locallySignedOut = true;
        _deletingCredential = null;
        _clearTimers();
        state = AuthState(
          status: AuthStatus.error,
          errorMessage: error.message,
        );
      }
    }
  }

  void _schedule(SessionCredential credential, DateTime expiresAt) {
    if (_scheduledRevision == credential.revision) return;
    _clearTimers();
    _scheduledRevision = credential.revision;
    final remaining = expiresAt.difference(_now());
    _expiration = Timer(remaining, () => unawaited(_expire(credential)));
    _renewal = Timer(
      remaining > _lead ? remaining - _lead : Duration.zero,
      () => unawaited(refreshSession()),
    );
  }

  /// Single proactive attempt while the token remains valid. The expiry timer
  /// still applies when refresh fails. A 401 never launches a refresh or retry.
  Future<void> refreshSession() async {
    if (_refreshing ||
        _locallySignedOut ||
        state.status == AuthStatus.loading) {
      return;
    }
    _refreshing = true;
    final operation = _operation;
    try {
      final credential = await _storage.readCredential();
      if (!_current(operation) || credential == null) return;
      final claims = _claims(credential.token);
      if (claims == null || !claims.expiration.isAfter(_now())) return;
      final response = await _api.refresh();
      if (!_current(operation) || !claims.expiration.isAfter(_now())) return;
      final replacement = _claims(response.token);
      if (replacement == null ||
          replacement.userId != claims.userId ||
          !replacement.expiration.isAfter(claims.expiration) ||
          !replacement.expiration.isAfter(_now().add(_lead))) {
        return;
      }
      if (await _storage.replaceCredentialIfCurrent(
            credential,
            response.token,
          ) &&
          _current(operation)) {
        await hasValidSession();
      }
    } on AppException catch (error) {
      // A confirmed unchanged credential retains its expiry timer.
      if (_current(operation) && _storage.credentialCleanupPending) {
        _locallySignedOut = true;
        _deletingCredential = null;
        _clearTimers();
        state = AuthState(
          status: AuthStatus.error,
          errorMessage: error.message,
        );
      }
    } finally {
      _refreshing = false;
    }
  }

  void clearError() {
    if (state.status != AuthStatus.loading && state.errorMessage != null) {
      state = AuthState(pending: state.pending, emailHint: state.emailHint);
    }
  }

  void _clearTimers() {
    _renewal?.cancel();
    _expiration?.cancel();
    _scheduledRevision = null;
  }

  @override
  void dispose() {
    _registerRetry = null;
    _registrationExpiry?.cancel();
    _clearTimers();
    super.dispose();
  }
}

/// Unverified local hints for routing and renewal. The gateway verifies JWTs.
({String userId, DateTime expiration})? _claims(String token) {
  try {
    final parts = token.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return null;
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (claims is! Map || claims['iss'] != 'dictai-auth-v2') return null;
    final audience = claims['aud'];
    if (audience != 'dictai-user' &&
        !(audience is List && audience.contains('dictai-user'))) {
      return null;
    }
    final userId = claims['user_id'];
    final expiration = claims['exp'];
    if (userId is! String ||
        userId.trim().isEmpty ||
        expiration is! int ||
        expiration < 0 ||
        expiration > 8640000000000) {
      return null;
    }
    return (
      userId: userId,
      expiration: DateTime.fromMillisecondsSinceEpoch(
        expiration * 1000,
        isUtc: true,
      ),
    );
  } on FormatException {
    return null;
  }
}

final authNotifierProvider = StateNotifierProvider<AuthNotifier, AuthState>((
  ref,
) {
  final notifier = AuthNotifier(
    ref.read(authApiProvider),
    ref.read(secureStorageProvider),
  );
  ref.listen(
    sessionNotifierProvider,
    (_, _) => unawaited(notifier.sessionExpired()),
  );
  return notifier;
});
