import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/workspace_api.dart';
import '../data/dto/workspace_dto.dart';
import '../data/dto/participant_dto.dart';
import '../../record/presentation/record_notifier.dart';
import '../../results/presentation/results_notifier.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/deletion_wait.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../shared/providers/providers.dart';

enum WorkspacesStatus { idle, loading, loaded, creating, error }

class WorkspacesState {
  final WorkspacesStatus status;
  final List<WorkspaceDto> workspaces;
  final String? errorMessage;
  final bool isMutating;
  final String? deletingWorkspaceId;
  const WorkspacesState({
    this.status = WorkspacesStatus.idle,
    this.workspaces = const [],
    this.errorMessage,
    this.isMutating = false,
    this.deletingWorkspaceId,
  });
  WorkspacesState copyWith({
    WorkspacesStatus? status,
    List<WorkspaceDto>? workspaces,
    String? errorMessage,
    bool? isMutating,
    String? deletingWorkspaceId,
    bool clearDeletion = false,
  }) => WorkspacesState(
    status: status ?? this.status,
    workspaces: workspaces ?? this.workspaces,
    errorMessage: errorMessage,
    isMutating: isMutating ?? this.isMutating,
    deletingWorkspaceId: clearDeletion
        ? null
        : deletingWorkspaceId ?? this.deletingWorkspaceId,
  );
}

class WorkspacesNotifier extends StateNotifier<WorkspacesState> {
  final WorkspaceApi _api;
  final SecureStorage? _storage;
  final DeletionWait Function() _newDeletionWait;
  final _deletionChecks = <String, DeletionWait>{};
  final void Function(WorkspaceDto)? onUpdated;
  final void Function(String)? onDeleted;
  bool _sessionActive = true;
  bool get _current => mounted && _sessionActive;
  int _epoch = 0;
  bool _loading = false;
  // Only changes committed after the latest list request started are overlaid.
  final _updatedDuringLoad = <String, WorkspaceDto>{};
  final _removedDuringLoad = <String>{};
  String? get errorMessage => mounted ? state.errorMessage : null;
  WorkspacesNotifier(
    this._api, {
    this.onUpdated,
    this.onDeleted,
    SecureStorage? storage,
    DeletionWait Function()? deletionWait,
  }) : _storage = storage,
       _newDeletionWait = deletionWait ?? DeletionWait.new,
       super(const WorkspacesState()) {
    load();
  }

  Future<void> load() async {
    if (!_current || state.isMutating) return;
    final epoch = ++_epoch;
    _loading = true;
    _updatedDuringLoad.clear();
    _removedDuringLoad.clear();
    state = state.copyWith(status: WorkspacesStatus.loading);
    try {
      final found = <String, WorkspaceDto>{};
      for (int page = 1; ; page++) {
        final response = await _api.getWorkspacesPage(page: page);
        if (!_current || epoch != _epoch) return;
        if (response.pagination.page != page) {
          throw const ValidationException('Unexpected workspace page.');
        }
        for (final ws in response.data) {
          found[ws.workspaceId] = ws;
        }
        if (page >= response.pagination.totalPages || response.data.isEmpty) {
          break;
        }
      }
      final list = found.values.toList();
      if (!_current || epoch != _epoch) return;
      state = state.copyWith(
        status: WorkspacesStatus.loaded,
        workspaces: List.unmodifiable([
          ..._updatedDuringLoad.values.where(
            (ws) =>
                !list.any((item) => item.workspaceId == ws.workspaceId) &&
                !_removedDuringLoad.contains(ws.workspaceId),
          ),
          ...list
              .where((ws) => !_removedDuringLoad.contains(ws.workspaceId))
              .map((ws) => _updatedDuringLoad[ws.workspaceId] ?? ws),
        ]),
      );
    } on AppException catch (e) {
      if (!_current || epoch != _epoch) return;
      state = state.copyWith(
        status: WorkspacesStatus.error,
        errorMessage: e.message,
      );
    } finally {
      if (epoch == _epoch) {
        _loading = false;
        _updatedDuringLoad.clear();
        _removedDuringLoad.clear();
      }
    }
  }

  Future<WorkspaceDto?> create(String name) => _save(name);
  Future<WorkspaceDto?> rename(String id, String name) => _save(name, id: id);

