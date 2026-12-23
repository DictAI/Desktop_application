import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/deletion_wait.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../shared/providers/providers.dart';
import '../../record/data/pending_upload_store.dart';
import '../data/auth_api.dart';
import '../data/dto/account_profile.dart';
import 'auth_notifier.dart';

class ProfileState {
  const ProfileState({
    this.profile,
    this.loading = false,
    this.busy = false,
    this.deletionPending = false,
    this.error,
    this.notice,
  });
  final AccountProfile? profile;
  final bool loading, busy, deletionPending;
  final String? error, notice;
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  ProfileNotifier(
    this._api,
    this._storage,
    this._auth, {
    required Future<void> Function(String, bool Function()) clearLocalData,
    DeletionWait Function()? deletionWait,
  }) : _clearLocalData = clearLocalData,
       _newDeletionWait = deletionWait ?? DeletionWait.new,
       super(const ProfileState());
  final AuthApi _api;
  final SecureStorage _storage;
  final AuthNotifier _auth;
  final Future<void> Function(String, bool Function()) _clearLocalData;
  final _cancel = CancelToken();
  final DeletionWait Function() _newDeletionWait;
  DeletionWait? _deletionWait;
  int _generation = 0;
  bool _closed = false;
  bool _confirmedDeleted = false;
  SessionCredential? _credential;
  bool _current(int generation) =>
      mounted && !_closed && generation == _generation;

  Future<void> load() async {
    if (state.loading || state.busy || state.deletionPending || _closed) return;
    final generation = ++_generation;
    state = const ProfileState(loading: true);
    try {
      final profile = await _api.profile(cancelToken: _cancel);
      if (_current(generation)) state = ProfileState(profile: profile);
    } on AppException catch (error) {
      if (_current(generation)) state = ProfileState(error: error.message);
    }
  }

  Future<void> saveAvatar(String owner, Uint8List? image) async {
    final profile = state.profile;
    if (profile == null ||
        profile.userId != owner ||
        state.busy ||
        state.deletionPending ||
        _closed)
      return;
    final generation = ++_generation;
    state = ProfileState(profile: profile, busy: true);
    try {
      await _api.saveAvatar(image, _cancel);
      if (_current(generation))
        state = ProfileState(
          profile: AccountProfile(
            hasPassword: profile.hasPassword,
            userId: owner,
            email: profile.email,
            displayName: profile.displayName,
            avatar: image,
          ),
          notice: image == null ? 'Photo removed' : 'Photo updated',
        );
    } on AppException catch (e) {
      if (_current(generation))
        state = ProfileState(profile: profile, error: e.message);
    }
  }

  Future<void> saveName(String value) async {
    final profile = state.profile;
    if (profile == null || state.busy || state.deletionPending || _closed) {
      return;
    }
    final generation = ++_generation;
    state = ProfileState(profile: profile, busy: true);
    try {
      final name = await _api.saveName(value.trim(), _cancel);
      if (_current(generation)) {
        state = ProfileState(
          profile: AccountProfile(
            hasPassword: profile.hasPassword,
            userId: profile.userId,
            email: profile.email,
            avatar: profile.avatar,
            displayName: name,
          ),
          notice: 'Name updated',
        );
      }
    } on AppException catch (e) {
      if (_current(generation)) {
        state = ProfileState(profile: profile, error: e.message);
      }
    }
  }

  Future<bool> changePassword(String current, String password) async {
    if (state.busy || state.deletionPending || _closed) return false;
    final generation = ++_generation;
    final profile = state.profile;
    state = ProfileState(profile: profile, busy: true);
    try {
      await _api.changePassword(password, currentPassword: current);
      if (!_current(generation)) return false;
      state = ProfileState(
        profile: profile,
        notice: 'Password changed successfully.',
      );
      return true;
    } on AppException catch (error) {
      if (_current(generation)) {
        state = ProfileState(profile: profile, error: error.message);
      }
      return false;
    }
  }

