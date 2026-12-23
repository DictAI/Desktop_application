import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/api_error_mapper.dart';
import '../../../core/network/auth_interceptor.dart';
import '../../../core/network/deletion_wait.dart';
import '../../../core/storage/secure_storage.dart';
import 'dto/workspace_dto.dart';
import 'dto/participant_dto.dart';

final class Membership {
  const Membership(
    this.id,
    this.workspace,
    this.name,
    this.label,
    this.role, {
    this.avatar,
    this.email,
    this.expiresAt,
    this.serverTime,
    this.memberCount,
  });
  final Uint8List? avatar;
  final String? email;
  final DateTime? expiresAt, serverTime;
  final int? memberCount;
  final String id, workspace, name, label, role;
  factory Membership.fromJson(Map<String, dynamic> item) => Membership(
    item['id'] as String,
    item['workspace_id'] as String,
    item['workspace_name'] as String,
    item['display_name'] as String,
    item['role'] as String,
    email: item['email'] as String?,
    expiresAt: DateTime.tryParse(item['expires_at'] as String? ?? ''),
    serverTime: DateTime.tryParse(item['server_time'] as String? ?? ''),
    memberCount: item['member_count'] as int?,
    avatar: item['avatar_png'] == null
        ? null
        : base64Decode(item['avatar_png'] as String),
  );
}

final class WorkspaceApi {
  Future<List<Membership>> memberships() => _perform(
    () => _dio.get('/workspaces/membership/inbox'),
    (data) => (data as List)
        .map((item) => Membership.fromJson(_object(item)))
        .toList(),
  );
  Future<void> changeMembership(
    String workspace,
    String action, {
    String? email,
    String? invitation,
  }) => _perform<void>(
    () => _dio.post(
      '${_workspacePath(workspace)}/membership/${Uri.encodeComponent(action)}',
      data: {
        if (email != null) 'email': email,
        if (invitation != null) 'id': invitation,
      },
    ),
    (_) {},
  );

  final Dio _dio;
  WorkspaceApi(this._dio, {DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final DateTime Function() _now;

  Future<List<WorkspaceDto>> getWorkspaces({
    int page = 1,
    int limit = 20,
  }) async => (await getWorkspacesPage(page: page, limit: limit)).data;

  Future<WorkspacePage> getWorkspacesPage({int page = 1, int limit = 20}) {
    if (page < 1 || limit < 1 || limit > 100) {
      throw const ValidationException('Invalid pagination settings.');
    }
    return _perform(
      () => _dio.get(
        '/workspaces/',
        queryParameters: {'page': page, 'limit': limit},
      ),
      (data) => WorkspacePage.fromJson(_object(data)),
    );
  }

  Future<WorkspaceDto> createWorkspace(String name) => _perform(
    () => _dio.post('/workspaces/', data: {'name': name}),
    (data) => WorkspaceDto.fromJson(_object(data)),
  );

  Future<WorkspaceDto> getWorkspace(String workspaceId) => _perform(
    () => _dio.get(_workspacePath(workspaceId)),
    (data) => WorkspaceDto.fromJson(_object(data)),
  );

  Future<WorkspaceDto> updateWorkspace(String workspaceId, String name) =>
      _perform(
        () => _dio.put(_workspacePath(workspaceId), data: {'name': name}),
        (data) => WorkspaceDto.fromJson(_object(data)),
      );

  Future<DeletionResponse> deleteWorkspace(
    String workspaceId, {
    CancelToken? cancelToken,
    SessionCredential? credential,
  }) async {
    try {
      final response = await _dio.delete<Object?>(
        _workspacePath(workspaceId),
        cancelToken: cancelToken,
        options: Options(
          extra: {
            if (credential != null)
              AuthInterceptor.expectedCredentialKey: credential,
          },
        ),
      );
      if (response.statusCode != 200 ||
          response.data is! Map ||
          (response.data! as Map)['message'] !=
              'workspace deleted successfully') {
        throw _invalidResponse();
      }
      return const DeletionResponse.confirmed();
    } on DioException catch (error) {
      final local = error.error;
      if (local is AppException) throw local;
      final body = error.response?.data;
      if (error.response?.statusCode == 503 &&
          body is Map &&
          body['error'] == 'workspace_cleanup_pending') {
        return DeletionResponse.pending(
          ApiErrorMapper.fromDio(error, now: _now())?.retryAfter ??
              const Duration(seconds: 5),
        );
      }
      throw ApiErrorMapper.fromDio(error, now: _now()) ?? _invalidResponse();
    }
  }

  Future<List<ParticipantDto>> getParticipants(String workspaceId) => _perform(
    () => _dio.get('${_workspacePath(workspaceId)}/participants'),
    (data) {
      if (data == null) return const <ParticipantDto>[];
      if (data is! List) throw const FormatException('Expected contacts array');
      return data
          .map((item) => ParticipantDto.fromJson(_object(item)))
          .toList();
    },
  );

  Future<ParticipantDto> addParticipant({
    required String workspaceId,
    required String name,
    required String email,
  }) => _perform(
    () => _dio.post(
      '${_workspacePath(workspaceId)}/participants',
      data: {'name': name, 'email': email},
    ),
    (data) => ParticipantDto.fromJson(_object(data)),
  );

  Future<ParticipantDto> updateParticipant({
    required String workspaceId,
    required String participantId,
    required String name,
    required String email,
  }) => _perform(
    () => _dio.put(
      _participantPath(workspaceId, participantId),
      data: {'name': name, 'email': email},
    ),
    (data) => ParticipantDto.fromJson(_object(data)),
  );

  Future<void> deleteParticipant({
    required String workspaceId,
    required String participantId,
  }) => _perform(
    () => _dio.delete(_participantPath(workspaceId, participantId)),
    (_) {},
  );

  static String _workspacePath(String id) =>
      '/workspaces/${Uri.encodeComponent(id)}';
  static String _participantPath(String workspace, String participant) =>
      '${_workspacePath(workspace)}/participants/${Uri.encodeComponent(participant)}';

  static Map<String, dynamic> _object(Object? data) {
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object');
    }
    return data;
  }

  Future<T> _perform<T>(
    Future<Response<dynamic>> Function() request,
    T Function(Object?) decode,
  ) async {
    try {
      return decode((await request()).data);
    } on DioException catch (error) {
      // Preserve safe local storage failures from the common AuthInterceptor.
      final local = error.error;
      if (local is AppException) throw local;
      throw ApiErrorMapper.fromDio(error) ?? _invalidResponse();
    } on FormatException {
      throw _invalidResponse();
    } on TypeError {
      throw _invalidResponse();
    }
  }

  static ApiFailure _invalidResponse() => ApiFailure(
    'The server returned invalid workspace data.',
    kind: ApiFailureKind.invalidResponse,
  );
}
