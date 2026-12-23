import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/sobrano.dart';
import '../../../core/theme/glass_widgets.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../data/dto/workspace_dto.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import 'workspace_notifier.dart';

typedef WorkspaceChoice = ({String id, WorkspaceDto? space});

/// Both modes keep only their draft selection inside the dialog.
Future<WorkspaceChoice?> showWorkspacePicker(
  BuildContext context,
  WidgetRef ref, {
  required String? selectedId,
  bool filter = false,
}) async {
  if (ref.exists(workspacesNotifierProvider) &&
      ref.read(workspacesNotifierProvider).status == WorkspacesStatus.loaded) {
    unawaited(ref.read(workspacesNotifierProvider.notifier).load());
  }
  final auth = ref.read(authNotifierProvider);
  final session = ref.read(sessionNotifierProvider);
  var invalidated = false;
  void invalidate() => invalidated = true;
  session.addListener(invalidate);
  try {
    final selection = await showSobranoDialog<WorkspaceChoice>(
      context,
      (_) => _WorkspacePicker(selectedId: selectedId, filter: filter),
    );
    return !context.mounted ||
            invalidated ||
            !identical(ref.read(authNotifierProvider), auth)
        ? null
        : selection;
  } finally {
    session.removeListener(invalidate);
  }
}

class _WorkspacePicker extends ConsumerStatefulWidget {
  const _WorkspacePicker({required this.selectedId, required this.filter});
  final String? selectedId;
  final bool filter;

  @override
  ConsumerState<_WorkspacePicker> createState() => _WorkspacePickerState();
}

class _WorkspacePickerState extends ConsumerState<_WorkspacePicker> {
  late String? _draft = widget.selectedId;
  String _query = '';
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void dismiss() {
      final route = ModalRoute.of(context);
      final nav = Navigator.of(context);
      Future.microtask(() {
        if (mounted && nav.mounted && route?.isActive == true) {
          nav.removeRoute(route!);
        }
      });
    }

    ref.listen(authNotifierProvider, (_, __) => dismiss());
    ref.listen(sessionNotifierProvider, (_, __) => dismiss());
    final state = ref.watch(workspacesNotifierProvider);
    final spaces = state.workspaces;
    if (!widget.filter && _draft == null && spaces.isNotEmpty) {
      _draft = spaces.first.workspaceId;
    }
    final query = _query.trim().toLowerCase();
    final visible = spaces
        .where((w) => w.name.toLowerCase().contains(query))
        .toList();
    final choice = visible.where((w) => w.workspaceId == _draft).firstOrNull;
    final personalVisible =
        widget.filter && 'personal workspace'.contains(query);
    final personal = personalVisible && _draft == 'personal';
    void apply() => Navigator.pop(context, (
      id: personal ? 'personal' : choice!.workspaceId,
      space: choice,
    ));
    void reset() =>
        Navigator.pop(context, (id: '', space: null as WorkspaceDto?));
    final primary = SobranoButton(
      widget.filter ? 'Filter' : 'Use workspace',
      onPressed: choice != null || personal ? apply : null,
    );
    final secondary = SobranoButton(
      widget.filter ? 'Reset' : 'Use personal space',
      tone: ActionTone.quiet,
      onPressed: reset,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        // The target does not depend on result count. The available height
        // already excludes keyboard insets and the safe area.
        final height = math.min(
          constraints.maxHeight,
          (widget.filter ? 448.0 : 514.0) + math.max(0, scale - 1) * 80,
        );
        final compact = height < 400;
        final inset = compact ? 10.0 : 18.0;
        final gap = compact ? 6.0 : 12.0;
        final inner = math.max(0.0, height - 2 * inset - 2 * gap);
        final headerBudget = math.min(inner * .40, 124 * scale);
        final footerBudget = math.min(
          inner * (widget.filter ? .31 : .42),
          (widget.filter ? 66.0 : 130.0) * scale,
        );
        // On very short screens scale the fixed chrome, not the list/whole dialog.
        Widget fixed(Widget child, double maxHeight) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: SizedBox(
              width: constraints.maxWidth - 2 * inset,
              child: child,
            ),
          ),
        );
        return SizedBox(
          width: constraints.maxWidth,
          height: height,
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                fixed(
                  Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.filter ? 'Workspace filter' : 'Workspaces',
                              style: SobranoType.title,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      SizedBox(height: gap),
                      SobranoField(
                        hint: 'Search',
                        icon: Icons.search,
                        onChanged: (value) {
                          setState(() => _query = value);
                          if (_scroll.hasClients) _scroll.jumpTo(0);
                        },
                      ),
                    ],
                  ),
                  headerBudget,
                ),
                SizedBox(height: gap),
                Expanded(
                  child: ListView(
                    key: const ValueKey('workspace-picker-list'),
                    controller: _scroll,
                    padding: EdgeInsets.zero,
                    children: [
                      if (state.status == WorkspacesStatus.loading)
                        const LinearProgressIndicator()
                      else if (state.status == WorkspacesStatus.error)
                        TextButton(
                          onPressed: ref
                              .read(workspacesNotifierProvider.notifier)
                              .load,
                          child: const Text('Retry'),
                        )
                      else if (visible.isEmpty && !personalVisible)
                        Padding(
                          padding: const EdgeInsets.all(18),
                          child: Text(
                            spaces.isEmpty ? 'No workspaces yet' : 'No matches',
                          ),
                        ),
                      if (personalVisible)
                        CatalogCard(
                          key: const ValueKey('personal-workspace-option'),
                          selected: personal,
                          icon: Icons.person_outline,
                          title: 'Personal workspace',
                          metadata: '',
                          onOpen: () => setState(() => _draft = 'personal'),
                        ),
                      for (final space in visible)
                        CatalogCard(
                          key: ValueKey(space.workspaceId),
                          selected: space == choice,
                          icon: Icons.folder_outlined,
                          title: space.name,
                          metadata: space.contactLabel,
                          trailing:
                              MediaQuery.textScalerOf(context).scale(16) > 20
                              ? null
                              : ContactFaces(
                                  space.initials,
                                  active: space == choice,
                                ),
                          onOpen: () =>
                              setState(() => _draft = space.workspaceId),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: gap),
                fixed(
                  widget.filter
                      ? Row(
                          children: [
                            Expanded(child: primary),
                            const SizedBox(width: 10),
                            Expanded(child: secondary),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            primary,
                            const SizedBox(height: 10),
                            secondary,
                          ],
                        ),
                  footerBudget,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
