import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/sobrano.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/profile_notifier.dart';
import '../../workspace/presentation/membership.dart';
import '../data/dto/canonical_transcript_dto.dart';
import 'transcript_view.dart';

typedef SpeakerKey = ({BatchSession session, String audio, String job});
typedef SpeakerLabel = ({
  String? name,
  String? participant,
  String? membership,
  int revision,
});

class SpeakerLabelSnapshot {
  const SpeakerLabelSnapshot({
    this.speakers = const {},
    this.segments = const {},
    this.supportsSegments = false,
  });
  final Map<String, SpeakerLabel> speakers;
  final Map<int, SpeakerLabel> segments;
  final bool supportsSegments;

  factory SpeakerLabelSnapshot.fromJson(Map<String, dynamic> json) {
    SpeakerLabel label(dynamic value) {
      if (value is! Map ||
          (value['display_name'] != null && value['display_name'] is! String) ||
          value['revision'] is! int)
        throw const FormatException('Invalid speaker label');
      return (
        name: value['display_name'] as String?,
        participant: value['participant_id'] as String?,
        membership: value['membership_id'] as String?,
        revision: value['revision'] as int,
      );
    }

    if (json['speakers'] is Map && json['segments'] is Map) {
      final names = Map<String, dynamic>.from(json['speakers'] as Map);
      final segments = Map<String, dynamic>.from(json['segments'] as Map);
      return SpeakerLabelSnapshot(
        speakers: names.map((key, value) => MapEntry(key, label(value))),
        segments: segments.map(
          (key, value) => MapEntry(int.parse(key), label(value)),
        ),
        supportsSegments: true,
      );
    }
    // Older servers ignore include_segments. Never send a segment change to one:
    // its legacy PUT would interpret the request as an entire-recording change.
    return SpeakerLabelSnapshot(
      speakers: json.map((key, value) => MapEntry(key, label(value))),
    );
  }
}

String _path(SpeakerKey key) =>
    '/meetings/results/${Uri.encodeComponent(key.audio)}/speakers';

final speakerLabels = FutureProvider.autoDispose
    .family<SpeakerLabelSnapshot, SpeakerKey>((ref, key) async {
      if (!key.session.isCurrent) return const SpeakerLabelSnapshot();
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      unawaited(
        key.session.cancelToken.whenCancel.then((_) => cancel.cancel()),
      );
      final response = await ref
          .read(dioProvider)
          .get<Map<String, dynamic>>(
            _path(key),
            queryParameters: {'job_id': key.job, 'include_segments': 'true'},
            cancelToken: cancel,
          );
      if (!key.session.isCurrent) return const SpeakerLabelSnapshot();
      return SpeakerLabelSnapshot.fromJson(response.data!);
    });

class EditableTranscript extends ConsumerWidget {
  const EditableTranscript({
    super.key,
    required this.session,
    required this.transcript,
  });
  final BatchSession session;
  final CanonicalTranscriptDto transcript;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (
      session: session,
      audio: transcript.recordingId,
      job: transcript.jobId,
    );
    final labels = ref.watch(speakerLabels(key));
    final values = labels.valueOrNull ?? const SpeakerLabelSnapshot();
    final canEdit =
        session.isCurrent &&
        transcript.access.ownerUserId == session.ownerId &&
        labels.asData != null;
    final view = TranscriptView(
      transcript: transcript,
      padding: EdgeInsets.zero,
      names: {
        for (final entry in values.speakers.entries)
          if (entry.value.name != null) entry.key: entry.value.name!,
      },
      segmentLabels: {
        for (final entry in values.segments.entries)
          if (entry.value.name != null)
            entry.key: (
              name: entry.value.name!,
              membership: entry.value.membership,
              participant: entry.value.participant,
            ),
      },
      edit: !canEdit
          ? null
          : (target) {
              if (!session.isCurrent) return;
              showSobranoDialog<void>(
                context,
                (_) => _SpeakerDialog(
                  request: key,
                  target: target,
                  workspace: transcript.access.workspaceId,
                  snapshot: values,
                ),
              );
            },
    );
    return SliverMainAxisGroup(
      slivers: [
        if (labels.hasError)
          SliverToBoxAdapter(
            child: Row(
              children: [
                const Expanded(child: Text('Could not load speaker names.')),
                TextButton(
                  onPressed: () => ref.invalidate(speakerLabels(key)),
                  child: const Text('Retry names'),
                ),
              ],
            ),
          ),
        view,
      ],
    );
  }
}

