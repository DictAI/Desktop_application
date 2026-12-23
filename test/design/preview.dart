// Run only as a separate Flutter target. No session, network or audio input.
// Fixture workspaces are confined to this visual check.
import 'dart:async';

import 'package:dict_ai/core/theme/glass_widgets.dart';
import 'package:dict_ai/core/theme/sobrano.dart';
import 'package:dict_ai/core/theme/sobrano_controls.dart';
import 'package:dict_ai/core/theme/sobrano_graphics.dart';
import 'package:dict_ai/features/record/presentation/record_notifier.dart';
import 'package:dict_ai/features/record/presentation/upload_modal.dart';
import 'package:dict_ai/features/workspace/data/dto/workspace_dto.dart';
import 'package:dict_ai/shared/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() => runApp(const ProviderScope(child: DesignPreview()));

final _spaces = [
  for (final (index, name) in [
    'Design studio',
    'Weekly planning',
    'Research interviews',
    'Product team',
  ].indexed)
    WorkspaceDto(
      workspaceId: '00000000-0000-4000-8000-00000000000$index',
      ownerUserId: 'local',
      name: name,
      createdAt: DateTime(2026, 12, 18 - index * 4, 14, 30),
    ),
];

// Reuse the app's settings transitions without starting its login lifecycle.
final _settings = StateNotifierProvider<RecordNotifier, RecordState>((ref) {
  final notifier = RecordNotifier(
    captureFactory: ref.read(recordCaptureFactoryProvider),
    session: () => ref.read(batchSessionProvider.future),
  );
  notifier.setAnonymous(true);
  return notifier;
});

class DesignPreview extends StatelessWidget {
  const DesignPreview({super.key, this.animate = true});
  final bool animate;
  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: SobranoTheme.data,
    debugShowCheckedModeBanner: false,
    home: _Setup(animate),
  );
}

class _Setup extends ConsumerStatefulWidget {
  const _Setup(this.animate);
  final bool animate;
  @override
  ConsumerState<_Setup> createState() => _SetupState();
}

class _SetupState extends ConsumerState<_Setup> {
  String? _notice;
  Timer? _timer;
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _dismiss() {
    _timer?.cancel();
    setState(() => _notice = null);
  }

