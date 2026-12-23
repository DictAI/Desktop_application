import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../../../core/error/app_exception.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/audio_capture.dart';
import '../data/dto/upload_accepted_dto.dart';
import '../data/dto/upload_options.dart';
import '../data/linux_audio_capture.dart';
import '../data/ios_audio_capture.dart';
import '../data/macos_audio_capture.dart';
import '../data/microphone_capture.dart';

enum RecordStatus {
  idle,
  starting,
  recording,
  paused,
  preparing,
  uploading,
  accepted,
  error,
}

class RecordState {
  const RecordState({
    this.status = RecordStatus.idle,
    this.anonymous = true,
    this.captureSystemAudio = false,
    this.selectedWorkspaceId,
    this.selectedWorkspaceName,
    this.errorMessage,
    this.uploadProgress,
    this.inputDevices = const [],
    this.selectedDevice,
    this.language = UploadLanguage.auto,
    this.mixed = false,
    this.accepted,
    this.canRetryUpload = false,
    this.discardPending = false,
    this.recordingUpload = false,
  });

  final RecordStatus status;
  final bool anonymous;
  final bool captureSystemAudio;
  final String? selectedWorkspaceId, selectedWorkspaceName, errorMessage;
  final double? uploadProgress;
  final List<InputDevice> inputDevices;
  final InputDevice? selectedDevice;
  final UploadLanguage language;
  final bool mixed;
  final UploadAcceptedDto? accepted;
  final bool canRetryUpload;
  // A failed deletion still owns its source; only an explicit retry may clear it.
  final bool discardPending;
  final bool recordingUpload;

  bool get isActive =>
      status == RecordStatus.recording || status == RecordStatus.paused;
  bool get controlsLocked =>
      discardPending ||
      isActive ||
      switch (status) {
        RecordStatus.starting ||
        RecordStatus.preparing ||
        RecordStatus.uploading => true,
        _ => false,
      };

  RecordState copyWith({
    RecordStatus? status,
    bool? anonymous,
    bool? captureSystemAudio,
    String? selectedWorkspaceId,
    String? selectedWorkspaceName,
    String? errorMessage,
    double? uploadProgress,
    List<InputDevice>? inputDevices,
    InputDevice? selectedDevice,
    UploadLanguage? language,
    bool? mixed,
    UploadAcceptedDto? accepted,
    bool? canRetryUpload,
    bool? discardPending,
    bool? recordingUpload,
    bool clearDevice = false,
    bool clearWorkspace = false,
    bool clearError = false,
    bool clearUpload = false,
  }) => RecordState(
    status: status ?? this.status,
    anonymous: anonymous ?? this.anonymous,
    captureSystemAudio: captureSystemAudio ?? this.captureSystemAudio,
    selectedWorkspaceId: clearWorkspace
        ? null
        : selectedWorkspaceId ?? this.selectedWorkspaceId,
    selectedWorkspaceName: clearWorkspace
        ? null
        : selectedWorkspaceName ?? this.selectedWorkspaceName,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    uploadProgress: clearUpload ? null : uploadProgress ?? this.uploadProgress,
    inputDevices: inputDevices ?? this.inputDevices,
    selectedDevice: clearDevice ? null : selectedDevice ?? this.selectedDevice,
    language: language ?? this.language,
    mixed: mixed ?? this.mixed,
    accepted: clearUpload ? null : accepted ?? this.accepted,
    canRetryUpload:
        canRetryUpload ?? (clearUpload ? false : this.canRetryUpload),
    discardPending: discardPending ?? this.discardPending,
    recordingUpload: recordingUpload ?? this.recordingUpload,
  );
}

typedef RecordCaptureFactory = AudioCapture Function(bool captureSystemAudio);

final recordCaptureFactoryProvider = Provider<RecordCaptureFactory>(
  (ref) => (system) {
    if (Platform.isIOS) {
      if (system) {
        throw const ValidationException(
          'Only microphone recording is available on iPhone.',
        );
      }
      return IosAudioCapture();
    }
    if (Platform.isLinux) return LinuxAudioCapture(captureSystemAudio: system);
    if (Platform.isMacOS) {
      return system ? MacosAudioCapture() : MicrophoneCapture();
    }
    throw const ValidationException(
      'Recording is unavailable on this platform.',
    );
  },
);