  Future<WorkspaceDto?> _save(String name, {String? id}) async {
    if (!_current || state.isMutating || state.deletingWorkspaceId != null) {
      return null;
    }
    if (name.trim().isEmpty) {
      state = state.copyWith(errorMessage: 'Enter a workspace name.');
      return null;
    }
    state = state.copyWith(isMutating: true);
    try {
      final ws = id == null
          ? await _api.createWorkspace(name.trim())
          : await _api.updateWorkspace(id, name.trim());
      if (!_current) return null;
      acceptWorkspace(ws);
      onUpdated?.call(ws);
      return ws;
    } on AppException catch (e) {
      if (_current) {
        state = state.copyWith(
          isMutating: false,
          status: _loading ? WorkspacesStatus.loading : WorkspacesStatus.loaded,
          errorMessage: e.message,
        );
      }
      return null;
    }
  }

  void acceptWorkspace(WorkspaceDto ws) {
    if (!_current) return;
    final old = state.workspaces
        .where((w) => w.workspaceId == ws.workspaceId)
        .firstOrNull;
    if (old != null && ws.contactCount == null) {
      ws = WorkspaceDto(
        workspaceId: ws.workspaceId,
        ownerUserId: ws.ownerUserId,
        name: ws.name,
        createdAt: ws.createdAt,
        initials: old.initials,
        contactCount: old.contactCount,
      );
    }
    if (_loading) {
      _updatedDuringLoad[ws.workspaceId] = ws;
      _removedDuringLoad.remove(ws.workspaceId);
    }
    final exists = state.workspaces.any((w) => w.workspaceId == ws.workspaceId);
    state = state.copyWith(
      status: _loading ? WorkspacesStatus.loading : WorkspacesStatus.loaded,
      isMutating: state.deletingWorkspaceId != null && state.isMutating,
      workspaces: List.unmodifiable(
        exists
            ? state.workspaces.map(
                (w) => w.workspaceId == ws.workspaceId ? ws : w,
              )
            : [ws, ...state.workspaces],
      ),
    );
  }

  Future<bool> delete(String workspaceId) async {
    if (!_current ||
        state.isMutating ||
        (state.deletingWorkspaceId != null &&
            state.deletingWorkspaceId != workspaceId)) {
      return false;
    }
    state = state.copyWith(isMutating: true, deletingWorkspaceId: workspaceId);
    try {
      final storage = _storage;
      final credential = await storage?.readCredential();
      if (!_current) return false;
      if (storage != null && credential == null) {
        throw const UnauthorizedException();
      }
      bool current() =>
          _current &&
          (credential == null ||
              storage!.isCredentialRevisionCurrent(credential));
      final wait = _deletionChecks.putIfAbsent(workspaceId, _newDeletionWait);
      final confirmed = await wait.run(
        (cancel) => _api.deleteWorkspace(
          workspaceId,
          cancelToken: cancel,
          credential: credential,
        ),
        isCurrent: current,
      );
      if (!_current) return false;
      if (!confirmed ||
          !current() ||
          (storage != null && await storage.readCredential() != credential)) {
        throw const UnauthorizedException();
      }
      if (!_current) return false;
      _deletionChecks.remove(workspaceId);
      removeWorkspace(workspaceId);
      onDeleted?.call(workspaceId);
      return true;
    } on DeletionWaitExpired {
      if (_current) {
        state = state.copyWith(
          isMutating: false,
          errorMessage:
              'Deletion is not confirmed yet. Automatic waiting stopped after two minutes. Check deletion again.',
        );
      }
      return false;
    } on AppException catch (e) {
      if (_current) {
        state = state.copyWith(
          isMutating: false,
          status: _loading ? WorkspacesStatus.loading : WorkspacesStatus.loaded,
          errorMessage:
              '${e.message} Deletion is not confirmed. Check deletion again.',
        );
      }
      return false;
    }
  }

  void removeWorkspace(String id) {
    if (!_current) return;
    if (_loading) {
      _updatedDuringLoad.remove(id);
      _removedDuringLoad.add(id);
    }
    state = state.copyWith(
      status: _loading ? WorkspacesStatus.loading : WorkspacesStatus.loaded,
      isMutating: false,
      clearDeletion: true,
      workspaces: List.unmodifiable(
        state.workspaces.where((w) => w.workspaceId != id),
      ),
    );
  }