  /// Called only by explicit confirmation, or the explicit retry control.
  Future<void> deleteAccount() async {
    if (state.busy || state.loading || _closed) return;
    final generation = ++_generation;
    final profile = state.profile;
    if (profile == null) return;
    state = ProfileState(
      profile: profile,
      busy: true,
      deletionPending: state.deletionPending,
    );
    try {
      final credential = await _auth.beginAccountDeletion(
        isCurrent: () => _current(generation),
      );
      if (!_current(generation)) return;
      if (credential == null ||
          (_credential != null && _credential != credential)) {
        throw const UnauthorizedException();
      }
      _credential = credential;
      state = ProfileState(profile: profile, busy: true, deletionPending: true);
      bool current() =>
          _current(generation) &&
          _auth.isDeletingCredential(credential) &&
          _storage.isCredentialRevisionCurrent(credential);
      if (!_confirmedDeleted) {
        final wait = _deletionWait ??= _newDeletionWait();
        final confirmed = await wait.run(
          (cancel) =>
              _api.deleteAccount(cancelToken: cancel, credential: credential),
          isCurrent: current,
        );
        if (!_current(generation)) return;
        if (!confirmed || !current()) throw const UnauthorizedException();
        _confirmedDeleted = true;
      }
      if (await _storage.readCredential() != credential || !current()) {
        if (_current(generation)) throw const UnauthorizedException();
        return;
      }
      // No journal/cache cleanup before the authoritative deleted response.
      await _clearLocalData(profile.userId, current);
      if (!current()) return;
      if (!await _auth.finishAccountDeletion(credential) &&
          _current(generation)) {
        throw const UnauthorizedException();
      }
    } on DeletionWaitExpired {
      if (_current(generation)) {
        state = ProfileState(
          profile: profile,
          deletionPending: true,
          error:
              'Deletion is not confirmed yet. Automatic waiting stopped after two minutes. Check deletion again.',
        );
      }
    } on AppException catch (error) {
      if (!_current(generation)) return;
      state = ProfileState(
        profile: profile,
        deletionPending: _credential != null,
        error: _confirmedDeleted
            ? 'Your account was deleted. Local data could not be cleared. Retry cleanup.'
            : '${error.message} Deletion is not confirmed. Check deletion again to confirm or complete it.',
      );
    } catch (_) {
      if (_current(generation)) {
        state = ProfileState(
          profile: profile,
          deletionPending: _credential != null,
          error: _confirmedDeleted
              ? 'Your account was deleted. Local data could not be cleared. Retry cleanup.'
              : 'Deletion is not confirmed. Check deletion again to confirm or complete it.',
        );
      }
    }
  }

  void closeSession() {
    if (_closed) return;
    _closed = true;
    _generation++;
    _cancel.cancel();
    _deletionWait?.stop();
    state = const ProfileState();
  }

  @override
  void dispose() {
    _closed = true;
    _generation++;
    _cancel.cancel();
    _deletionWait?.stop();
    super.dispose();
  }
}

// Kept alive during a pending deletion, even if a browser/back navigation tries
// to leave the page. Auth redirects route that session back to Profile.
final profileNotifierProvider =
    StateNotifierProvider.autoDispose<ProfileNotifier, ProfileState>((ref) {
      final support = ref.read(batchApplicationSupportDirectoryProvider);
      final policy = ref.read(iosFilePolicyProvider);
      final notifier = ProfileNotifier(
        ref.read(authApiProvider),
        ref.read(secureStorageProvider),
        ref.read(authNotifierProvider.notifier),
        clearLocalData: (owner, isCurrent) => PendingUploadStore(
          ownerId: owner,
          isCurrentSession: isCurrent,
          applicationSupportDirectory: support,
          filePolicy: policy,
        ).deleteAccountData(),
      );
      KeepAliveLink? deletionLease;
      // Retain the controller before the first secure-storage await. Otherwise
      // leaving Profile during preparation could dispose the only DELETE caller.
      final removeActivityListener = notifier.addListener((state) {
        if (state.busy || state.deletionPending) {
          deletionLease ??= ref.keepAlive();
        } else {
          deletionLease?.close();
          deletionLease = null;
        }
      }, fireImmediately: false);
      ref.onDispose(removeActivityListener);
      ref.listen(authNotifierProvider, (_, next) {
        if (next.deletingAccount) {
          deletionLease ??= ref.keepAlive();
        } else {
          notifier.closeSession();
          deletionLease?.close();
          if (next.status == AuthStatus.success) ref.invalidateSelf();
        }
      });
      ref.listen(sessionNotifierProvider, (_, __) => notifier.closeSession());
      unawaited(notifier.load());
      return notifier;
    });
