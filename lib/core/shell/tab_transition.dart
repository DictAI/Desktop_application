import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

const tabMotionDuration = Duration(milliseconds: 280);
const tabMotionCurve = Curves.easeInOutCubic;

/// GoRouter is the authoritative selected branch. This controller only owns
/// its continuous visual position, including an uncommitted interactive drag.
class TabMotionController extends ChangeNotifier {
  TabMotionController({
    required TickerProvider vsync,
    required int index,
    required int count,
  }) : _index = index,
       _count = count,
       _animation = AnimationController.unbounded(
         vsync: vsync,
         value: index.toDouble(),
       ) {
    _animation.addListener(notifyListeners);
  }

  final AnimationController _animation;
  final int _count;
  int _index;
  bool _dragging = false;
  double _dragStartPosition = 0;
  Timer? _pendingSettle;

  double get position => _animation.value;
  int get committedIndex => _index;
  bool get canBeginDrag => (position - _index).abs() <= 1;

  void syncRoute(int index, {required bool animate}) {
    if (index == _index) {
      if (!animate && !_dragging && _pendingSettle == null) {
        _animation.value = index.toDouble();
      }
      return;
    }
    _pendingSettle?.cancel();
    _pendingSettle = null;
    _index = index;
    _dragging = false;
    _settle(animate: animate);
  }

  bool beginDrag() {
    // A rapid adjacent swipe can pick up an in-flight transition. Do not
    // jump across a non-adjacent transition that is still more than a page away.
    if (!canBeginDrag) return false;
    _pendingSettle?.cancel();
    _pendingSettle = null;
    _animation.stop();
    _dragging = true;
    _dragStartPosition = position;
    return true;
  }

  void dragBy(double deltaPages) {
    if (!_dragging) return;
    final low = (_index - 1).clamp(0, _count - 1).toDouble();
    final high = (_index + 1).clamp(0, _count - 1).toDouble();
    _animation.value = (position + deltaPages).clamp(low, high);
  }

  /// Return to the authoritative route while its async redirect/onExit runs.
  /// If the router commits, syncRoute interrupts this settle from the same
  /// fractional position. If the guard rejects the route, no visual state sticks.
  int? endDrag(double velocityPages, {required bool animate}) {
    if (!_dragging) return null;
    final displacement = position - _dragStartPosition;
    final direction = displacement.sign.toInt();
    final fast =
        velocityPages.abs() >= 1.4 &&
        velocityPages.sign == displacement.sign &&
        displacement.abs() >= .045;
    final target = direction != 0 && (displacement.abs() >= .28 || fast)
        ? (_index + direction).clamp(0, _count - 1)
        : _index;
    _dragging = false;
    if (target == _index) {
      _settle(animate: animate);
      return null;
    }
    // Normal navigation commits quickly; briefly keep the exact release
    // position rather than recoiling before an async redirect resolves.
    // A denied/delayed guard still returns to the committed branch.
    _pendingSettle = Timer(const Duration(milliseconds: 100), () {
      _pendingSettle = null;
      _settle(animate: animate);
    });
    return target;
  }

  void cancelDrag({required bool animate}) {
    if (!_dragging && _pendingSettle == null) return;
    _pendingSettle?.cancel();
    _pendingSettle = null;
    _dragging = false;
    _settle(animate: animate);
  }

  void _settle({required bool animate}) {
    if (!animate || (position - _index).abs() < .0001) {
      _animation.value = _index.toDouble();
      return;
    }
    final fraction = (position - _index).abs().clamp(.35, 1.0);
    _animation.animateTo(
      _index.toDouble(),
      duration: Duration(
        milliseconds: (tabMotionDuration.inMilliseconds * fraction).round(),
      ),
      curve: tabMotionCurve,
    );
  }

  @override
  void dispose() {
    _pendingSettle?.cancel();
    _animation.dispose();
    super.dispose();
  }
}

/// One controller above both the retained branch viewport and the tab bar.
/// The router, not a page index or a gesture, commits the selection.
class TabMotionHost extends StatefulWidget {
  const TabMotionHost({
    super.key,
    required this.index,
    required this.count,
    required this.canSwipe,
    required this.onNavigate,
    required this.builder,
  });

  final int index;
  final int count;
  final bool canSwipe;
  final ValueChanged<int> onNavigate;
  final Widget Function(BuildContext, TabMotionController) builder;

  static TabMotionController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TabMotionScope>()?.motion;

  static _TabMotionScope? _scopeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TabMotionScope>();

  @override
  State<TabMotionHost> createState() => _TabMotionHostState();
}

class _TabMotionHostState extends State<TabMotionHost>
    with SingleTickerProviderStateMixin {
  late final _motion = TabMotionController(
    vsync: this,
    index: widget.index,
    count: widget.count,
  );

  bool get _animate =>
      !MediaQuery.disableAnimationsOf(context) &&
      (Theme.of(context).platform == TargetPlatform.iOS ||
          MediaQuery.sizeOf(context).width < 600);

  @override
  void didUpdateWidget(covariant TabMotionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.canSwipe && oldWidget.canSwipe) {
      _motion.cancelDrag(animate: _animate);
    }
    _motion.syncRoute(widget.index, animate: _animate);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _TabMotionScope(
    motion: _motion,
    canSwipe: widget.canSwipe,
    animate: _animate,
    onNavigate: widget.onNavigate,
    child: Builder(builder: (context) => widget.builder(context, _motion)),
  );
}