  /// Stops tracking the check locally; the server operation is not cancelled.
  void closeDeletionCheck() {
    if (!_current || state.isMutating) return;
    // The completed window has no live timers. Retain its not-before deadline
    // so closing/reopening this target cannot bypass the server Retry-After.
    state = state.copyWith(clearDeletion: true);
  }

  void closeSession() {
    if (!_current) return;
    _sessionActive = false;
    for (final wait in _deletionChecks.values) {
      wait.stop();
    }
    _deletionChecks.clear();
    _epoch++;
    _loading = false;
    _updatedDuringLoad.clear();
    _removedDuringLoad.clear();
    state = const WorkspacesState(
      status: WorkspacesStatus.error,
      errorMessage: 'Your session changed. Sign in again.',
    );
  }

  @override
  void dispose() {
    _sessionActive = false;
    for (final wait in _deletionChecks.values) {
      wait.stop();
    }
    _deletionChecks.clear();
    super.dispose();
  }

  void clearError() {
    if (_current) state = state.copyWith();
  }
}

// Cheap navigation signal: watching it does not start a workspace request.
final deletedWorkspaceIdsProvider = StateProvider<Set<String>>((ref) {
  void clear() {
    if (ref.controller.state.isNotEmpty) ref.controller.state = const {};
  }

  ref.listen(authNotifierProvider, (_, __) => clear());
  ref.listen(sessionNotifierProvider, (_, __) => clear());
  return const {};
});

final StateNotifierProvider<WorkspacesNotifier, WorkspacesState>
workspacesNotifierProvider =
    StateNotifierProvider<WorkspacesNotifier, WorkspacesState>((ref) {
      final notifier = WorkspacesNotifier(
        ref.read(workspaceApiProvider),
        storage: ref.read(secureStorageProvider),
        onUpdated: (ws) {
          if (ref.exists(workspaceDetailProvider(ws.workspaceId))) {
            ref
                .read(workspaceDetailProvider(ws.workspaceId).notifier)
                .acceptWorkspace(ws);
          }
          if (ref.exists(recordNotifierProvider)) {
            ref
                .read(recordNotifierProvider.notifier)
                .renameWorkspace(ws.workspaceId, ws.name);
          }
        },
        onDeleted: (id) {
          if (ref.exists(batchSessionProvider)) {
            final session = ref.read(batchSessionProvider).asData?.value;
            if (session != null &&
                ref.exists(resultsNotifierProvider(session))) {
              unawaited(
                ref.read(resultsNotifierProvider(session).notifier).refresh(),
              );
            }
          }
          ref
              .read(deletedWorkspaceIdsProvider.notifier)
              .update((ids) => {...ids, id});
          if (ref.exists(workspaceDetailProvider(id))) {
            ref.read(workspaceDetailProvider(id).notifier).closeSession();
          }
          if (ref.exists(recordNotifierProvider)) {
            ref.read(recordNotifierProvider.notifier).workspaceDeleted(id);
          }
        },
      );
      ref.listen(authNotifierProvider, (_, next) {
        notifier.closeSession();
        if (next.status == AuthStatus.success) ref.invalidateSelf();
      });
      ref.listen(sessionNotifierProvider, (_, __) => notifier.closeSession());
      return notifier;
    });

// ─── Single workspace detail ──────────────────────────────────────────────────

enum DetailStatus { loading, loaded, error }

class WorkspaceDetailState {
  final DetailStatus status;
  final WorkspaceDto? workspace;
  final List<ParticipantDto> participants;
  final String? errorMessage;
  final bool isAddingParticipant;
  final bool isUpdatingWorkspace;
  final bool isContactBusy;
  final bool needsContactReconciliation;
  final bool canRetryContactMutation;

  const WorkspaceDetailState({
    this.status = DetailStatus.loading,
    this.workspace,
    this.participants = const [],
    this.errorMessage,
    this.isAddingParticipant = false,
    this.isUpdatingWorkspace = false,
    this.isContactBusy = false,
    this.needsContactReconciliation = false,
    this.canRetryContactMutation = false,
  });

