import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/shell/system_notice.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/theme/sobrano_controls.dart';
import '../../../shared/providers/providers.dart';
import '../../auth/presentation/auth_notifier.dart';
import '../data/workspace_api.dart';
import 'membership.dart';

typedef MembershipAction = Future<void> Function(Membership, String);

class IncomingInvitationsDialog extends ConsumerStatefulWidget {
  const IncomingInvitationsDialog({
    super.key,
    required this.onAction,
    required this.activeActions,
  });
  final MembershipAction onAction;
  final ValueNotifier<Set<String>> activeActions;

  @override
  ConsumerState<IncomingInvitationsDialog> createState() =>
      _IncomingInvitationsDialogState();
}

class _IncomingInvitationsDialogState
    extends ConsumerState<IncomingInvitationsDialog>
    with WidgetsBindingObserver {
  final _list = GlobalKey<AnimatedListState>();
  final _items = <Membership>[];
  final _busy = <String>{};
  final _confirmed = <String>{};
  Timer? _timer, _emptyTimer;
  bool _settlingEmpty = false;
  bool _loading = true;
  bool _ready = false;
  String? _loadError;
  final _actionErrors = <String, String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.activeActions.addListener(_actionsChanged);
    ref.listenManual(membershipsProvider, (_, next) {
      if (!mounted || !_ready) return;
      if (next.isLoading) {
        setState(() => _loading = true);
        return;
      }
      if (next.hasError) {
        _timer?.cancel();
        setState(() {
          _loading = false;
          _loadError = 'Could not load invitations.';
        });
        return;
      }
      final pending = next.requireValue
          .where((m) => m.role == 'pending' && !_confirmed.contains(m.id))
          .toList();
      setState(() {
        _loading = false;
        _loadError = null;
        _sync(pending);
      });
      _schedule(pending);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ready = true;
      _reload();
    });
  }

  void _actionsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.activeActions.removeListener(_actionsChanged);
    _timer?.cancel();
    _emptyTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _ready) _reload();
  }

  void _reload() {
    if (!mounted) return;
    _timer?.cancel();
    ref.invalidate(membershipsProvider);
  }

  // The backend alone decides whether an invitation is pending. The server
  // timestamps tell us when to ask it again; no local validity period or clock.
  void _schedule(List<Membership> pending) {
    _timer?.cancel();
    var delay = const Duration(seconds: 15);
    for (final item in pending) {
      final expiry = item.expiresAt;
      final server = item.serverTime;
      if (expiry == null || server == null) continue;
      final remaining =
          expiry.difference(server) + const Duration(milliseconds: 100);
      if (remaining < delay) delay = remaining;
    }
    if (delay < const Duration(milliseconds: 250)) {
      delay = const Duration(milliseconds: 250);
    }
    _timer = Timer(delay, _reload);
  }

  void _remove(int index) {
    final item = _items.removeAt(index);
    _actionErrors.remove(item.id);
    final duration = Pulse.time(context, Pulse.select);
    if (_items.isEmpty && duration != Duration.zero) {
      _emptyTimer?.cancel();
      _settlingEmpty = true;
      _emptyTimer = Timer(duration, () {
        if (mounted) setState(() => _settlingEmpty = false);
      });
    }
    _list.currentState?.removeItem(
      index,
      (_, animation) => _transition(
        animation,
        IgnorePointer(child: _InvitationCard(item: item, busy: true)),
      ),
      duration: duration,
    );
  }

  void _sync(List<Membership> pending) {
    final ids = pending.map((m) => m.id).toSet();
    for (var i = _items.length - 1; i >= 0; i--) {
      if (!ids.contains(_items[i].id)) _remove(i);
    }
    for (var i = 0; i < pending.length; i++) {
      final item = pending[i];
      final previous = _items.indexWhere((m) => m.id == item.id);
      if (previous == i) {
        _items[i] = item;
        continue;
      }
      if (previous >= 0) {
        _items.removeAt(previous);
        _list.currentState?.removeItem(
          previous,
          (_, __) => const SizedBox.shrink(),
          duration: Duration.zero,
        );
      }
      _items.insert(i, item);
      _list.currentState?.insertItem(
        i,
        duration: Pulse.time(context, Pulse.select),
      );
    }
  }

  Future<void> _act(Membership item, String action) async {
    if (_busy.contains(item.id) ||
        widget.activeActions.value.contains(item.id) ||
        _loading ||
        _loadError != null ||
        _confirmed.contains(item.id)) {
      return;
    }
    setState(() {
      _busy.add(item.id);
      _actionErrors.remove(item.id);
    });
    try {
      await widget.onAction(item, action);
      if (!mounted) return;
      setState(() {
        _confirmed.add(item.id);
        final index = _items.indexWhere((m) => m.id == item.id);
        if (index >= 0) _remove(index);
      });
    } catch (error) {
      if (!mounted) return;
      final message = error is AppException
          ? error.message
          : 'Could not complete the action. Try again.';
      SystemNoticeHost.of(context)?.show(message);
      setState(() => _actionErrors[item.id] = message);
      // The server may have expired or withdrawn the invitation in the meantime.
      _reload();
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  void _dismissSession() {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    Future.microtask(() {
      if (mounted && navigator.mounted && route?.isActive == true) {
        navigator.removeRoute(route!);
      }
    });
  }

  Widget _transition(Animation<double> animation, Widget child) =>
      SizeTransition(
        sizeFactor: animation.drive(CurveTween(curve: Curves.easeInOutCubic)),
        child: FadeTransition(
          opacity: animation,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    ref.listen(authNotifierProvider, (_, __) => _dismissSession());
    ref.listen(sessionNotifierProvider, (_, __) => _dismissSession());
    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        key: const ValueKey('invitations-dialog'),
        width: double.infinity,
        height: math.min(626, constraints.maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Invitations',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SobranoType.recordingHeading.copyWith(
                        fontSize: 24,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close invitations',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
              if (_loadError != null)
                Row(
                  children: [
                    Expanded(
                      child: Text(_loadError!, style: SobranoType.caption),
                    ),
                    TextButton(
                      onPressed: _loading ? null : _reload,
                      child: const Text('Retry invitations'),
                    ),
                  ],
                ),
              Expanded(
                child: Stack(
                  children: [
                    Visibility(
                      visible: _loadError == null,
                      maintainState: true,
                      child: AnimatedList(
                        key: _list,
                        initialItemCount: _items.length,
                        padding: EdgeInsets.zero,
                        itemBuilder: (_, index, animation) {
                          final item = _items[index];
                          return _transition(
                            animation,
                            _InvitationCard(
                              key: ValueKey(item.id),
                              item: item,
                              busy:
                                  _busy.contains(item.id) ||
                                  widget.activeActions.value.contains(
                                    item.id,
                                  ) ||
                                  _loading ||
                                  _loadError != null,
                              error: _actionErrors[item.id],
                              onAccept: () => _act(item, 'accept'),
                              onDecline: () => _act(item, 'decline'),
                            ),
                          );
                        },
                      ),
                    ),
                    if (_items.isEmpty && _loading)
                      const Center(child: CircularProgressIndicator())
                    else if (_items.isEmpty &&
                        !_settlingEmpty &&
                        _loadError == null)
                      IgnorePointer(
                        child: Center(
                          child: Text(
                            'No invitations yet',
                            style: SobranoType.caption.copyWith(
                              fontFamily: 'Manrope',
                            ),
                          ),
                        ),
                      ),
                    if (_items.isNotEmpty && _loading)
                      const Align(
                        alignment: Alignment.topCenter,
                        child: IgnorePointer(
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({
    super.key,
    required this.item,
    required this.busy,
    this.onAccept,
    this.onDecline,
    this.error,
  });
  final Membership item;
  final bool busy;
  final VoidCallback? onAccept, onDecline;
  final String? error;

  static const _text = TextStyle(
    fontFamily: 'Manrope',
    color: Colors.black,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SobranoAvatar(
                label: item.label,
                image: item.avatar == null ? null : MemoryImage(item.avatar!),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      item.email ?? 'Email unavailable',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text.copyWith(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text('Invited you to join', style: _text),
          Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _text.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(error!, style: _text.copyWith(fontSize: 12)),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF666666),
                    disabledForegroundColor: Colors.white,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    shape: const StadiumBorder(),
                    textStyle: _text,
                  ),
                  onPressed: busy ? null : onAccept,
                  child: const Text('Accept'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black,
                    disabledForegroundColor: Colors.black54,
                    side: const BorderSide(color: Colors.black),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    shape: const StadiumBorder(),
                    textStyle: _text,
                  ),
                  onPressed: busy ? null : onDecline,
                  child: const Text('Decline'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