class RecordNotifier extends StateNotifier<RecordState> {
  RecordNotifier({
    required RecordCaptureFactory captureFactory,
    required Future<BatchSession> Function() session,
  }) : _captureFactory = captureFactory,
       _openSession = session,
       super(const RecordState());

  final RecordCaptureFactory _captureFactory;
  final Future<BatchSession> Function() _openSession;
  final _random = Random.secure();
  AudioCapture? _capture;
  StreamSubscription<CaptureEvent>? _captureEvents;
  Future<void>? _releasing;
  UploadOptions? _recordingOptions;
  BatchSession? _session;
  String? _pendingUploadId;
  ({File file, UploadOptions options, Set<String> paths})? _unpreparedRecording;
  int _generation = 0;
  Future<void>? _pauseTransition;
  Future<bool>? _discarding;
  final _discardSources = <String>{};
  bool _refreshingDevices = false;
  final _ownedSources = <String>{};
  Future<void>? _revokingCapture;
  Future<Object?>? _preparingCopy;

  bool get hasActiveOperation => state.controlsLocked || hasUnpreparedRecording;
  bool get hasUnpreparedRecording =>
      state.status == RecordStatus.error &&
      _unpreparedRecording != null;
  bool get supportsPause => _capture?.supportsPause ?? false;
  UploadOptions? get recordingIdentity =>
      _recordingOptions ?? _unpreparedRecording?.options;
  int get recordingRevision => _generation;
  bool get canDiscard =>
      recordingIdentity != null &&
      (hasUnpreparedRecording ||
          state.isActive ||
          state.discardPending && state.status == RecordStatus.error);

  bool _current(int generation) => mounted && _generation == generation;

  bool _currentSession(int generation, BatchSession session) {
    if (!_current(generation)) return false;
    if (!session.isCurrent) throw const UnauthorizedException();
    return true;
  }

  Future<void> refreshDevices() async {
    if (_refreshingDevices || hasActiveOperation) return;
    _refreshingDevices = true;
    final generation = _generation;
    AudioCapture? probe;
    try {
      probe = _captureFactory(false);
      final devices = await probe.listInputDevices();
      if (!_current(generation) || hasActiveOperation) return;
      final selected = state.selectedDevice;
      final sameDevice = devices
          .where((device) => device.id == selected?.id)
          .firstOrNull;
      state = state.copyWith(
        inputDevices: devices,
        selectedDevice: sameDevice,
        clearDevice: sameDevice == null,
      );
    } on AppException catch (error) {
      if (_current(generation) && !hasActiveOperation) {
        setWorkspaceContextError(error.message);
      }
    } finally {
      try {
        await probe?.dispose();
      } on AppException catch (error) {
        if (_current(generation) && !hasActiveOperation) {
          setWorkspaceContextError(error.message);
        }
      } finally {
        _refreshingDevices = false;
      }
    }
  }

  void selectDevice(InputDevice? device) {
    if (hasActiveOperation) return;
    state = state.copyWith(selectedDevice: device, clearDevice: device == null);
  }

  void setCaptureSystemAudio(bool value) {
    if (hasActiveOperation) return;
    state = state.copyWith(captureSystemAudio: value);
  }

  void setLanguage(UploadLanguage language) {
    if (hasActiveOperation) return;
    state = state.copyWith(
      language: language,
      mixed: language == UploadLanguage.auto && state.mixed,
    );
  }

  /// An exclusive choice in the record screen; Auto explicitly clears Mixed.
  void selectSpeechMode(UploadLanguage language, bool mixed) {
    if (hasActiveOperation) return;
    state = state.copyWith(
      language: mixed ? UploadLanguage.auto : language,
      mixed: mixed,
    );
  }

  void setMixed(bool mixed) {
    if (hasActiveOperation) return;
    state = state.copyWith(
      mixed: mixed,
      language: mixed ? UploadLanguage.auto : null,
    );
  }

  void setAnonymous(bool value) {
    if (hasActiveOperation || state.anonymous == value) return;
    _pendingUploadId = null;
    _unpreparedRecording = null;
    state = state.copyWith(
      anonymous: value,
      status: RecordStatus.idle,
      clearError: true,
      clearUpload: true,
    );
  }