  WorkspaceDetailState copyWith({
    DetailStatus? status,
    WorkspaceDto? workspace,
    List<ParticipantDto>? participants,
    String? errorMessage,
    bool? isAddingParticipant,
    bool? isUpdatingWorkspace,
    bool? isContactBusy,
    bool? needsContactReconciliation,
    bool? canRetryContactMutation,
  }) => WorkspaceDetailState(
    status: status ?? this.status,
    workspace: workspace ?? this.workspace,
    participants: participants ?? this.participants,
    errorMessage: errorMessage,
    isAddingParticipant: isAddingParticipant ?? this.isAddingParticipant,
    isUpdatingWorkspace: isUpdatingWorkspace ?? this.isUpdatingWorkspace,
    isContactBusy: isContactBusy ?? this.isContactBusy,
    needsContactReconciliation:
        needsContactReconciliation ?? this.needsContactReconciliation,
    canRetryContactMutation:
        canRetryContactMutation ?? this.canRetryContactMutation,
  );
}

class WorkspaceDetailNotifier extends StateNotifier<WorkspaceDetailState> {
  final WorkspaceApi _api;
  final String workspaceId;
  final void Function(WorkspaceDto)? onUpdated;
  bool _sessionActive = true;
  bool get _current => mounted && _sessionActive;
  int _loadEpoch = 0;
  bool _loading = false;
  WorkspaceDto? _workspaceDuringLoad;
  _ContactMutation? _pendingContactMutation;
  String? get pendingContactDescription {
    final pending = _pendingContactMutation;
    if (pending == null) return null;
    final action = switch (pending.action) {
      _ContactAction.add => 'Add contact',
      _ContactAction.edit => 'Edit contact',
      _ContactAction.remove => 'Remove contact',
    };
    return '$action ${pending.name} ${pending.email}'.trim();
  }

  String? get errorMessage => mounted ? state.errorMessage : null;

  WorkspaceDetailNotifier(this._api, this.workspaceId, {this.onUpdated})
    : super(const WorkspaceDetailState()) {
    load();
  }

  Future<void> load() async {
    if (!_current || state.isUpdatingWorkspace || state.isContactBusy) return;
    final epoch = ++_loadEpoch;
    _loading = true;
    _workspaceDuringLoad = null;
    state = state.copyWith(status: DetailStatus.loading, errorMessage: null);
    try {
      final ws = await _api.getWorkspace(workspaceId);
      if (!_current || epoch != _loadEpoch) return;
      final participants = await _api.getParticipants(workspaceId);
      if (!_current || epoch != _loadEpoch) return;
      state = state.copyWith(
        status: DetailStatus.loaded,
        workspace: _workspaceDuringLoad ?? ws,
        participants: participants,
      );
    } on AppException catch (e) {
      if (!_current || epoch != _loadEpoch) return;
      state = state.copyWith(
        status: DetailStatus.error,
        errorMessage: e.message,
      );
    } finally {
      if (epoch == _loadEpoch) {
        _loading = false;
        _workspaceDuringLoad = null;
      }
    }
  }

  Future<bool> addParticipant({required String name, required String email}) =>
      _changeContact(
        _ContactMutation(
          _ContactAction.add,
          name: name.trim(),
          email: email.trim(),
        ),
      );

  Future<bool> updateParticipant({
    required String participantId,
    required String name,
    required String email,
  }) => _changeContact(
    _ContactMutation(
      _ContactAction.edit,
      id: participantId,
      name: name.trim(),
      email: email.trim(),
    ),
  );

  Future<bool> deleteParticipant(String participantId) {
    final existing = state.participants
        .where((p) => p.participantId == participantId)
        .firstOrNull;
    return _changeContact(
      _ContactMutation(
        _ContactAction.remove,
        id: participantId,
        name: existing?.name ?? '',
        email: existing?.email ?? '',
      ),
    );
  }

  bool _contactAvailable() => _current && !_loading && !state.isContactBusy;

