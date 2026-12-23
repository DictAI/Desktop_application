import 'package:dio/dio.dart';
import '../storage/secure_storage.dart';
import '../error/app_exception.dart';

final class AuthInterceptor extends Interceptor {
  final SecureStorage _storage;
  final Future<void> Function()? onUnauthorized;
  final bool Function(SessionCredential)? isDeletingCredential;

  AuthInterceptor(
    this._storage, {
    this.onUnauthorized,
    this.isDeletingCredential,
  });

  static const _publicPaths = {
    '/auth/apple',
    '/auth/apple/challenge',
    '/auth/login',
    '/auth/register',
    '/auth/verify-email',
    '/auth/resend-code',
    '/auth/cancel-registration',
  };
  static const _revisionKey = 'dictai.credentialRevision';
  static const expectedCredentialKey = 'dictai.expectedDeletionCredential';

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final isPublic = _publicPaths.contains(options.uri.path);
      options.headers.removeWhere(
        (name, _) => name.toLowerCase() == 'authorization',
      );
      options.extra.remove(_revisionKey);
      if (!isPublic) {
        final credential = await _storage.readCredential();
        final expected = options.extra[expectedCredentialKey];
        if (expected != null && credential != expected) {
          throw const UnauthorizedException();
        }
        if (credential != null) {
          options.headers['Authorization'] = 'Bearer ${credential.token}';
          options.extra[_revisionKey] = credential.revision;
        }
      }
      handler.next(options);
    } on AppException catch (error) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          message: error.message,
        ),
      );
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    var matched = false;
    AppException? failure;
    try {
      final revision = err.requestOptions.extra[_revisionKey];
      final header = err.requestOptions.headers['Authorization'];
      if (err.response?.statusCode == 401 &&
          revision is int &&
          header is String &&
          header.startsWith('Bearer ')) {
        final credential = (token: header.substring(7), revision: revision);
        // Deletion revokes ordinary routes immediately. Their late 401 must
        // not destroy the signed identity needed for idempotent DELETE retry.
        // A rejected DELETE still follows the normal expiry/logout path.
        if (!(err.requestOptions.method == 'DELETE' &&
                err.requestOptions.uri.path == '/auth/me') &&
            isDeletingCredential?.call(credential) == true) {
          handler.next(err);
          return;
        }
        await _storage.deleteCredentialIfCurrent(
          credential,
          onMatch: () => matched = true,
        );
      }
    } on AppException catch (error) {
      failure = error;
    }
    if (matched) {
      try {
        await onUnauthorized?.call();
      } catch (_) {
        failure ??= const ServerException('Your session ended. Sign in again.');
      }
    }
    handler.next(
      failure == null
          ? err
          : err.copyWith(error: failure, message: failure.message),
    );
  }
}
