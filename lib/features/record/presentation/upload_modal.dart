import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/shell/system_notice.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/dto/upload_options.dart';
import '../data/ios_wav_import.dart';
import 'record_notifier.dart';
import 'speech_controls.dart';

class UploadModal extends ConsumerStatefulWidget {
  const UploadModal({super.key, this.importer});

  final IosWavImporter? importer;

  @override
  ConsumerState<UploadModal> createState() => _UploadModalState();
}

class _UploadModalState extends ConsumerState<UploadModal> {
  ImportedWav? _selection;
  bool _isDragging = false;
  bool _selecting = false;
  bool _invalidated = false;
  int _selectionGeneration = 0;
  String? _selectionError;
  late final IosWavImporter _importer;
  late UploadLanguage _language;
  late bool _mixed;

  @override
  void initState() {
    super.initState();
    _importer = widget.importer ?? IosWavImporter();
    final recording = ref.read(recordNotifierProvider);
    _language = recording.language;
    _mixed = recording.mixed;
  }

  @override
  void dispose() {
    _selectionGeneration++;
    unawaited(_selection?.discard());
    super.dispose();
  }

  bool _current(int generation) =>
      mounted && !_invalidated && generation == _selectionGeneration;

  void _invalidateSelection() {
    if (!mounted || _invalidated) return;
    _selectionGeneration++;
    final previous = _selection;
    setState(() {
      _invalidated = true;
      _selection = null;
      _selecting = false;
      _selectionError = null;
    });
    unawaited(previous?.discard());
    _reportError('Your session changed. Reopen the upload window.');
  }

  void _reportError(String message) {
    final notices = SystemNoticeHost.of(context);
    if (notices != null) {
      notices.show(message);
    } else {
      setState(() => _selectionError = message);
    }
  }

  Future<void> _choose({File? dropped}) async {
    if (_selecting ||
        _invalidated ||
        ref.read(recordNotifierProvider).controlsLocked) {
      return;
    }
    final generation = ++_selectionGeneration;
    final previous = _selection;
    setState(() {
      _selecting = true;
      _selection = null;
      _selectionError = null;
    });
    await previous?.discard();
    try {
      final selection = dropped == null
          ? await _importer.pick(isCurrent: () => _current(generation))
          : await _importer.importFile(
              dropped,
              isCurrent: () => _current(generation),
            );
      if (!_current(generation)) {
        await selection?.discard();
        return;
      }
      setState(() => _selection = selection);
    } on AppException catch (error) {
      if (_current(generation)) {
        _reportError(error.message);
      }
    } on Exception {
      if (_current(generation)) {
        _reportError('Could not select an audio file.');
      }
    } finally {
      if (mounted && generation == _selectionGeneration) {
        setState(() => _selecting = false);
      }
    }
  }

  void _clearSelection() {
    final previous = _selection;
    setState(() => _selection = null);
    unawaited(previous?.discard());
  }

  void _upload() {
    final selection = _selection;
    final record = ref.read(recordNotifierProvider.notifier);
    if (selection == null ||
        _selecting ||
        _invalidated ||
        record.hasActiveOperation) {
      return;
    }
    // Transfer ownership before popping the modal. The journal copies/validates
    // these exact bytes before POST; keep staging alive until that call settles.
    _selection = null;
    unawaited(_sendSelection(record, selection, _language, _mixed));
    Navigator.of(context).pop();
  }