  Future<bool> _changeContact(
    _ContactMutation mutation, {
    bool retry = false,
  }) async {
    if (!_contactAvailable()) return false;
    if (!retry && _pendingContactMutation != null) {
      state = state.copyWith(
        errorMessage: 'Check the outcome of the previous contact change first.',
      );
      return false;
    }
    if (mutation.action != _ContactAction.remove) {
      if (mutation.name.isEmpty ||
          !RegExp(r'^[^\s@<>]+@[^\s@<>]+$').hasMatch(mutation.email)) {
        state = state.copyWith(
          errorMessage:
              'Enter a name and a valid email address for the contact.',
        );
        return false;
      }
      if (state.participants.any(
        (p) => p.email == mutation.email && p.participantId != mutation.id,
      )) {
        state = state.copyWith(
          errorMessage:
              'A contact with this email already exists in the workspace.',
        );
        return false;
      }
    }
    state = state.copyWith(
      isContactBusy: true,
      isAddingParticipant: mutation.action == _ContactAction.add,
      canRetryContactMutation: false,
    );
    try {
      switch (mutation.action) {
        case _ContactAction.add:
          final contact = await _api.addParticipant(
            workspaceId: workspaceId,
            name: mutation.name,
            email: mutation.email,
          );
          if (!_current) return false;
          _acceptContact(contact);
        case _ContactAction.edit:
          final contact = await _api.updateParticipant(
            workspaceId: workspaceId,
            participantId: mutation.id!,
            name: mutation.name,
            email: mutation.email,
          );
          if (!_current) return false;
          _acceptContact(contact);
        case _ContactAction.remove:
          await _api.deleteParticipant(
            workspaceId: workspaceId,
            participantId: mutation.id!,
          );
          if (!_current) return false;
          state = state.copyWith(
            participants: List.unmodifiable(
              state.participants.where((p) => p.participantId != mutation.id),
            ),
          );
      }
      _pendingContactMutation = null;
      state = state.copyWith(
        isContactBusy: false,
        isAddingParticipant: false,
        needsContactReconciliation: false,
        canRetryContactMutation: false,
      );
      return true;
    } on AppException catch (error) {
      if (!_current) return false;
      final conflict =
          error is ApiFailure && error.kind == ApiFailureKind.conflict;
      final uncertain = retry || _uncertainContactOutcome(error);
      if (uncertain) _pendingContactMutation = mutation;
      state = state.copyWith(
        isContactBusy: false,
        isAddingParticipant: false,
        needsContactReconciliation: uncertain,
        canRetryContactMutation: false,
        errorMessage: uncertain
            ? '${error.message} The outcome is unknown. Check the contact list first.'
            : conflict
            ? 'A contact with this email already exists in the workspace.'
            : error.message,
      );
      return false;
    }
  }

  void _acceptContact(ParticipantDto contact) {
    final exists = state.participants.any(
      (p) => p.participantId == contact.participantId,
    );
    state = state.copyWith(
      participants: List.unmodifiable(
        exists
            ? state.participants.map(
                (p) => p.participantId == contact.participantId ? contact : p,
              )
            : [...state.participants, contact],
      ),
    );
  }

  static bool _uncertainContactOutcome(AppException error) =>
      error is! ApiFailure
      ? error is! ValidationException && error is! UnauthorizedException
      : !{
          ApiFailureKind.badRequest,
          ApiFailureKind.unauthorized,
          ApiFailureKind.forbidden,
          ApiFailureKind.notFound,
          ApiFailureKind.conflict,
          ApiFailureKind.rateLimited,
          ApiFailureKind.transportSecurity,
          ApiFailureKind.requestPolicy,
        }.contains(error.kind);