class _TabMotionScope extends InheritedWidget {
  const _TabMotionScope({
    required this.motion,
    required this.canSwipe,
    required this.animate,
    required this.onNavigate,
    required super.child,
  });
  final TabMotionController motion;
  final bool canSwipe;
  final bool animate;
  final ValueChanged<int> onNavigate;

  @override
  bool updateShouldNotify(_TabMotionScope oldWidget) =>
      motion != oldWidget.motion ||
      canSwipe != oldWidget.canSwipe ||
      animate != oldWidget.animate ||
      onNavigate != oldWidget.onNavigate;
}

/// Retains every visited branch navigator. A continuous translated strip
/// behaves like PageView without treating an uncommitted swipe as navigation.
class TabTransition extends StatelessWidget {
  const TabTransition({
    super.key,
    required this.index,
    required this.children,
    this.loaded,
  });

  final int index;
  final List<Widget> children;

  /// GoRouter 13 lazily constructs a branch navigator on its first commit.
  final List<bool>? loaded;

  @override
  Widget build(BuildContext context) {
    final scope = TabMotionHost._scopeOf(context);
    if (scope != null) return _viewport(scope);
    // Standalone/desktop shell: preserve retained navigators without exposing
    // horizontal gestures outside the mobile tab bar.
    return TabMotionHost(
      index: index,
      count: children.length,
      canSwipe: false,
      onNavigate: (_) {},
      builder: (context, _) => _viewport(TabMotionHost._scopeOf(context)!),
    );
  }

  Widget _viewport(_TabMotionScope scope) => _SwipeViewport(
    scope: scope,
    index: index,
    loaded: loaded,
    children: children,
  );
}

/// A regular horizontal recognizer in the gesture arena (not a raw pointer
/// listener). Descendant Dismissibles, sliders and horizontal Scrollables get
/// first opportunity; vertical drag recognizers still win vertical movement.
/// Reserve both screen edges before entering the arena for native back gestures.
class _TabSwipeRecognizer extends HorizontalDragGestureRecognizer {
  double width = 0;
  VoidCallback? onPointerCancelled;
  bool Function()? canStart;
  int? _pointer;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _pointer == null &&
      (canStart?.call() ?? false) &&
      event.localPosition.dx > 24 &&
      event.localPosition.dx < width - 24 &&
      super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _pointer = event.pointer;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    // Flutter reports an accepted PointerCancelEvent as onEnd. Cancel the
    // provisional motion before it has any chance to commit a route.
    if (event is PointerCancelEvent) onPointerCancelled?.call();
    super.handleEvent(event);
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointer = null;
    }
  }

  @override
  void rejectGesture(int pointer) {
    super.rejectGesture(pointer);
    if (_pointer == pointer) _pointer = null;
  }
}

class _SwipeViewport extends StatelessWidget {
  const _SwipeViewport({
    required this.scope,
    required this.index,
    required this.loaded,
    required this.children,
  });
  final _TabMotionScope scope;
  final int index;
  final List<bool>? loaded;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final motion = scope.motion;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final canSwipe =
            scope.canSwipe &&
            width > 48 &&
            MediaQuery.viewInsetsOf(context).bottom == 0;
        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: canSwipe
              ? <Type, GestureRecognizerFactory>{
                  _TabSwipeRecognizer:
                      GestureRecognizerFactoryWithHandlers<_TabSwipeRecognizer>(
                        () => _TabSwipeRecognizer()
                          ..supportedDevices = const {
                            PointerDeviceKind.touch,
                            PointerDeviceKind.stylus,
                            PointerDeviceKind.invertedStylus,
                          },
                        (recognizer) {
                          recognizer
                            ..width = width
                            ..dragStartBehavior = DragStartBehavior.down;
                          recognizer.canStart = () => motion.canBeginDrag;
                          recognizer.onStart = (_) {
                            motion.beginDrag();
                          };
                          recognizer.onUpdate = (details) {
                            motion.dragBy(-(details.primaryDelta ?? 0) / width);
                          };
                          recognizer.onEnd = (details) {
                            final target = motion.endDrag(
                              -(details.primaryVelocity ?? 0) / width,
                              animate: scope.animate,
                            );
                            if (target != null) {
                              scope.onNavigate(target);
                            }
                          };
                          recognizer.onCancel = () =>
                              motion.cancelDrag(animate: scope.animate);
                          recognizer.onPointerCancelled = recognizer.onCancel;
                        },
                      ),
                }
              : const <Type, GestureRecognizerFactory>{},
          child: AnimatedBuilder(
            animation: motion,
            builder: (context, _) => ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (var i = 0; i < children.length; i++)
                    _tile(context, i, i - motion.position),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _tile(BuildContext context, int i, double offset) {
    final visible = offset.abs() < 1;
    return Offstage(
      key: ValueKey(i),
      offstage: i != index && !visible,
      child: TickerMode(
        enabled: visible,
        child: ExcludeFocus(
          excluding: i != index,
          child: ExcludeSemantics(
            excluding: i != index,
            child: IgnorePointer(
              ignoring: i != index,
              child: FractionalTranslation(
                translation: Offset(offset, 0),
                child: Material(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      children[i],
                      if (visible && i != index && loaded?[i] == false)
                        const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
