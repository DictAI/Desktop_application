import '../../../core/theme/sobrano.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../results/presentation/result_detail_screen.dart';
import 'package:record/record.dart' show InputDevice;
import '../../../core/theme/app_colors.dart';
import '../../../core/shell/system_notice.dart';
import '../../workspace/presentation/workspace_notifier.dart';
import '../../workspace/presentation/workspace_picker.dart';
import '../../workspace/presentation/workspaces_screen.dart';
import '../../workspace/data/dto/workspace_dto.dart';
import 'record_button.dart';
import 'record_exit_guard.dart';
import 'record_notifier.dart';
import 'recording_notices.dart';
import 'upload_modal.dart';
import '../data/dto/upload_options.dart';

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
    if (RecordingNotices.of(context) == null) {
      final content = RecordingNotices(
        child: Builder(
          builder: (context) => _buildScreen(context, state, notifier),
        ),
      );
      return SystemNoticeHost.of(context) == null
          ? SystemNoticeHost(child: content)
          : content;
    }
    return _buildScreen(context, state, notifier);
  }

  Widget _buildScreen(
    BuildContext context,
    RecordState state,
    RecordNotifier notifier,
  ) {
    final heldForFinish =
        state.discardPending ||
        notifier.hasUnpreparedRecording ||
        state.recordingUpload && (state.controlsLocked || state.canRetryUpload);
    final buttonStatus = heldForFinish ? RecordStatus.paused : state.status;
    final canPause = notifier.supportsPause;
    final guard = ref.read(recordExitGuardProvider);
    final VoidCallback? onTap = switch (state.status) {
      RecordStatus.recording when !state.discardPending && canPause =>
        notifier.togglePause,
      RecordStatus.paused || RecordStatus.recording
          when !state.discardPending =>
        () => guard.confirmFinish(context),
      RecordStatus.error
          when notifier.canDiscard ||
              state.recordingUpload && state.canRetryUpload =>
        () => guard.confirmFinish(context),
      _ => null,
    };
    final locked = notifier.hasActiveOperation;
    final canRecord =
        !locked &&
        !heldForFinish &&
        (state.anonymous || state.selectedWorkspaceId != null);

    final ios = Theme.of(context).platform == TargetPlatform.iOS;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final active = state.isActive || heldForFinish;
    final sending =
        state.status == RecordStatus.preparing ||
        state.status == RecordStatus.uploading;
    final title = state.discardPending
        ? (state.status == RecordStatus.error
              ? 'Retry deleting recording'
              : 'Deleting recording…')
        : sending
        ? (state.recordingUpload ? 'Sending…' : 'Uploading audio…')
        : state.status == RecordStatus.recording
        ? 'Recording...'
        : state.status == RecordStatus.error && heldForFinish
        ? 'Upload failed'
        : state.status == RecordStatus.paused || heldForFinish
        ? 'Paused'
        : state.status == RecordStatus.starting
        ? 'Preparing recording…'
        : 'New recording';
    final duration = Pulse.time(context, const Duration(milliseconds: 340));
    final canResume =
        state.status == RecordStatus.paused &&
        !state.discardPending &&
        canPause;
    final canUpload = state.anonymous || state.selectedWorkspaceId != null;
    final supplementary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sending && !active && !state.discardPending) ...[
          const SizedBox(height: 12),
          _UploadProgressBar(progress: state.uploadProgress),
        ],
        if (state.canRetryUpload && !state.discardPending)
          TextButton(
            onPressed: state.controlsLocked
                ? null
                : state.recordingUpload
                ? () => guard.confirmFinish(context)
                : notifier.retryUpload,
            child: const Text('Retry saved upload'),
          ),
        if (state.status == RecordStatus.accepted)
          if (state.accepted case final accepted?)
            OutlinedButton.icon(
              onPressed: () => context.go(
                resultDetailLocation(accepted.audioId, jobId: accepted.jobId),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Open result'),
            ),
      ],
    );
    return ColoredBox(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, viewport) {
          // The shell already subtracts navigation and safe areas. Collapse the
          // extra gap on compact/landscape viewports, and at large text scales.
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final settingsGap = (ios || narrow)
              ? ((viewport.maxHeight - 440 * textScale) * .2).clamp(0.0, 40.0)
              : 0.0;
          // Only refine the spacing when the viewport has room for it. The
          // extra desktop controls need more room than the iOS settings.
          final refinement = (ios || narrow)
              ? ((viewport.maxHeight - (ios ? 580 : 730) * textScale) / 40)
                    .clamp(0.0, 1.0)
              : 0.0;
          final uploadGap = canUpload ? settingsGap * .3 * refinement : 0.0;
          final additionalSettingsGap = settingsGap * .6 * refinement;
          final settingsGroupGap = 20 - 10 * refinement;
          // These existing internal gaps are excluded from the upper anchor
          // so changing the settings composition does not move the microphone.
          final anchorCorrection =
              settingsGap + uploadGap + additionalSettingsGap - 10 * refinement;
          return TweenAnimationBuilder<double>(
            tween: Tween(end: active ? 1 : 0),
            duration: duration,
            curve: Curves.easeInOutCubic,
            builder: (context, progress, _) => SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: narrow || ios ? 20 : 16,
                vertical: 16,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: _RecordVerticalLayout(
                    viewportHeight: (viewport.maxHeight - 32).clamp(
                      0.0,
                      double.infinity,
                    ),
                    progress: progress,
                    anchorCorrection: anchorCorrection,
                    anchorSettings: ios || narrow,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height:
                                MediaQuery.textScalerOf(context).scale(34) *
                                1.24,
                            child: AnimatedSwitcher(
                              duration: duration,
                              child: FittedBox(
                                key: ValueKey(title),
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  style: SobranoType.recordingHeading,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          RecordButton(
                            status: buttonStatus,
                            canPause: canPause,
                            onTap: canRecord ? notifier.startRecording : onTap,
                          ),
                          _RecordReveal(
                            fraction: progress,
                            interactive: active,
                            child: Column(
                              children: [
                                const SizedBox(height: 4),
                                Semantics(
                                  label: 'Active recording time',
                                  value: _elapsedLabel,
                                  child: ExcludeSemantics(
                                    child: Text(
                                      _elapsedLabel,
                                      key: active
                                          ? const Key('record-elapsed')
                                          : null,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontFamily: 'Manrope',
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                // The resume slot stays fixed across active states.
                                Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    IgnorePointer(
                                      ignoring: !canResume,
                                      child: ExcludeSemantics(
                                        excluding: !canResume,
                                        child: AnimatedOpacity(
                                          duration: duration,
                                          opacity: canResume ? 1 : 0,
                                          child: Semantics(
                                            label: 'Resume recording',
                                            excludeSemantics: true,
                                            button: true,
                                            onTap: canResume
                                                ? notifier.togglePause
                                                : null,
                                            child: TextButton(
                                              onPressed: canResume
                                                  ? notifier.togglePause
                                                  : null,
                                              style: TextButton.styleFrom(
                                                backgroundColor: Colors.white,
                                                disabledBackgroundColor:
                                                    Colors.white,
                                                foregroundColor: Colors.black,
                                                disabledForegroundColor:
                                                    Colors.black,
                                                minimumSize: const Size(
                                                  130,
                                                  48,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 24,
                                                      vertical: 10,
                                                    ),
                                                shape: const StadiumBorder(),
                                                splashFactory:
                                                    NoSplash.splashFactory,
                                                overlayColor:
                                                    Colors.transparent,
                                              ),
                                              child: const Text(
                                                'Resume',
                                                style: TextStyle(
                                                  fontFamily: 'Manrope',
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (sending && !state.discardPending)
                                      _UploadProgressBar(
                                        progress: state.uploadProgress,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      _RecordReveal(
                        fraction: 1 - progress,
                        interactive: !active && !locked,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (canUpload) ...[
                              SizedBox(height: uploadGap),
                              _UploadAudioButton(
                                onTap: locked
                                    ? null
                                    : () => _showUploadModal(context),
                              ),
                            ],
                            const SizedBox(height: 8),
                            if (!ios) ...[
                              _DeviceSelector(
                                devices: state.inputDevices,
                                selected: state.selectedDevice,
                                onSelect: notifier.selectDevice,
                                onRefresh: notifier.refreshDevices,
                              ),
                              const SizedBox(height: 16),
                              _SystemAudioCheckbox(
                                value: state.captureSystemAudio,
                                onChanged: notifier.setCaptureSystemAudio,
                              ),
                              const SizedBox(height: 20),
                            ],
                            SizedBox(
                              height: settingsGap + additionalSettingsGap,
                            ),
                            _RecordSpeechSelector(
                              language: state.language,
                              mixed: state.mixed,
                              onSelect: locked
                                  ? null
                                  : notifier.selectSpeechMode,
                            ),
                            SizedBox(height: settingsGroupGap),
                            _WorkspaceSelector(
                              enabled: !locked,
                              selectedId: state.anonymous
                                  ? null
                                  : state.selectedWorkspaceId,
                              selectedName: state.anonymous
                                  ? null
                                  : state.selectedWorkspaceName,
                              onSelect: notifier.selectWorkspace,
                              onClear: notifier.clearWorkspace,
                            ),
                          ],
                        ),
                      ),
                      if (duration == Duration.zero)
                        supplementary
                      else
                        AnimatedSize(
                          duration: duration,
                          curve: Curves.easeInOutCubic,
                          alignment: Alignment.topCenter,
                          child: supplementary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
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

const _settingLabel = TextStyle(
  fontFamily: 'Manrope',
  fontSize: 14,
  fontWeight: FontWeight.w500,
  color: Color(0xFFB0B1B8),
);

/// Positions the upper composition and lower group from their measured
/// heights rather than guessing how much room a particular phone provides.
/// The viewport itself excludes navigation and system safe areas.
class _RecordVerticalLayout extends MultiChildRenderObjectWidget {
  const _RecordVerticalLayout({
    required this.viewportHeight,
    required this.progress,
    required this.anchorCorrection,
    required this.anchorSettings,
    required super.children,
  });

  final double viewportHeight;
  final double progress;
  final double anchorCorrection;
  final bool anchorSettings;

  @override
  _RenderRecordVerticalLayout createRenderObject(BuildContext context) =>
      _RenderRecordVerticalLayout(
        viewportHeight,
        progress,
        anchorCorrection,
        anchorSettings,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderRecordVerticalLayout renderObject,
  ) {
    renderObject.update(
      viewportHeight,
      progress,
      anchorCorrection,
      anchorSettings,
    );
  }
}

class _RecordLayoutParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderRecordVerticalLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _RecordLayoutParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _RecordLayoutParentData> {
  _RenderRecordVerticalLayout(
    this._viewportHeight,
    this._progress,
    this._anchorCorrection,
    this._anchorSettings,
  );

  double _viewportHeight;
  double _progress;
  double _anchorCorrection;
  bool _anchorSettings;

  void update(
    double viewportHeight,
    double progress,
    double anchorCorrection,
    bool anchorSettings,
  ) {
    if (_viewportHeight == viewportHeight &&
        _progress == progress &&
        _anchorCorrection == anchorCorrection &&
        _anchorSettings == anchorSettings) {
      return;
    }
    _viewportHeight = viewportHeight;
    _progress = progress;
    _anchorCorrection = anchorCorrection;
    _anchorSettings = anchorSettings;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RecordLayoutParentData) {
      child.parentData = _RecordLayoutParentData();
    }
  }

  @override
  void performLayout() {
    final upper = firstChild!;
    final lower = childAfter(upper)!;
    final supplementary = childAfter(lower)!;
    final childConstraints = BoxConstraints.tightFor(
      width: constraints.maxWidth,
    );
    for (final child in [upper, lower, supplementary]) {
      child.layout(childConstraints, parentUsesSize: true);
    }
    final contentHeight =
        upper.size.height + lower.size.height + supplementary.size.height;
    final slack = (_viewportHeight - contentHeight).clamp(0.0, double.infinity);
    final reveal = 1 - _progress;
    // Preserve the established top anchor and active-state centering.
    final upperOffset =
        ((.225 + .275 * _progress) * (slack + _anchorCorrection * reveal))
            .clamp(0.0, slack);
    // 16 px outer padding + 18 px here + 6 px Tab Bar inset = 40 px.
    // On short screens we use whatever room remains and allow scrolling.
    final between = _anchorSettings
        ? (slack - upperOffset - 18).clamp(0.0, double.infinity) * reveal
        : 0.0;
    (upper.parentData! as _RecordLayoutParentData).offset = Offset(
      0,
      upperOffset,
    );
    (lower.parentData! as _RecordLayoutParentData).offset = Offset(
      0,
      upperOffset + upper.size.height + between,
    );
    (supplementary.parentData! as _RecordLayoutParentData).offset = Offset(
      0,
      upperOffset + upper.size.height + between + lower.size.height,
    );
    size = constraints.constrain(
      Size(constraints.maxWidth, contentHeight + slack),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// Collapse the occupied space and the ink together, while removing
/// interaction immediately when the recorder owns the settings.
class _RecordReveal extends StatelessWidget {
  const _RecordReveal({
    required this.fraction,
    required this.interactive,
    required this.child,
  });

  final double fraction;
  final bool interactive;
  final Widget child;

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: fraction == 0,
    child: ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: fraction,
        child: IgnorePointer(
          ignoring: !interactive || fraction < .95,
          child: ExcludeSemantics(
            excluding: !interactive || fraction < .95,
            child: Opacity(opacity: fraction, child: child),
          ),
        ),
      ),
    ),
  );
}

class _RecordSpeechSelector extends StatelessWidget {
  const _RecordSpeechSelector({
    required this.language,
    required this.mixed,
    required this.onSelect,
  });

  final UploadLanguage language;
  final bool mixed;
  final void Function(UploadLanguage, bool)? onSelect;

  static const _choices = ['Auto', 'Ru', 'En', 'Mixed'];

  @override
  Widget build(BuildContext context) {
    final selected = mixed ? 3 : language.index;
    final duration = Pulse.time(context, Pulse.select);
    return Column(
      children: [
        const Text('Speech language', style: _settingLabel),
        const SizedBox(height: 4),
        Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Row(
              children: [
                for (var i = 0; i < _choices.length; i++)
                  Expanded(
                    child: Semantics(
                      selected: i == selected,
                      button: true,
                      child: TextButton(
                        onPressed: onSelect == null
                            ? null
                            : () => onSelect!(
                                i == 3
                                    ? UploadLanguage.auto
                                    : UploadLanguage.values[i],
                                i == 3,
                              ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.fromLTRB(2, 4, 2, 13),
                          splashFactory: NoSplash.splashFactory,
                          overlayColor: Colors.transparent,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            curve: Pulse.curve,
                            style: TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 17,
                              color: i == selected
                                  ? Colors.white
                                  : const Color(0xFF95959B),
                              fontWeight: i == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            child: Text(_choices[i]),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedAlign(
                  duration: duration,
                  curve: Pulse.curve,
                  alignment: Alignment(-1 + selected * 2 / 3, 1),
                  child: const FractionallySizedBox(
                    widthFactor: .25,
                    child: Align(
                      alignment: Alignment.center,
                      heightFactor: 1,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 3),
                        child: SizedBox.square(
                          dimension: 5,
                          child: DecoratedBox(
                            key: ValueKey('speech-mode-dot'),
                            decoration: BoxDecoration(
                              color: Color(0xFFA7F2E4),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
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
    final rowHeight = (MediaQuery.textScalerOf(context).scale(16) * 1.5 + 20)
        .clamp(52.0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Save to', style: _settingLabel),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white, width: 1),
                  shape: const StadiumBorder(),
                  minimumSize: Size(0, rowHeight),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 10,
                  ),
                  overlayColor: Colors.transparent,
                  splashFactory: NoSplash.splashFactory,
                ),
                onPressed: !enabled
                    ? null
                    : () async {
                        final result = await showWorkspacePicker(
                          context,
                          ref,
                          selectedId: selectedId,
                        );
                        if (!context.mounted || result == null) return;
                        final space = result.space;
                        if (space == null) {
                          onClear();
                        } else {
                          onSelect(space.workspaceId, space.name);
                        }
                      },
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selectedName ?? 'Personal',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 16,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 23),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox.square(
              dimension: rowHeight,
              child: IconButton(
                tooltip: 'Create workspace',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: const Color(0xFF29292C),
                  shape: const CircleBorder(),
                ),
                onPressed: enabled
                    ? () => _showCreateWorkspaceDialog(context, ref)
                    : null,
                icon: const Icon(Icons.add_rounded, size: 27),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _UploadAudioButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _UploadAudioButton({required this.onTap});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const Text('or', style: _settingLabel),
      const SizedBox(width: 8),
      Flexible(
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: Colors.black,
            backgroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFB0B1B8),
            disabledForegroundColor: Colors.black,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            shape: const StadiumBorder(),
            elevation: 0,
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
          child: const Text(
            'Upload Audio',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ),
      ),
    ],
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