  /// W06 confirms the durable state before the user can repeat an uncertain write.
  Future<bool> reconcileContactMutation() async {
    final pending = _pendingContactMutation;
    if (pending == null || !_contactAvailable()) return false;
    state = state.copyWith(isContactBusy: true, canRetryContactMutation: false);
    try {
      final contacts = await _api.getParticipants(workspaceId);
      if (!_current || pending != _pendingContactMutation) return false;
      final confirmed = switch (pending.action) {
        _ContactAction.add => contacts.any(
          (p) => p.email == pending.email && p.name == pending.name,
        ),
        _ContactAction.edit => contacts.any(
          (p) =>
              p.participantId == pending.id &&
              p.email == pending.email &&
              p.name == pending.name,
        ),
        _ContactAction.remove => !contacts.any(
          (p) => p.participantId == pending.id,
        ),
      };
      final conflictingContact =
          !confirmed &&
          pending.action != _ContactAction.remove &&
          contacts.any(
            (p) => p.email == pending.email && p.participantId != pending.id,
          );
      final missingTarget =
          pending.action == _ContactAction.edit &&
          !contacts.any((p) => p.participantId == pending.id);
      final unresolved = !confirmed && !conflictingContact && !missingTarget;
      if (!unresolved) _pendingContactMutation = null;
      state = state.copyWith(
        participants: List.unmodifiable(contacts),
        isContactBusy: false,
        isAddingParticipant: false,
        needsContactReconciliation: unresolved,
        canRetryContactMutation: unresolved,
        errorMessage: confirmed
            ? null
            : missingTarget
            ? 'This contact was already removed. The contact list was refreshed.'
            : conflictingContact
            ? 'A contact with this email already exists. Check the contact list before editing.'
            : 'The contact list was refreshed, but the change is still unconfirmed. Check again or retry the same change.',
      );
      return confirmed;
    } on AppException catch (error) {
      if (_current) {
        state = state.copyWith(
          isContactBusy: false,
          canRetryContactMutation: false,
          errorMessage:
              '${error.message} You can retry the change after checking its status.',
        );
      }
      return false;
    }
  }

  Future<bool> retryContactMutation() async {
    final pending = _pendingContactMutation;
    if (pending == null || !state.canRetryContactMutation) return false;
    return _changeContact(pending, retry: true);
  }

  void acceptWorkspace(WorkspaceDto ws) {
    if (!_current || ws.workspaceId != workspaceId) return;
    if (_loading) _workspaceDuringLoad = ws;
    state = state.copyWith(workspace: ws, isUpdatingWorkspace: false);
  }

  Future<bool> updateWorkspace(String name) async {
    if (!_current || state.isUpdatingWorkspace) return false;
    if (name.trim().isEmpty) {
      state = state.copyWith(errorMessage: 'Enter a workspace name.');
      return false;
    }
    state = state.copyWith(isUpdatingWorkspace: true);
    try {
      final updated = await _api.updateWorkspace(workspaceId, name.trim());
      if (!_current) return false;
      acceptWorkspace(updated);
      onUpdated?.call(updated);
      return true;
    } on AppException catch (e) {
      if (_current) {
        state = state.copyWith(
          isUpdatingWorkspace: false,
          errorMessage: e.message,
        );
      }
      return false;
    }
  }

  void closeSession() {
    if (!_current) return;
    _sessionActive = false;
    _loadEpoch++;
    _loading = false;
    _workspaceDuringLoad = null;
    _pendingContactMutation = null;
    state = const WorkspaceDetailState(
      status: DetailStatus.error,
      errorMessage: 'Your session changed. Sign in again.',
    );
  }

  void clearError() {
    if (_current) state = state.copyWith(errorMessage: null);
  }
}

final StateNotifierProviderFamily<
  WorkspaceDetailNotifier,
  WorkspaceDetailState,
  String
>
workspaceDetailProvider =
    StateNotifierProvider.family<
      WorkspaceDetailNotifier,
      WorkspaceDetailState,
      String
    >((ref, workspaceId) {
      final notifier = WorkspaceDetailNotifier(
        ref.read(workspaceApiProvider),
        workspaceId,
        onUpdated: (ws) {
          if (ref.exists(workspacesNotifierProvider)) {
            ref.read(workspacesNotifierProvider.notifier).acceptWorkspace(ws);
          }
          if (ref.exists(recordNotifierProvider)) {
            ref
                .read(recordNotifierProvider.notifier)
                .renameWorkspace(ws.workspaceId, ws.name);
          }
        },
      );
      ref.listen(authNotifierProvider, (_, next) {
        notifier.closeSession();
        if (next.status == AuthStatus.success) ref.invalidateSelf();
      });
      ref.listen(sessionNotifierProvider, (_, __) => notifier.closeSession());
      return notifier;
    });

enum _ContactAction { add, edit, remove }

class _ContactMutation {
  const _ContactMutation(
    this.action, {
    this.id,
    this.name = '',
    this.email = '',
  });
  final _ContactAction action;
  final String? id;
  final String name, email;
}
