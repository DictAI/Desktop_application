import 'package:dio/dio.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/api_error_mapper.dart';
import 'dto/login_request.dart';
import 'dto/login_response.dart';
import 'dto/register_request.dart';
import 'dto/account_profile.dart';

/// A01–A05 through shared authenticated Dio. No token storage or auto-login.
final class AuthApi {
  final Dio _dio;
  AuthApi(this._dio);

  Future<LoginResponse> login(LoginRequest request) => _perform(() async {
    final data = await _post('/auth/login', request.toJson(), status: 200);
    return LoginResponse.fromJson(data);
  });

  Future<void> register(RegisterRequest request) =>
      _message('/auth/register', request.toJson(), status: 200);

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

  Future<void> deleteAccount({CancelToken? cancelToken}) => _perform(() async {
    final response = await _dio.delete<Object?>(
      '/auth/me',
      cancelToken: cancelToken,
    );
    if (response.statusCode != 200 ||
        response.data is! Map ||
        (response.data! as Map)['status'] != 'deleted') {
      throw const FormatException('Unconfirmed account deletion');
    }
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
      throw ApiErrorMapper.fromDio(error) ?? _invalid;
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
