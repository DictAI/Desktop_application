import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'sobrano.dart';

/// Shared swipe interaction for library and workspace cards.
class SwipeActionCard extends StatefulWidget {
  const SwipeActionCard({
    super.key,
    required this.id,
    required this.openCard,
    required this.enabled,
    required this.onEdit,
    required this.onDelete,
    required this.editTooltip,
    required this.deleteTooltip,
    required this.builder,
    this.onOpen,
  });
  final String id;
  final ValueNotifier<String?> openCard;
  final bool enabled;
  final Future<void> Function() onEdit, onDelete;
  final String editTooltip, deleteTooltip;
  final Widget Function(VoidCallback?) builder;
  final VoidCallback? onOpen;

  @override
  State<SwipeActionCard> createState() => _SwipeActionCardState();
}

class _SwipeActionCardState extends State<SwipeActionCard>
    with SingleTickerProviderStateMixin {
  static const _reveal = 76.0;
  static const _gap = 8.0;
  static const _openThreshold = 34.0;
  late final _motion = AnimationController.unbounded(vsync: this);
  double _start = 0;
  bool _dragging = false, _acting = false;

  String get _id => widget.id;
  bool get _canManage => widget.enabled;

  @override
  void initState() {
    super.initState();
    widget.openCard.addListener(_syncOpen);
  }

  @override
  void didUpdateWidget(covariant SwipeActionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openCard != widget.openCard) {
      oldWidget.openCard.removeListener(_syncOpen);
      widget.openCard.addListener(_syncOpen);
      _syncOpen();
    }
    if (!_canManage) _settle(0);
  }

  @override
  void dispose() {
    widget.openCard.removeListener(_syncOpen);
    _motion.dispose();
    super.dispose();
  }

  void _syncOpen() {
    if (widget.openCard.value != _id) {
      _dragging = false;
      _settle(0);
    }
  }

  void _settle(double target) {
    _motion.animateTo(
      target,
      duration: Pulse.time(context, Pulse.select),
      curve: Curves.easeOutCubic,
    );
  }

  void _close() {
    _dragging = false;
    if (widget.openCard.value == _id) widget.openCard.value = null;
    _settle(0);
  }

  void _cancelDrag() {
    if (_dragging) _close();
  }

  void _startDrag(DragStartDetails details) {
    if (!_canManage || _acting) return;
    widget.openCard.value = _id;
    _motion.stop();
    _start = _motion.value;
    _dragging = true;
  }

  void _endDrag(DragEndDetails details, double width) {
    if (!_dragging) return;
    _dragging = false;
    final displacement = _motion.value;
    final velocity = details.primaryVelocity ?? 0;
    final direction = displacement.sign;
    final crossed = displacement.abs() >= math.max(126, width * .46);
    final fast =
        displacement.abs() >= _reveal &&
        velocity.abs() >= 900 &&
        velocity.sign == direction &&
        (displacement - _start).abs() >= 50;
    if (_canManage && (crossed || fast)) {
      _perform(delete: direction < 0);
    } else if (displacement.abs() >=
        (_start.abs() >= _openThreshold
            ? _reveal - _openThreshold
            : _openThreshold)) {
      _settle(direction * _reveal);
    } else {
      _close();
    }
  }

  Future<void> _perform({required bool delete}) async {
    if (!_canManage || _acting) return;
    _acting = true;
    _settle(delete ? -_reveal : _reveal);
    try {
      await (delete ? widget.onDelete() : widget.onEdit());
    } finally {
      if (mounted) {
        _acting = false;
        _close();
      }
    }
  }

  void _open() {
    if (widget.openCard.value == _id) {
      _close();
      return;
    }
    widget.openCard.value = null;
    widget.onOpen?.call();
  }

  Widget _action({required bool delete, required double width}) => SizedBox(
    width: width,
    child: IconButton(
      tooltip: delete ? widget.deleteTooltip : widget.editTooltip,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        shape: const StadiumBorder(),
        splashFactory: NoSplash.splashFactory,
        overlayColor: Colors.transparent,
      ),
      onPressed: () => _perform(delete: delete),
      icon: Icon(
        delete ? Icons.delete_outline_rounded : Icons.edit_outlined,
        size: 25,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final content = widget.builder(widget.onOpen == null ? null : _open);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: _canManage && !_acting
              ? <Type, GestureRecognizerFactory>{
                  _CardSwipeRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        _CardSwipeRecognizer
                      >(
                        () => _CardSwipeRecognizer(),
                        (recognizer) => recognizer
                          ..screenWidth = MediaQuery.sizeOf(context).width
                          ..dragStartBehavior = DragStartBehavior.down
                          ..onStart = _startDrag
                          ..onUpdate = (details) {
                            if (!_dragging) return;
                            _motion.value =
                                (_motion.value + (details.primaryDelta ?? 0))
                                    .clamp(-width, width);
                          }
                          ..onEnd = ((details) => _endDrag(details, width))
                          ..onCancel = _cancelDrag
                          ..onPointerCancelled = _cancelDrag,
                      ),
                }
              : const <Type, GestureRecognizerFactory>{},
          child: AnimatedBuilder(
            animation: _motion,
            child: content,
            builder: (context, child) {
              final offset = _motion.value;
              return ClipRect(
                child: Stack(
                  children: [
                    if (_canManage && offset.abs() > _gap)
                      Positioned(
                        top: 0,
                        bottom: 0,
                        left: offset > 0 ? 0 : null,
                        right: offset < 0 ? 0 : null,
                        child: _action(
                          delete: offset < 0,
                          width: math.max(_reveal - _gap, offset.abs() - _gap),
                        ),
                      ),
                    Transform.translate(
                      offset: Offset(offset, 0),
                      child: child,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Enters the same arena as the shell and the vertical scrollable. The child
/// wins horizontal movement, while edge starts remain available to iOS back.
class _CardSwipeRecognizer extends HorizontalDragGestureRecognizer {
  double screenWidth = 0;
  VoidCallback? onPointerCancelled;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.position.dx > 24 &&
      event.position.dx < screenWidth - 24 &&
      super.isPointerAllowed(event);
  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) onPointerCancelled?.call();
    super.handleEvent(event);
  }
}
