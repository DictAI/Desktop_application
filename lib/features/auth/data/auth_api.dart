import 'package:dio/dio.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/api_error_mapper.dart';
import '../../../core/network/auth_interceptor.dart';
import '../../../core/network/deletion_wait.dart';
import '../../../core/storage/secure_storage.dart';
import 'dto/login_request.dart';
import 'dto/login_response.dart';
import 'dto/register_request.dart';
import 'dto/account_profile.dart';
import 'dto/email_activation_dto.dart';

/// A01–A05 through shared authenticated Dio. No token storage or auto-login.
final class AuthApi {
  final Dio _dio;
  AuthApi(this._dio, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final DateTime Function() _now;

  Future<Map<String, String>> appleChallenge() => _perform(() async {
    final data = await _post('/auth/apple/challenge', {}, status: 200);
    final nonce = data['nonce'], challenge = data['challenge'];
    if (nonce is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(nonce) ||
        challenge is! String ||
        challenge.isEmpty) {
      throw const FormatException('Invalid Apple challenge');
    }
    return {'nonce': nonce, 'challenge': challenge};
  });

  Future<({String token, String email})> apple(
    Map<String, String> credential,
  ) => _perform(() async {
    final data = await _post('/auth/apple', credential, status: 200);
    final email = data['email'];
    if (email is! String || email.isEmpty)
      throw const FormatException('Missing Apple email');
    return (token: LoginResponse.fromJson(data).token, email: email);
  });

  Future<LoginResponse> login(LoginRequest request) => _perform(() async {
    final data = await _post('/auth/login', request.toJson(), status: 200);
    return LoginResponse.fromJson(data);
  });

  Future<EmailActivationChallenge> register(
    RegisterRequest request, {
    required String idempotencyKey,
  }) => _perform(() async {
    final response = await _dio.post<Object?>(
      '/auth/register',
      data: request.toJson(),
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return EmailActivationChallenge.fromJson(_object(response, status: 202));
  });

  Future<EmailActivationChallenge> resendCode({
    required String registrationToken,
    required String challengeId,
  }) => _perform(
    () async => EmailActivationChallenge.fromJson(
      await _post('/auth/resend-code', {
        'registration_token': registrationToken,
        'challenge_id': challengeId,
      }, status: 202),
    ),
  );

  Future<RegistrationVerified> verifyEmail({
    required String registrationToken,
    required String challengeId,
    required String code,
  }) => _perform(
    () async => RegistrationVerified.fromJson(
      await _post('/auth/verify-email', {
        'registration_token': registrationToken,
        'challenge_id': challengeId,
        'code': code,
      }, status: 200),
    ),
  );

  Future<void> cancelRegistration(String registrationToken) =>
      _perform(() async {
        final data = await _post('/auth/cancel-registration', {
          'registration_token': registrationToken,
        }, status: 200);
        if (data['status'] != 'cancelled') {
          throw const FormatException('Unconfirmed cancellation');
        }
      });

  Map<String, dynamic> _object(
    Response<Object?> response, {
    required int status,
  }) {
    if (response.statusCode != status ||
        response.data is! Map<String, dynamic>) {
      throw const FormatException('Invalid auth response');
    }
    return response.data! as Map<String, dynamic>;
  }

  /// Requires a valid JWT; empty HTTP body is NOT an empty JSON object.
  Future<LoginResponse> refresh() => _perform(() async {
    final data = await _post('/auth/refresh', <String, dynamic>{}, status: 200);
    return LoginResponse.fromJson(data);
  });

  Future<void> changePassword(
    String newPassword, {
    required String currentPassword,
  }) => _message('/auth/change-password', {
    'current_password': currentPassword,
    'new_password': newPassword,
  }, status: 201);

  Future<void> saveAvatar(List<int>? image, CancelToken token) =>
      _perform(() async {
        final response = await _dio.request<Object?>(
          '/auth/me/avatar',
          data: image,
          cancelToken: token,
          options: Options(
            method: image == null ? 'DELETE' : 'PUT',
            contentType: 'image/png',
          ),
        );
        if (response.statusCode != 204)
          throw const FormatException('Avatar update failed');
      });

  Future<String> saveName(String name, CancelToken token) => _perform(() async {
    final response = await _dio.patch<Object?>(
      '/auth/me',
      data: {'display_name': name},
      cancelToken: token,
    );
    final data = response.data;
    if (response.statusCode != 200 ||
        data is! Map ||
        data['display_name'] is! String) {
      throw const FormatException('Invalid name response');
    }
    return data['display_name'] as String;
  });
  Future<AccountProfile> profile({CancelToken? cancelToken}) =>
      _perform(() async {
        final response = await _dio.get<Object?>(
          '/auth/me',
          cancelToken: cancelToken,
        );
        if (response.statusCode != 200 ||
            response.data is! Map<String, dynamic>) {
          throw const FormatException('Invalid profile response');
        }
        return AccountProfile.fromJson(response.data! as Map<String, dynamic>);
      });

  Future<DeletionResponse> deleteAccount({
    CancelToken? cancelToken,
    SessionCredential? credential,
  }) => _perform(() async {
    late final Response<Object?> response;
    try {
      response = await _dio.delete<Object?>(
        '/auth/me',
        cancelToken: cancelToken,
        options: Options(
          extra: {
            if (credential != null)
              AuthInterceptor.expectedCredentialKey: credential,
          },
        ),
      );
    } on DioException catch (error) {
      final body = error.response?.data;
      if (error.response?.statusCode == 503 &&
          body is Map &&
          body['code'] == 'account_deletion_pending') {
        return DeletionResponse.pending(
          ApiErrorMapper.fromDio(error, now: _now())?.retryAfter ??
              const Duration(seconds: 1),
        );
      }
      rethrow;
    }
    if (response.statusCode != 200 ||
        response.data is! Map ||
        (response.data! as Map)['status'] != 'deleted') {
      throw const FormatException('Unconfirmed account deletion');
    }
    return const DeletionResponse.confirmed();
  });

  Future<void> changeEmail(String newEmail) =>
      _message('/auth/change-email', {'new_email': newEmail}, status: 201);

  Future<void> _message(
    String path,
    Map<String, dynamic> body, {
    required int status,
  }) => _perform(() async {
    final data = await _post(path, body, status: status);
    if (data['message'] is! String || (data['message'] as String).isEmpty) {
      throw const FormatException('Invalid auth message');
    }
  });

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    required int status,
  }) async {
    final response = await _dio.post<Object?>(path, data: body);
    if (response.statusCode != status ||
        response.data is! Map<String, dynamic>) {
      throw const FormatException('Invalid auth response');
    }
    return response.data! as Map<String, dynamic>;
  }

