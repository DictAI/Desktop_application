import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../results/presentation/result_detail_screen.dart';
import 'package:record/record.dart' show InputDevice;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/shell/system_notice.dart';
import '../../workspace/presentation/workspace_notifier.dart';
import '../../workspace/presentation/workspaces_screen.dart';
import '../../workspace/data/dto/workspace_dto.dart';
import 'record_button.dart';
import 'record_exit_guard.dart';
import 'record_notifier.dart';
import 'upload_modal.dart';

class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({super.key, this.workspaceId, this.workspace});
  final String? workspaceId;
  final WorkspaceDto? workspace;

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  final _elapsed = Stopwatch();
  Timer? _elapsedRefresh;
  ProviderSubscription<RecordState>? _recordingSubscription;

  @override
  void initState() {
    super.initState();
    _scheduleWorkspaceContext();
    _recordingSubscription = ref.listenManual<RecordState>(
      recordNotifierProvider,
      _syncElapsed,
      fireImmediately: true,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Theme.of(context).platform != TargetPlatform.iOS) {
        ref.read(recordNotifierProvider.notifier).refreshDevices();
      }
    });
  }

  void _syncElapsed(RecordState? previous, RecordState next) {
    if (next.status == RecordStatus.starting &&
        previous?.status != RecordStatus.starting) {
      _elapsed.reset();
    }
    if (next.status == RecordStatus.recording) {
      _elapsed.start();
      _elapsedRefresh ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _elapsed.stop();
      _elapsedRefresh?.cancel();
      _elapsedRefresh = null;
    }
  }

  @override
  void dispose() {
    _recordingSubscription?.close();
    _elapsedRefresh?.cancel();
    _elapsed.stop();
    super.dispose();
  }

  String get _elapsedLabel {
    final seconds = _elapsed.elapsed.inSeconds;
    final minutes = (seconds ~/ 60 % 60).toString().padLeft(2, '0');
    final remainder = (seconds % 60).toString().padLeft(2, '0');
    return seconds < 3600
        ? '$minutes:$remainder'
        : '${seconds ~/ 3600}:$minutes:$remainder';
  }

  @override
  void didUpdateWidget(covariant RecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId ||
        oldWidget.workspace != widget.workspace) {
      _scheduleWorkspaceContext();
    }
  }

  void _scheduleWorkspaceContext() {
    final id = widget.workspaceId;
    final workspace = widget.workspace;
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          id != widget.workspaceId ||
          workspace != widget.workspace) {
        return;
      }
      final notifier = ref.read(recordNotifierProvider.notifier);
      if (notifier.hasActiveOperation) {
        notifier.setWorkspaceContextError(
          'Finish the current recording or upload first. Your selected workspace has not changed.',
        );
        return;
      }
      if (!RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(id) ||
          workspace == null ||
          workspace.workspaceId != id) {
        notifier.setWorkspaceContextError(
          'Could not verify the workspace. Open it and select New recording.',
        );
        return;
      }
      notifier.selectWorkspace(id, workspace.name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(recordNotifierProvider);
    final notifier = ref.read(recordNotifierProvider.notifier);
    final notices = SystemNoticeHost.of(context);
    final locked = state.controlsLocked;
    final canRecord =
        !locked && (state.anonymous || state.selectedWorkspaceId != null);

    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: narrow || ios ? 16 : 0,
        vertical: narrow || ios ? 20 : 40,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _AnonymousToggle(
                value: state.anonymous,
                onChanged: locked ? null : notifier.setAnonymous,
              ),
              const SizedBox(height: 28),

              RecordButton(
                status: state.status,
                onTap: state.isActive
                    ? ios
                          ? notifier.supportsPause && !state.discardPending
                                ? notifier.togglePause
                                : null
                          : () => ref
                                .read(recordExitGuardProvider)
                                .confirmFinish(context)
                    : canRecord
                    ? notifier.startRecording
                    : null,
              ),
              const SizedBox(height: 4),
              Visibility(
                visible: state.isActive,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                child: Semantics(
                  label: 'Active recording time',
                  value: _elapsedLabel,
                  child: ExcludeSemantics(
                    child: Text(
                      _elapsedLabel,
                      key: state.isActive ? const Key('record-elapsed') : null,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 28,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (state.discardPending)
                Text(
                  state.status == RecordStatus.error
                      ? 'Retry deleting recording'
                      : 'Deleting recording…',
                  textAlign: TextAlign.center,
                )
              else
                _RecordStatusWidget(status: state.status),
              if (state.status == RecordStatus.paused ||
                  state.discardPending) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (!state.discardPending)
                      GlassAction(
                        key: const Key('send-paused-recording'),
                        onPressed: notifier.sendPausedRecording,
                        highlight: AppColors.accent,
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.send_rounded, size: 18),
                            SizedBox(width: 8),
                            Text('Send'),
                          ],
                        ),
                      ),
                    GlassAction(
                      key: const Key('discard-paused-recording'),
                      compact: true,
                      semanticLabel: 'Delete recording',
                      onPressed: notifier.canDiscard
                          ? () => ref
                                .read(recordExitGuardProvider)
                                .confirmDiscard(context)
                          : null,
                      child: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ],
              if (!ios && state.isActive && notifier.supportsPause) ...[
                const SizedBox(height: 12),
                Center(
                  child: GlassAction(
                    onPressed: notifier.togglePause,
                    child: Text(
                      state.status == RecordStatus.paused ? 'Resume' : 'Pause',
                    ),
                  ),
                ),
              ],
              if (notices == null &&
                  state.isActive &&
                  state.errorMessage != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: _ErrorBanner(
                    message: state.errorMessage!,
                    onDismiss: notifier.reset,
                  ),
                ),
              ],
              const SizedBox(height: 24),

              if (!ios) ...[
                IgnorePointer(
                  ignoring: locked,
                  child: _DeviceSelector(
                    devices: state.inputDevices,
                    selected: state.selectedDevice,
                    onSelect: notifier.selectDevice,
                    onRefresh: notifier.refreshDevices,
                  ),
                ),
                const SizedBox(height: 16),

                IgnorePointer(
                  ignoring: locked,
                  child: _SystemAudioCheckbox(
                    value: state.captureSystemAudio,
                    onChanged: notifier.setCaptureSystemAudio,
                  ),
                ),
                const SizedBox(height: 24),
              ],

              AnimatedOpacity(
                opacity: state.anonymous ? 0.3 : 1.0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: state.anonymous || locked,
                  child: _WorkspaceSelector(
                    enabled: !state.anonymous && !locked,
                    selectedId: state.selectedWorkspaceId,
                    selectedName: state.selectedWorkspaceName,
                    onSelect: notifier.selectWorkspace,
                    onClear: notifier.clearWorkspace,
                  ),
                ),
              ),

              const SizedBox(height: 12),
              SizedBox(
                width: 360,
                child: UploadLanguageControls(
                  language: state.language,
                  mixed: state.mixed,
                  onLanguage: locked ? null : notifier.setLanguage,
                  onMixed: locked ? null : notifier.setMixed,
                ),
              ),

              const SizedBox(height: 32),

              if (state.anonymous || state.selectedWorkspaceId != null)
                _UploadAudioButton(
                  onTap: locked ? null : () => _showUploadModal(context),
                  isUploading: state.status == RecordStatus.uploading,
                ),

              if (state.status == RecordStatus.uploading) ...[
                const SizedBox(height: 20),
                _UploadProgressBar(progress: state.uploadProgress),
              ],

              if (state.status == RecordStatus.accepted) ...[
                const SizedBox(height: 20),
                if (notices == null) _UploadSuccess(onReset: notifier.reset),
                if (state.accepted case final accepted?)
                  OutlinedButton.icon(
                    onPressed: () => context.go(
                      resultDetailLocation(
                        accepted.audioId,
                        jobId: accepted.jobId,
                      ),
                    ),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Open result'),
                  ),
              ],
              if (state.canRetryUpload)
                TextButton(
                  onPressed: locked ? null : notifier.retryUpload,
                  child: const Text('Retry saved upload'),
                ),

              if (notices == null &&
                  !state.isActive &&
                  state.errorMessage != null) ...[
                const SizedBox(height: 20),
                _ErrorBanner(
                  message: state.errorMessage!,
                  onDismiss: notifier.reset,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showUploadModal(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (_) => const UploadModal(),
    );
  }
}