  bool selectWorkspace(String id, String name) {
    if (hasActiveOperation) return false;
    final modeChanged = state.anonymous || state.selectedWorkspaceId != id;
    if (modeChanged) {
      _pendingUploadId = null;
      _unpreparedRecording = null;
    }
    state = state.copyWith(
      anonymous: false,
      status: modeChanged ? RecordStatus.idle : null,
      selectedWorkspaceId: id,
      selectedWorkspaceName: name,
      clearError: true,
      clearUpload: modeChanged,
    );
    return true;
  }

  void renameWorkspace(String id, String name) {
    if (state.selectedWorkspaceId == id) {
      state = state.copyWith(selectedWorkspaceName: name);
    }
  }

  void workspaceDeleted(String id) {
    if (state.selectedWorkspaceId != id) return;
    if (state.anonymous) {
      state = state.copyWith(clearWorkspace: true);
    } else if (hasActiveOperation) {
      state = state.copyWith(
        clearWorkspace: true,
        errorMessage:
            'The workspace was deleted. The current operation was kept.',
      );
    } else {
      clearWorkspace();
    }
  }

  void setWorkspaceContextError(String message) =>
      state = state.copyWith(errorMessage: message);

  void clearWorkspace() {
    if (hasActiveOperation) return;
    if (!state.anonymous) setAnonymous(true);
    state = state.copyWith(
      anonymous: true,
      clearWorkspace: true,
      clearError: true,
    );
  }