  Future<T> _perform<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppException {
      rethrow;
    } on DioException catch (error) {
      if (error.error is AppException) throw error.error! as AppException;
      if (error.response?.statusCode == 400 &&
          error.requestOptions.path == '/auth/change-password' &&
          error.response?.data is Map &&
          (error.response!.data as Map)['code'] == 'invalid_current_password') {
        throw const ValidationException('The current password is incorrect.');
      }
      final mapped = ApiErrorMapper.fromDio(error, now: _now()) ?? _invalid;
      final body = error.response?.data;
      final code = body is Map && body['code'] is String
          ? body['code'] as String
          : null;
      final message = switch ((error.response?.statusCode, code)) {
        (409, 'apple_account_conflict') =>
          'This email is already in use. Sign in with your original method.',
        (401, 'apple_denied') =>
          'Apple could not verify this request. Try again.',
        (503, 'apple_unavailable') =>
          'Apple sign-in is temporarily unavailable.',
        (400, 'invalid_email') => 'Enter a valid email address.',
        (400, 'invalid_password') => 'Use a password of 8–72 UTF-8 bytes.',
        (400, 'invalid_request') => 'Check the request and try again.',
        (400, 'invalid_idempotency_key') =>
          'Could not start registration. Start again.',
        (400, 'registration_invalid') =>
          'This registration is no longer available. Sign up again.',
        (400, 'code_expired') => 'This code has expired. Request a new code.',
        (409, 'idempotency_conflict') =>
          'This registration request has changed. Start a new registration.',
        (409, 'challenge_superseded') =>
          'This code was replaced. Use the latest code or resend to update it.',
        (409, 'challenge_conflict') =>
          'This code does not belong to this registration. Start again.',
        (409, 'registration_completed') =>
          'This registration is already confirmed. Please sign in.',
        (410, 'registration_expired') =>
          'Your registration has expired. Sign up again.',
        (410, 'registration_cancelled') =>
          'Your registration was cancelled. Sign up again.',
        (410, 'registration_superseded') =>
          'A newer registration replaced this attempt. Sign up again.',
        (410, 'registration_inactive') =>
          'This registration is no longer available. Sign up again.',
        (410, 'confirmation_replay_expired') =>
          'Your email was confirmed. Please sign in to continue.',
        (400, 'malformed_code') => 'Enter the six-digit code.',
        (400, 'invalid_code') =>
          'This code is invalid or no longer available. Check the latest code or request a new one.',
        (409, 'email_already_exists') =>
          'An account with this email already exists. Please sign in.',
        (403, 'email_unverified') =>
          'Finish your current registration or sign up again to verify your email.',
        (401, 'invalid_credentials') =>
          'Could not sign in. Check your email and password.',
        (409, 'email_change_requires_verification') =>
          'Changing your email is temporarily unavailable.',
        (429, 'attempts_exhausted') =>
          'Verification attempts are temporarily limited. Requesting a new code does not reset this limit.',
        (429, 'resend_cooldown') =>
          'Please wait before requesting another code.',
        (429, _) => 'Too many requests. Please wait before trying again.',
        _ => mapped.message,
      };
      if (code != null || error.response?.statusCode == 429) {
        throw AuthFailure(
          message,
          code: code,
          kind: mapped.kind,
          statusCode: mapped.statusCode,
          retryAfter:
              mapped.retryAfter ??
              (mapped.statusCode == 429 ? const Duration(seconds: 60) : null),
        );
      }
      throw mapped;
    } on FormatException {
      throw _invalid;
    } on TypeError {
      throw _invalid;
    }
  }

  static final _invalid = ApiFailure(
    'Could not read the server response.',
    kind: ApiFailureKind.invalidResponse,
  );
}