// Тумблер анонимного режима

class _AnonymousToggle extends StatelessWidget {
  const _AnonymousToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    key: const Key('anonymous-recording-toggle'),
    toggled: value,
    child: GlassAction(
      onPressed: onChanged == null ? null : () => onChanged!(!value),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No workspace',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 3),
                Text(
                  'Only you can see this recording and its results',
                  style: TextStyle(fontSize: 12, color: Color(0xFFC6C1D8)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 48,
            child: GlassSurface(
              height: 28,
              highlight: value ? AppColors.success : null,
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeInOutCubic,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: SizedBox(
                    width: 21,
                    child: GlassSurface(
                      height: 21,
                      highlight: value
                          ? Color.alphaBlend(Colors.white24, AppColors.success)
                          : null,
                      child: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// Статус под кнопкой

class _RecordStatusWidget extends StatelessWidget {
  final RecordStatus status;
  const _RecordStatusWidget({required this.status});

  @override
  Widget build(BuildContext context) {
    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final (label, sub) = switch (status) {
      RecordStatus.recording => (
        'Recording...',
        ios ? 'Tap to pause' : 'Tap stop to finish',
      ),
      RecordStatus.paused => (
        'Paused',
        'Resume recording or send it for processing',
      ),
      RecordStatus.uploading => ('Uploading...', ''),
      RecordStatus.starting => ('Preparing recording…', ''),
      RecordStatus.preparing => ('Preparing WAV…', ''),
      RecordStatus.accepted => ('Upload accepted', 'Waiting for processing'),
      _ => ('Ready to Record', 'Tap the button to start'),
    };

    if (label.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
        ],
      ],
    );
  }
}

// Выбор воркспейса

// Переключатель источника звука

class _SystemAudioCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SystemAudioCheckbox({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 360,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: value
                  ? AppColors.accent.withValues(alpha: 0.5)
                  : AppColors.surfaceElevated,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: value ? AppColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: value ? AppColors.accent : AppColors.textSecondary,
                    width: 1.5,
                  ),
                ),
                child: value
                    ? const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              const Icon(
                Icons.speaker_rounded,
                size: 15,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Also capture system audio',
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Выбор устройства записи

class _DeviceSelector extends StatelessWidget {
  final List<InputDevice> devices;
  final InputDevice? selected;
  final void Function(InputDevice?) onSelect;
  final VoidCallback onRefresh;

  const _DeviceSelector({
    required this.devices,
    required this.selected,
    required this.onSelect,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 360,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'INPUT DEVICE',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onRefresh,
                child: const Icon(
                  Icons.refresh_rounded,
                  color: AppColors.textSecondary,
                  size: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (devices.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.surfaceElevated),
              ),
              child: const Text(
                'No devices found — grant mic permission first',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
              ),
            )
          else
            DropdownButtonHideUnderline(
              child: DropdownButton<InputDevice?>(
                value: selected,
                isExpanded: true,
                dropdownColor: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                ),
                hint: const Text(
                  'Default device',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 15,
                  ),
                ),
                items: [
                  const DropdownMenuItem<InputDevice?>(
                    value: null,
                    child: Text(
                      'Default device',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                  ...devices.map(
                    (d) => DropdownMenuItem<InputDevice?>(
                      value: d,
                      child: Text(d.label, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                selectedItemBuilder: (_) => [
                  _deviceItem('Default device', color: AppColors.textSecondary),
                  ...devices.map((d) => _deviceItem(d.label)),
                ],
                onChanged: onSelect,
              ),
            ),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 13,
                  color: AppColors.accent,
                ),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'BlackHole detected — system audio will be captured',
                    style: TextStyle(color: AppColors.accent, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _deviceItem(String label, {Color color = AppColors.textPrimary}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceElevated),
      ),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 15),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _WorkspaceSelector extends ConsumerWidget {
  const _WorkspaceSelector({
    required this.enabled,
    required this.selectedId,
    required this.selectedName,
    required this.onSelect,
    required this.onClear,
  });

  final bool enabled;
  final String? selectedId;
  final String? selectedName;
  final void Function(String id, String name) onSelect;
  final VoidCallback onClear;

  void _showCreateWorkspaceDialog(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(workspacesNotifierProvider.notifier);
    showWorkspaceNameDialog(
      context,
      title: 'New Workspace',
      actionLabel: 'Create',
      successMessage: 'Workspace created.',
      onSubmit: (name) async {
        final workspace = await notifier.create(name);
        if (workspace == null) return false;
        onSelect(workspace.workspaceId, workspace.name);
        return true;
      },
      errorMessage: () => notifier.errorMessage,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspacesNotifierProvider);
    final notices = SystemNoticeHost.of(context);
    ref.listen(
      workspacesNotifierProvider.select(
        (state) =>
            state.status == WorkspacesStatus.error ? state.errorMessage : null,
      ),
      (_, error) {
        if (error != null) notices?.show(error);
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'CHOOSE YOUR WORKSPACE',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: GlassDisclosure(
                label: selectedName ?? 'Not selected',
                semanticLabel: 'Choose workspace',
                enabled: enabled,
                options: (close) => [
                  if (state.status == WorkspacesStatus.loading)
                    const Center(child: CircularProgressIndicator())
                  else if (state.status == WorkspacesStatus.error)
                    GlassAction(
                      onPressed: ref
                          .read(workspacesNotifierProvider.notifier)
                          .load,
                      child: const Text('Retry'),
                    )
                  else if (state.workspaces.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('No workspaces yet'),
                    )
                  else
                    for (final workspace in state.workspaces)
                      GlassAction(
                        selected: selectedId == workspace.workspaceId,
                        highlight: selectedId == workspace.workspaceId
                            ? AppColors.accent
                            : null,
                        onPressed: () {
                          onSelect(workspace.workspaceId, workspace.name);
                          close();
                        },
                        child: Row(
                          children: [
                            Expanded(child: Text(workspace.name)),
                            if (selectedId == workspace.workspaceId)
                              const Icon(Icons.check_rounded, size: 18),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            if (selectedId != null)
              IconButton(
                tooltip: 'Clear workspace selection',
                onPressed: enabled ? onClear : null,
                style: IconButton.styleFrom(
                  highlightColor: AppColors.accentSubtle,
                ),
                icon: const Icon(Icons.close_rounded),
              ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: enabled
                  ? () => _showCreateWorkspaceDialog(context, ref)
                  : null,
              tooltip: 'Create workspace',
              style: IconButton.styleFrom(
                foregroundColor: AppColors.accent,
                highlightColor: AppColors.accentSubtle,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.add_rounded, size: 32),
            ),
          ],
        ),
      ],
    );
  }
}

// Кнопка загрузки файла

class _UploadAudioButton extends StatelessWidget {
  final VoidCallback? onTap;
  final bool isUploading;

  const _UploadAudioButton({required this.onTap, required this.isUploading});

  @override
  Widget build(BuildContext context) => GlassAction(
    onPressed: isUploading ? null : onTap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.upload_rounded, size: 30),
        const SizedBox(width: 10),
        Flexible(child: Text(isUploading ? 'Uploading...' : 'Upload Audio')),
      ],
    ),
  );
}

// Прогресс-бар загрузки

class _UploadProgressBar extends StatelessWidget {
  final double? progress;
  const _UploadProgressBar({required this.progress});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 360,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: AppColors.surfaceElevated,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 6),
          if (progress case final value?)
            Text(
              '${(value * 100).toInt()}%',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
        ],
      ),
    );
  }
}

// Успешная загрузка

class _UploadSuccess extends StatelessWidget {
  final VoidCallback onReset;

  const _UploadSuccess({required this.onReset});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.successSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 20,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'The server accepted the WAV file. The result will appear after processing.',
              style: TextStyle(color: AppColors.success, fontSize: 13),
            ),
          ),
          IconButton(
            onPressed: onReset,
            tooltip: 'Dismiss upload message',
            icon: const Icon(
              Icons.close_rounded,
              color: AppColors.success,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }
}

// Баннер ошибки

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;

  const _ErrorBanner({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 360,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.errorSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: 'Dismiss error',
            icon: const Icon(
              Icons.close_rounded,
              color: AppColors.error,
              size: 18,
            ),
          ),
        ],
      ),
    );
  }
}