  UploadOptions _options(
    UploadSource source, {
    UploadLanguage? language,
    bool? mixed,
  }) => UploadOptions(
    anonymous: state.anonymous,
    workspaceId: state.anonymous ? null : state.selectedWorkspaceId,
    idempotencyKey: List.generate(
      16,
      (_) => _random.nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join(),
    source: source,
    language: language ?? state.language,
    mixed: mixed ?? state.mixed,
  );

  Future<void> startRecording() async {
    if (hasActiveOperation) return;
    final generation = ++_generation;
    _pendingUploadId = null;
    _unpreparedRecording = null;
    final device = state.selectedDevice;
    final system = state.captureSystemAudio;
    state = state.copyWith(
      status: RecordStatus.starting,
      recordingUpload: false,
      clearError: true,
      clearUpload: true,
    );
    try {
      final options = _options(
        RecordingUploadSource(
          microphoneDeviceId: device?.id,
          captureSystemAudio: system,
        ),
      );
      final session = await _openSession();
      if (!_currentSession(generation, session)) return;
      _session = session;
      await _revokingCapture;
      await _releaseCapture();
      if (!_currentSession(generation, session)) return;
      final capture = _captureFactory(system);
      _capture = capture;
      _recordingOptions = options;
      if (capture is AudioCaptureEvents) {
        _captureEvents = (capture as AudioCaptureEvents).captureEvents.listen((
          event,
        ) {
          if (!_current(generation) || !identical(_capture, capture)) return;
          if (state.discardPending) return;
          if (event.status == CaptureStatus.failed) {
            _fail(
              generation,
              ServerException(
                event.message ??
                    'Recording was interrupted. The available WAV file was kept.',
              ),
            );
            unawaited(_cleanupCapture());
          } else if (event.status == CaptureStatus.recording ||
              event.status == CaptureStatus.paused) {
            if (state.status != RecordStatus.starting && !state.isActive) {
              return;
            }
            state = state.copyWith(
              status: event.status == CaptureStatus.paused
                  ? RecordStatus.paused
                  : RecordStatus.recording,
              errorMessage: event.message,
              clearError: event.message == null,
            );
          }
        });
      }
      await capture.start(device: device);
      if (!_current(generation)) {
        await _revokeCapture(capture);
        return;
      }
      if (!_currentSession(generation, session)) return;
      if (capture.status != CaptureStatus.recording &&
          capture.status != CaptureStatus.paused) {
        throw const ServerException(
          'The microphone stopped. The available WAV file was kept.',
        );
      }
      state = state.copyWith(
        status: capture.status == CaptureStatus.paused
            ? RecordStatus.paused
            : RecordStatus.recording,
      );
    } on AppException catch (error) {
      if (!_current(generation)) return;
      await _cleanupCapture();
      _fail(generation, error);
    }
  }

  Future<void> togglePause() {
    final capture = _capture;
    if (_pauseTransition != null ||
        state.discardPending ||
        !state.isActive ||
        capture == null ||
        !capture.supportsPause) {
      return Future.value();
    }
    return _pauseTransition = _togglePause(capture);
  }

  Future<void> _togglePause(AudioCapture capture) async {
    final generation = _generation;
    try {
      final resuming = state.status == RecordStatus.paused;
      if (resuming) {
        await capture.resume();
      } else {
        await capture.pause();
      }
      if (_current(generation)) {
        if (!identical(_capture, capture) ||
            (capture.status != CaptureStatus.recording &&
                capture.status != CaptureStatus.paused)) {
          throw const ServerException(
            'The microphone stopped. The available WAV file was kept.',
          );
        }
        state = state.copyWith(
          status: capture.status == CaptureStatus.paused
              ? RecordStatus.paused
              : RecordStatus.recording,
          clearError: capture.status == CaptureStatus.recording,
        );
      }
    } on AppException catch (error) {
      if (!_current(generation)) return;
      if (state.discardPending) return;
      if (capture.status == CaptureStatus.paused) {
        state = state.copyWith(
          status: RecordStatus.paused,
          errorMessage: error.message,
        );
        return;
      }
      await _cleanupCapture();
      _fail(generation, error);
    } finally {
      if (_current(generation)) _pauseTransition = null;
    }
  }

  Future<void> finishRecording({required bool confirmed}) async {
    final capture = _capture;
    final options = _recordingOptions;
    final session = _session;
    if (!confirmed ||
        state.discardPending ||
        !state.isActive ||
        capture == null ||
        options == null ||
        session == null) {
      return;
    }
    final generation = _generation;
    final pause = _pauseTransition;
    if (pause != null) {
      await pause;
      if (!_current(generation) ||
          state.discardPending ||
          !identical(_recordingOptions, options) ||
          !state.isActive) {
        return;
      }
    }
    _recordingOptions = null;
    state = state.copyWith(
      status: RecordStatus.preparing,
      recordingUpload: true,
      clearError: true,
    );
    try {
      if (!_currentSession(generation, session)) return;
      final file = await capture.finish(confirmed: true);
      if (file != null) _ownedSources.add(file.path);
      if (!_current(generation)) {
        await _revokeCapture(capture);
        return;
      }
      if (file != null) {
        final paths = {file.path, ..._capturePaths(capture)};
        _ownedSources.addAll(paths);
        _unpreparedRecording = (file: file, options: options, paths: paths);
      }
      await _releaseCapture();
      if (!_currentSession(generation, session)) return;
      if (file == null) {
        throw const ValidationException('Could not finish the WAV recording.');
      }
      await _prepareAndSend(file, options, session, generation, appOwned: true);
    } on AppException catch (error) {
      if (!_current(generation)) return;
      await _cleanupCapture();
      _fail(generation, error);
    }
  }

  /// Allows callers to send from a settled pause.
  Future<void> sendPausedRecording() async {
    if (state.status != RecordStatus.paused || _pauseTransition != null) return;
    await finishRecording(confirmed: true);
  }

  /// Stops writing before deleting this capture's source. No journal or POST is
  /// involved. On failure we retain ownership and block new work until retry.
  Future<bool> discardRecording({required bool confirmed}) {
    if (!confirmed) return Future.value(false);
    if (_discarding != null) return _discarding!;
    if (!canDiscard) return Future.value(false);
    final work = _discardRecording();
    _discarding = work;
    work.whenComplete(() {
      if (identical(_discarding, work)) _discarding = null;
    });
    return work;
  }

  Future<bool> _discardRecording() async {
    final generation = _generation;
    final identity = recordingIdentity;
    final capture = _capture;
    final session = _session;
    if (identity?.source is! RecordingUploadSource || session == null) {
      return false;
    }
    _discardSources.addAll(_capturePaths(capture));
    if (_unpreparedRecording case final draft?) {
      _discardSources.addAll(draft.paths);
    }
    // Reserve the operation before waiting for a pause/resume callback.
    state = state.copyWith(discardPending: true, clearError: true);
    try {
      await _pauseTransition;
      if (!_current(generation) || !identical(identity, recordingIdentity)) {
        return false;
      }
      state = state.copyWith(status: RecordStatus.preparing);
      await _releaseCapture();
      if (!_current(generation)) return false;
      // Native disposal can reveal a path after it acknowledges the stop.
      _discardSources.addAll(_capturePaths(capture));
      if (_discardSources.isEmpty) {
        throw const ServerException(
          'Could not identify the recording file to delete.',
        );
      }
      // Only delete the explicit files owned by this capture.
      for (final path in _discardSources.toList()) {
        final type = await FileSystemEntity.type(path, followLinks: false);
        if (type != FileSystemEntityType.notFound) {
          if (type != FileSystemEntityType.file) {
            throw const ServerException(
              'Could not safely delete the recording file.',
            );
          }
          await File(path).delete();
        }
        _ownedSources.remove(path);
      }
      if (!_currentSession(generation, session) ||
          !identical(identity, recordingIdentity)) {
        return false;
      }
      _recordingOptions = null;
      _discardSources.clear();
      _unpreparedRecording = null;
      _pendingUploadId = null;
      state = state.copyWith(
        status: RecordStatus.idle,
        discardPending: false,
        recordingUpload: false,
        clearError: true,
        clearUpload: true,
      );
      return true;
    } on Object catch (error) {
      if (_current(generation) && identical(identity, recordingIdentity)) {
        state = state.copyWith(
          status: RecordStatus.error,
          discardPending: true,
          errorMessage: error is AppException
              ? error.message
              : 'Could not delete the recording. Try again.',
        );
      }
      return false;
    }
  }

  Future<void> uploadFile(
    File file, {
    UploadLanguage? language,
    bool? mixed,
  }) async {
    if (hasActiveOperation) return;
    final generation = ++_generation;
    _pendingUploadId = null;
    _unpreparedRecording = null;
    state = state.copyWith(
      status: RecordStatus.preparing,
      recordingUpload: false,
      clearError: true,
      clearUpload: true,
    );
    try {
      final options = _options(
        const ImportedWavUploadSource(),
        language: language,
        mixed: mixed,
      );
      final session = await _openSession();
      if (!_currentSession(generation, session)) return;
      _session = session;
      await _prepareAndSend(
        file,
        options,
        session,
        generation,
        appOwned: false,
      );
    } on AppException catch (error) {
      _fail(generation, error);
    }
  }

  Future<void> _prepareAndSend(
    File file,
    UploadOptions options,
    BatchSession session,
    int generation, {
    required bool appOwned,
  }) async {
    // prepare validates the exact copied WAV and commits the receipt before POST.
    if (appOwned) _ownedSources.add(file.path);
    final preparing = session.uploads.prepare(source: file, options: options);
    _preparingCopy = preparing;
    final pending = await preparing.whenComplete(() {
      if (identical(_preparingCopy, preparing)) _preparingCopy = null;
    });
    if (!_currentSession(generation, session)) return;
    _pendingUploadId = pending.localId;
    if (appOwned) {
      final paths = {file.path, ...?_unpreparedRecording?.paths};
      _unpreparedRecording = null;
      for (final path in paths) {
        await _deleteOwnedSource(path);
      }
      if (!_currentSession(generation, session)) return;
    }
    await _send(session, pending.localId, generation);
  }

  Future<void> _send(BatchSession session, String id, int generation) async {
    state = state.copyWith(
      status: RecordStatus.uploading,
      clearError: true,
      clearUpload: true,
    );
    final entry = await session.submit(
      id,
      onSendProgress: (sent, total) {
        if (_current(generation) && session.isCurrent && total > 0) {
          state = state.copyWith(
            uploadProgress: (sent / total).clamp(0.0, 1.0),
          );
        }
      },
    );
    if (!_currentSession(generation, session)) return;
    _pendingUploadId = null;
    state = state.copyWith(
      status: RecordStatus.accepted,
      accepted: entry.accepted,
    );
  }

  Future<void> retryUpload() async {
    final session = _session;
    final id = _pendingUploadId;
    final unprepared = _unpreparedRecording;
    if (state.controlsLocked ||
        !state.canRetryUpload ||
        (id == null && unprepared == null) ||
        session == null ||
        !session.isCurrent) {
      return;
    }
    final generation = ++_generation;
    try {
      if (id != null) {
        await _send(session, id, generation);
      } else if (unprepared != null) {
        state = state.copyWith(
          status: RecordStatus.preparing,
          clearError: true,
        );
        await _releaseCapture();
        if (!_currentSession(generation, session)) return;
        await _prepareAndSend(
          unprepared.file,
          unprepared.options,
          session,
          generation,
          appOwned: true,
        );
      }
    } on AppException catch (error) {
      _fail(generation, error);
    }
  }

  void _fail(int generation, AppException error) {
    if (!_current(generation)) return;
    _recordingOptions = null;
    state = state.copyWith(
      status: RecordStatus.error,
      errorMessage: error.message,
      canRetryUpload:
          (_unpreparedRecording != null && error is ServerException) ||
          (_pendingUploadId != null &&
              (error is ServerException ||
                  error is ApiFailure &&
                      error.actions.contains(
                        ApiRecoveryAction.replaySameUpload,
                      ))),
    );
  }

  void reset() {
    if (hasActiveOperation) {
      state = state.copyWith(clearError: true);
      return;
    }
    _pendingUploadId = null;
    _unpreparedRecording = null;
    state = state.copyWith(
      status: RecordStatus.idle,
      clearError: true,
      clearUpload: true,
    );
  }

  Iterable<String> _capturePaths(AudioCapture? capture) sync* {
    if (capture is MultiTrackAudioCapture) {
      yield* (capture as MultiTrackAudioCapture).ownedTrackPaths.where(
        (path) => path.isNotEmpty,
      );
    } else if (capture?.sourcePath case final path? when path.isNotEmpty) {
      yield path;
    }
  }

  Future<void> _releaseCapture() {
    final capture = _capture;
    if (capture == null) return Future.value();
    _ownedSources.addAll(_capturePaths(capture));
    final events = _captureEvents;
    _captureEvents = null;
    return _releasing ??=
        Future<void>.sync(() async {
              await events?.cancel();
              await capture.dispose();
              _ownedSources.addAll(_capturePaths(capture));
            })
            .then((_) {
              if (identical(_capture, capture)) _capture = null;
            })
            .whenComplete(() => _releasing = null);
  }

  Future<void> _cleanupCapture() async {
    try {
      await _releaseCapture();
    } on AppException {
      // Keep a failed handle for another explicit cleanup attempt before Start.
    }
  }

  Future<void> _deleteOwnedSource(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.file) {
        await File(path).delete();
        _ownedSources.remove(path);
      } else if (type == FileSystemEntityType.notFound) {
        _ownedSources.remove(path);
      }
    } on FileSystemException {
      // Keep only the exact owned path for another cleanup attempt. Never
      // recurse into a parent or follow an unexpected link/directory.
    }
  }

  Future<void> _revokeCapture(AudioCapture? capture) {
    _ownedSources.addAll(_capturePaths(capture));
    if (_revokingCapture case final pending?) return pending;
    final work = () async {
      // Native release waits for a pending permission/start/finish callback.
      // Only after this acknowledgement may its source be removed safely.
      await _releaseCapture();
      _ownedSources.addAll(_capturePaths(capture));
      try {
        await _preparingCopy;
      } catch (_) {
        // A cancelled prepare removes its private staging in its finally.
      }
      for (final owned in _ownedSources.toList()) {
        await _deleteOwnedSource(owned);
      }
    }();
    _revokingCapture = work;
    work.then(
      (_) {
        if (identical(_revokingCapture, work)) _revokingCapture = null;
      },
      onError: (Object _) {
        if (identical(_revokingCapture, work)) _revokingCapture = null;
      },
    );
    return work;
  }

  void _invalidateSession() {
    final capture = _capture;
    _ownedSources.addAll(_discardSources);
    _generation++;
    _session = null;
    _pendingUploadId = null;
    _unpreparedRecording = null;
    _recordingOptions = null;
    _pauseTransition = null;
    _discardSources.clear();
    state = RecordState(inputDevices: state.inputDevices);
    unawaited(_revokeCapture(capture).catchError((Object _) {}));
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_revokeCapture(_capture).catchError((Object _) {}));
    super.dispose();
  }
}

final recordNotifierProvider =
    StateNotifierProvider<RecordNotifier, RecordState>((ref) {
      final notifier = RecordNotifier(
        captureFactory: ref.read(recordCaptureFactoryProvider),
        session: () => ref.read(batchSessionProvider.future),
      );
      ref.listen(
        authNotifierProvider,
        (_, __) => notifier._invalidateSession(),
      );
      ref.listen(
        sessionNotifierProvider,
        (_, __) => notifier._invalidateSession(),
      );
      return notifier;
    });