  bool active = false, choosing = false;
  Future<void> _choose() async {
    _dismiss();
    final current = ref.read(_settings);
    setState(() => choosing = true);
    final choice = await showSobranoDialog<({WorkspaceDto? space})>(
      context,
      (_) => _Chooser(
        initialId: current.anonymous ? null : current.selectedWorkspaceId,
      ),
    );
    if (!mounted) return;
    setState(() => choosing = false);
    if (choice == null) return;
    final notifier = ref.read(_settings.notifier);
    final space = choice.space;
    if (!MediaQuery.accessibleNavigationOf(context)) {
      _timer = Timer(const Duration(seconds: 3), _dismiss);
    }
    if (space == null) {
      notifier.setAnonymous(true);
    } else {
      notifier.selectWorkspace(space.workspaceId, space.name);
    }
    setState(
      () => _notice = space == null
          ? 'Personal recording selected'
          : 'Selected ${space.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_settings);
    final notifier = ref.read(_settings.notifier);
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            children: [
                              SizedBox(height: 18),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SobranoMark(size: 25, color: InkTone.text),
                                  SizedBox(width: 7),
                                  Text(
                                    'Sobrano',
                                    style: TextStyle(
                                      fontFamily: 'CupertinoSystemText',
                                      color: InkTone.text,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 48),
                              Text(
                                'New recording',
                                textAlign: TextAlign.center,
                                style: SobranoType.display,
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: FocusMicrophone(
                              size: (box.maxHeight * .38).clamp(185.0, 280.0),
                              active: active,
                              animate: widget.animate && !choosing,
                              onPressed: () => setState(() => active = !active),
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UploadLanguageControls(
                                pilot: true,
                                language: state.language,
                                mixed: state.mixed,
                                onLanguage: state.controlsLocked
                                    ? null
                                    : notifier.setLanguage,
                                onMixed: state.controlsLocked
                                    ? null
                                    : notifier.setMixed,
                              ),
                              const Divider(height: 1, color: InkTone.elevated),
                              Semantics(
                                hint: state.anonymous
                                    ? 'Choose workspace'
                                    : 'Change workspace',
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    enableFeedback: false,
                                    minimumSize: const Size(0, 68),
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: _choose,
                                  child: Row(
                                    children: [
                                      const Text(
                                        'Save to',
                                        style: SobranoType.body,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            if (state.anonymous) ...[
                                              const Icon(
                                                Icons.lock_outline_rounded,
                                                color: InkTone.muted,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            Flexible(
                                              child: Text(
                                                state.anonymous
                                                    ? 'Personal'
                                                    : state
                                                          .selectedWorkspaceName!,
                                                textAlign: TextAlign.end,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: SobranoType.body
                                                    .copyWith(
                                                      color: InkTone.muted,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 21,
                                        color: InkTone.muted,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 26),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: Pulse.time(context, Pulse.select),
            child: _notice == null
                ? const SizedBox.shrink()
                : SobranoNotice(
                    _notice!,
                    kind: NoticeKind.success,
                    onClose: _dismiss,
                  ),
          ),
        ],
      ),
    );
  }
}

// Only fixtures have participant data. Never infer membership from contacts.
const _people = [
  ['AM', 'JK', 'LC', 'GB'],
  ['MS', 'SD', 'MT', 'JL', 'AW', 'AH'],
  ['HK', 'JL'],
  ['SD', 'RB', 'KS', 'YZ', 'AK'],
];

class _Chooser extends StatefulWidget {
  const _Chooser({this.initialId});
  final String? initialId;
  @override
  State<_Chooser> createState() => _ChooserState();
}

bool includesWorkspaceDate(DateTime createdAt, DateTimeRange? range) {
  if (range == null) return true;
  final local = createdAt.toLocal();
  final start = DateUtils.dateOnly(range.start);
  final end = range.end;
  // Calendar days may have 23 or 25 hours. Use the next local midnight.
  final nextDay = DateTime(end.year, end.month, end.day + 1);
  return !local.isBefore(start) && local.isBefore(nextDay);
}

class _ChooserState extends State<_Chooser> {
  late WorkspaceDto selected = _spaces.firstWhere(
    (w) => w.workspaceId == widget.initialId,
    orElse: () => _spaces.first,
  );
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  DateTimeRange? dates;
  @override
  Widget build(BuildContext context) {
    final rows = _spaces
        .where(
          (w) =>
              w.name.toLowerCase().contains(query.text.trim().toLowerCase()) &&
              includesWorkspaceDate(w.createdAt, dates),
        )
        .toList();
    final compact =
        MediaQuery.textScalerOf(context).scale(16) > 19 ||
        MediaQuery.sizeOf(context).width < 365;
    final search = SobranoField(
      hint: 'Search',
      icon: Icons.search_rounded,
      controller: query,
      onChanged: (_) => setState(() {}),
    );
    final filter = DateFilterButton(
      value: dates,
      onChanged: (d) => setState(() => dates = d),
      firstDate: DateTime(2026, 1),
      lastDate: DateTime(2026, 12, 31),
    );
    return ColoredBox(
      color: InkTone.surface,
      child: ListView(
        shrinkWrap: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Workspaces', style: SobranoType.title),
              ),
              IconButton(
                enableFeedback: false,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, semanticLabel: 'Close'),
              ),
            ],
          ),
          const SizedBox(height: Rhythm.m),
          if (compact || dates != null) ...[
            search,
            filter,
          ] else
            Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: 4),
                filter,
              ],
            ),
          const SizedBox(height: Rhythm.m),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Rhythm.xl),
              child: Text(
                'No matches. Try another name or date.',
                style: SobranoType.body,
              ),
            ),
          for (final space in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: CatalogCard(
                key: ValueKey(space.workspaceId),
                pilot: true,
                selected: space == selected,
                icon: Icons.folder_rounded,
                title: space.name,
                metadata: '${_people[_spaces.indexOf(space)].length} members',
                trailing: compact
                    ? null
                    : ContactFaces(
                        _people[_spaces.indexOf(space)],
                        active: space == selected,
                      ),
                onOpen: () {
                  FocusScope.of(context).unfocus();
                  setState(() => selected = space);
                },
              ),
            ),
          const SizedBox(height: Rhythm.l),
          SobranoButton(
            'Use workspace',
            onPressed: rows.contains(selected)
                ? () => Navigator.pop(context, (space: selected))
                : null,
          ),
          SobranoButton(
            'Use personal space',
            tone: ActionTone.quiet,
            onPressed: () => Navigator.pop(context, (space: null)),
          ),
        ],
      ),
    );
  }
}