  Future<void> _sendSelection(
    RecordNotifier record,
    ImportedWav selection,
    UploadLanguage language,
    bool mixed,
  ) async {
    try {
      await record.uploadFile(selection.file, language: language, mixed: mixed);
    } finally {
      await selection.discard();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, _) => _invalidateSelection());
    ref.listen(sessionNotifierProvider, (_, _) => _invalidateSelection());
    ref.listen(recordNotifierProvider, (previous, next) {
      if (previous != null &&
          (previous.anonymous != next.anonymous ||
              !next.anonymous &&
                  previous.selectedWorkspaceId != next.selectedWorkspaceId)) {
        _invalidateSelection();
      }
    });
    final locked =
        _invalidated ||
        _selecting ||
        ref.watch(recordNotifierProvider).controlsLocked;
    final mobile =
        Theme.of(context).platform == TargetPlatform.iOS ||
        MediaQuery.sizeOf(context).width < 600;
    final picker = _picker(locked, mobile);
    return GlassDialog(
      title: 'Upload Audio',
      onClose: () => Navigator.of(context).pop(),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (mobile)
            picker
          else
            DragTarget<List<String>>(
              onWillAcceptWithDetails: (_) {
                if (locked) return false;
                setState(() => _isDragging = true);
                return true;
              },
              onLeave: (_) => setState(() => _isDragging = false),
              onAcceptWithDetails: (details) {
                setState(() => _isDragging = false);
                if (!locked && details.data.length == 1) {
                  unawaited(_choose(dropped: File(details.data.single)));
                }
              },
              builder: (_, __, ___) => picker,
            ),
          if (_selection case final selection?) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.audio_file_rounded,
                    color: AppColors.accent,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      selection.name,
                      style: const TextStyle(color: AppColors.textPrimary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove selected file',
                    onPressed: locked ? null : _clearSelection,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.textSecondary,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_selectionError case final error?) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          ],
          const SizedBox(height: 12),
          UploadLanguageControls(
            language: _language,
            mixed: _mixed,
            onLanguage: locked
                ? null
                : (value) => setState(() {
                    _language = value;
                    if (value != UploadLanguage.auto) _mixed = false;
                  }),
            onMixed: locked
                ? null
                : (value) => setState(() {
                    _mixed = value;
                    if (value) _language = UploadLanguage.auto;
                  }),
          ),
        ],
      ),
      actions: [
        GlassAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        GlassAction(
          highlight: AppColors.accent,
          onPressed: _selection != null && !locked ? _upload : null,
          child: const Text('Upload'),
        ),
      ],
    );
  }

  Widget _picker(bool locked, bool mobile) => AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: _isDragging ? AppColors.accent : AppColors.surfaceElevated,
        width: 2,
      ),
      color: _isDragging ? AppColors.accentSubtle : Colors.transparent,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_selecting)
          Semantics(
            label: 'Preparing file',
            liveRegion: true,
            child: const CircularProgressIndicator(),
          )
        else
          const Icon(
            Icons.upload_rounded,
            size: 44,
            color: AppColors.textSecondary,
          ),
        const SizedBox(height: 12),
        Text(
          _selecting
              ? 'Preparing file…'
              : mobile
              ? 'Choose a WAV file from Files'
              : 'Drop a WAV file here',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textPrimary),
        ),
        const SizedBox(height: 12),
        GlassAction(
          onPressed: locked ? null : () => unawaited(_choose()),
          child: const Text('Choose File'),
        ),
      ],
    ),
  );
}

class UploadLanguageControls extends StatelessWidget {
  const UploadLanguageControls({
    super.key,
    this.pilot = sobranoPilot,
    required this.language,
    required this.mixed,
    required this.onLanguage,
    required this.onMixed,
  });

  final bool pilot;
  final UploadLanguage language;
  final bool mixed;
  final ValueChanged<UploadLanguage>? onLanguage;
  final ValueChanged<bool>? onMixed;

  static const _labels = {
    UploadLanguage.auto: 'Language: Auto',
    UploadLanguage.ru: 'Language: Russian',
    UploadLanguage.en: 'Language: English',
  };

  @override
  Widget build(BuildContext context) {
    if (pilot) {
      return SpeechControls(
        language: language,
        mixed: mixed,
        onLanguage: onLanguage,
        onMixed: onMixed,
      );
    }
    return _classic(context);
  }

  Widget _classic(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      GlassDisclosure(
        label: _labels[language]!,
        enabled: onLanguage != null,
        options: (close) => [
          for (final entry in _labels.entries)
            GlassAction(
              selected: language == entry.key,
              highlight: language == entry.key ? AppColors.accent : null,
              onPressed: () {
                onLanguage?.call(entry.key);
                close();
              },
              child: Row(
                children: [
                  Expanded(child: Text(entry.value)),
                  if (language == entry.key)
                    const Icon(Icons.check_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Semantics(
        checked: mixed,
        child: TextButton(
          onPressed: onMixed == null ? null : () => onMixed!(!mixed),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            overlayColor: AppColors.accent,
            splashFactory: NoSplash.splashFactory,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 26,
                child: GlassSurface(
                  highlight: mixed ? AppColors.accent : null,
                  child: mixed
                      ? const Icon(
                          Icons.check_rounded,
                          color: AppColors.textPrimary,
                          size: 18,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Mixed speech', style: TextStyle(fontSize: 16)),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