typedef _Person = ({
  String id,
  String label,
  String? email,
  Uint8List? avatar,
  String? membership,
});

class _SpeakerDialog extends ConsumerStatefulWidget {
  const _SpeakerDialog({
    required this.request,
    required this.target,
    required this.workspace,
    required this.snapshot,
  });
  final SpeakerKey request;
  final TranscriptEditTarget target;
  final String? workspace;
  final SpeakerLabelSnapshot snapshot;
  @override
  ConsumerState<_SpeakerDialog> createState() => _SpeakerDialogState();
}

class _SpeakerDialogState extends ConsumerState<_SpeakerDialog> {
  late final _name = TextEditingController(text: widget.target.name);
  late SpeakerLabelSnapshot _snapshot = widget.snapshot;
  late String? _membership = _initial?.membership;
  late String? _participant = _initial?.participant;
  String? _selected;
  bool _busy = false, _saved = false;
  VoidCallback? _removeDeletion, _removeUnavailable;

  void _dismiss() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isActive == true) Navigator.of(context).removeRoute(route!);
  }

  String? _error;
  SpeakerLabel? get _initial {
    final segment = widget.snapshot.segments[widget.target.firstSegment];
    return segment?.name != null
        ? segment
        : widget.snapshot.speakers[widget.target.speakerId];
  }

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.request.session.cancelToken.whenCancel.then((_) => _dismiss()),
    );
    final jobs = widget.request.session.jobs;
    _removeDeletion = jobs.listenDeleted((id) {
      if (id == widget.request.audio) _dismiss();
    });
    _removeUnavailable = jobs.listenUnavailable((job) {
      if (job.audioId == widget.request.audio &&
          job.jobId == widget.request.job)
        _dismiss();
    });
  }

  @override
  void dispose() {
    _removeDeletion?.call();
    _removeUnavailable?.call();
    _name.dispose();
    super.dispose();
  }

  void _pick(_Person person) {
    setState(() {
      _selected = person.id;
      _membership = person.membership;
      _participant = null;
      _name.text = person.label;
      _error = null;
    });
    FocusManager.instance.primaryFocus?.unfocus();
  }

  List<_Person> _people() {
    if (widget.workspace == null) return const [];
    final profile = ref.watch(profileNotifierProvider).profile;
    final memberships = ref.watch(membershipsProvider).valueOrNull ?? [];
    final rows =
        memberships
            .where((member) => member.workspace == widget.workspace)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    return [
      if (profile != null && profile.userId == widget.request.session.ownerId)
        (
          id: profile.userId,
          label: profile.label,
          email: profile.email,
          avatar: profile.avatar,
          membership: null,
        ),
      for (final member in rows)
        if (member.role == 'member' || member.role == 'accepted')
          (
            id: member.id,
            label: member.label,
            email: member.email,
            avatar: member.avatar,
            membership: member.role == 'member' ? member.id : null,
          ),
    ];
  }

  Future<void> _refreshNames() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final provider = speakerLabels(widget.request);
    container.invalidate(provider);
    final snapshot = await container.read(provider.future);
    if (mounted) _snapshot = snapshot;
  }

  Future<void> _save({required bool entire}) async {
    final key = widget.request;
    if (_busy || !key.session.isCurrent) return;
    final name = _name.text.trim();
    if (name.isEmpty ||
        name.runes.length > 80 ||
        RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(name)) {
      setState(() => _error = 'Enter a name of 1–80 characters.');
      return;
    }
    if (!entire && !_snapshot.supportsSegments) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      if (!_saved) {
        final global = _snapshot.speakers[widget.target.speakerId];
        await ref
            .read(dioProvider)
            .put<void>(
              _path(key),
              queryParameters: {'job_id': key.job},
              cancelToken: key.session.cancelToken,
              data: {
                if (entire)
                  'speaker_id': widget.target.speakerId
                else
                  'segment_speaker_id': widget.target.speakerId,
                'revision': global?.revision ?? 0,
                if (_membership != null)
                  'membership_id': _membership
                else if (_participant != null)
                  'participant_id': _participant
                else
                  'display_name': name,
                if (!entire) 'scope': 'segments',
                if (!entire)
                  'segments': [
                    for (
                      var index = widget.target.firstSegment;
                      index <= widget.target.lastSegment;
                      index++
                    )
                      {
                        'index': index,
                        'revision': _snapshot.segments[index]?.revision ?? 0,
                      },
                  ],
              },
            );
        _saved = true;
      }
      if (!mounted || !key.session.isCurrent) return;
      await _refreshNames();
      if (mounted && key.session.isCurrent) Navigator.pop(context);
    } catch (error) {
      if (!mounted || !key.session.isCurrent) return;
      final conflict =
          error is DioException && error.response?.statusCode == 409;
      if (conflict && !_saved) {
        try {
          await _refreshNames();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _saved
            ? 'Name saved. Could not refresh the transcript. Try loading it again.'
            : conflict
            ? 'Speaker or member data changed. Review your name and try again.'
            : 'Could not save this name. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !_busy && !_saved && widget.request.session.isCurrent;
    final people = _people();
    final members = widget.workspace == null
        ? null
        : ref.watch(membershipsProvider);
    final profile = widget.workspace == null
        ? null
        : ref.watch(profileNotifierProvider);
    final secondary = SobranoType.caption.copyWith(fontFamily: 'Manrope');
    return PopScope(
      canPop: !_busy,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tight = constraints.maxHeight < 380;
          final buttons = [
            SobranoButton(
              _saved ? 'Reload names' : 'Entire recording',
              monochrome: true,
              loading: _busy,
              onPressed: !_busy ? () => _save(entire: true) : null,
            ),
            if (!_saved)
              SobranoButton(
                'This segment only',
                monochrome: true,
                outlined: true,
                onPressed: enabled && _snapshot.supportsSegments
                    ? () => _save(entire: false)
                    : null,
              ),
          ];
          return Padding(
            padding: EdgeInsets.all(tight ? 12 : 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Rename speaker',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Name', style: secondary),
                const SizedBox(height: 4),
                SobranoField(
                  hint: 'Name',
                  pill: true,
                  controller: _name,
                  enabled: enabled,
                  onChanged: (_) => setState(() {
                    _selected = null;
                    _membership = null;
                    _participant = null;
                    _error = null;
                  }),
                ),
                if (widget.workspace != null &&
                    constraints.maxHeight > 240) ...[
                  const SizedBox(height: 12),
                  Text('Workspace members', style: secondary),
                  if (members?.isLoading == true || profile?.loading == true)
                    const LinearProgressIndicator(),
                  if (members?.hasError == true || profile?.error != null)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              ref.invalidate(membershipsProvider);
                              if (profile?.profile == null)
                                ref
                                    .read(profileNotifierProvider.notifier)
                                    .load();
                            },
                      child: const Text('Retry loading members'),
                    ),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: tight ? 96 : 228),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: people.length,
                        itemBuilder: (context, index) {
                          final person = people[index];
                          final selected =
                              _selected == person.id ||
                              (_selected == null &&
                                  person.membership != null &&
                                  person.membership == _membership);
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Material(
                              color: selected ? InkTone.teal : InkTone.elevated,
                              borderRadius: BorderRadius.circular(
                                Rhythm.cardRadius,
                              ),
                              child: ListTile(
                                enabled: enabled,
                                selected: selected,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    Rhythm.cardRadius,
                                  ),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                leading: SobranoAvatar(
                                  radius: 19,
                                  label: person.label,
                                  image: person.avatar == null
                                      ? null
                                      : MemoryImage(person.avatar!),
                                ),
                                title: Text(
                                  person.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SobranoType.label.copyWith(
                                    fontFamily: 'Manrope',
                                    color: Colors.white,
                                  ),
                                ),
                                subtitle: person.email == null
                                    ? null
                                    : Text(
                                        person.email!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: secondary,
                                      ),
                                trailing: selected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        color: Colors.white,
                                      )
                                    : null,
                                onTap: enabled ? () => _pick(person) : null,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
                if (!_snapshot.supportsSegments)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Segment rename requires the updated service.',
                      style: secondary,
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: secondary.copyWith(color: InkTone.error),
                    ),
                  ),
                const SizedBox(height: 12),
                if (tight && buttons.length == 2)
                  Row(
                    children: [
                      Expanded(child: buttons.first),
                      const SizedBox(width: 8),
                      Expanded(child: buttons.last),
                    ],
                  )
                else ...[
                  for (final (index, button) in buttons.indexed) ...[
                    if (index != 0) const SizedBox(height: 8),
                    button,
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
