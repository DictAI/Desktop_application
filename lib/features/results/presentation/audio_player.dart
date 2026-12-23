import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/shell/system_notice.dart';
import '../../../core/theme/sobrano.dart';
import '../../../core/lifecycle/ios_lifecycle_observer.dart';
import '../../../shared/providers/providers.dart';
import '../data/original_audio_cache.dart';

/// One native playback owner. The bridge reserves capture before requesting
/// this stop callback; ACK follows *all* prior plugin commands and disposal.
final class IosPlaybackCoordinator {
  IosPlaybackCoordinator({
    MethodChannel channel = const MethodChannel('com.dictai/ios_playback'),
  }) : _channel = channel {
    _channel.setMethodCallHandler(_nativeCall);
  }
  final MethodChannel _channel;
  String? _owner;
  Future<void> Function()? _stop;
  Future<void> _acquisitions = Future.value();

  Future<void> _nativeCall(MethodCall call) async {
    if (call.method != 'stopForCapture' && call.method != 'stopForSystem') {
      throw MissingPluginException();
    }
    final args = call.arguments;
    if (args is! Map || args['id'] != _owner) return;
    await _stop?.call();
  }

  Future<void> acquire(String id, Future<void> Function() stop) {
    final acquired = _acquisitions.then((_) => _acquire(id, stop));
    _acquisitions = acquired.then(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return acquired;
  }

  Future<void> _acquire(String id, Future<void> Function() stop) async {
    if (_owner != null && _owner != id) await _stop?.call();
    _owner = id;
    _stop = stop;
    try {
      await _channel.invokeMethod<void>('acquire', {'id': id});
    } on PlatformException {
      if (_owner == id) {
        _owner = null;
        _stop = null;
      }
      throw const ValidationException(
        'Wait for recording or the system interruption to end.',
      );
    }
  }

  Future<void> release(String id) async {
    // Even stale release is identity-checked natively; it cannot deactivate
    // another playback owner or a recorder that has already started.
    await _channel.invokeMethod<void>('release', {'id': id});
    if (_owner == id) {
      _owner = null;
      _stop = null;
    }
  }
}

/// Commands to the decoder are serialized. Revocation increments the epoch
/// synchronously, then waits for in-flight native preparation before release.
final class ResultAudioController extends ChangeNotifier {
  ResultAudioController({
    required OriginalAudioCache cache,
    required this.audioId,
    required this.jobId,
    required bool Function() isCurrentSession,
    IosPlaybackCoordinator? coordinator,
    IosLifecycleObserver? lifecycle,
    AudioPlayer Function()? playerFactory,
  }) : _cache = cache,
       _isCurrentSession = isCurrentSession,
       _coordinator = coordinator,
       _lifecycle = lifecycle,
       _playerFactory = playerFactory ?? AudioPlayer.new {
    _lifecycle?.addListener(_lifecycleChanged);
  }

  final OriginalAudioCache _cache;
  final String audioId;
  final String jobId;
  final bool Function() _isCurrentSession;
  final IosPlaybackCoordinator? _coordinator;
  final IosLifecycleObserver? _lifecycle;
  final AudioPlayer Function() _playerFactory;
  final String _id =
      'playback-${DateTime.now().microsecondsSinceEpoch}-${++_next}';
  static int _next = 0;
  AudioPlayer? _player;
  OriginalAudioLease? _lease;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Future<void> _tail = Future.value();
  int _epoch = 0;
  bool _closed = false;
  bool _disposed = false;
  bool loading = false;
  bool playing = false;
  Duration? duration;
  Duration position = Duration.zero;
  String? errorMessage;

  bool get _current => !_closed && _isCurrentSession();
  bool get _foreground => _lifecycle?.isForeground ?? true;
  bool _active(int epoch) => _current && _foreground && _epoch == epoch;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _queue(Future<void> Function() command) {
    final result = _tail.then((_) => command());
    _tail = result.then((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<void> toggle() {
    if (!_current || !_foreground || loading) return Future.value();
    final epoch = _epoch;
    loading = true;
    errorMessage = null;
    _notify();
    return _queue(() async {
      try {
        if (!_active(epoch)) return;
        if (playing) {
          await _player?.pause();
          if (!_active(epoch)) return;
          playing = false;
          return;
        }
        if (_player == null) {
          _lease = await _cache.acquire(audioId, jobId);
          if (!_active(epoch)) return;
          await _coordinator?.acquire(_id, stop);
          if (!_active(epoch)) return;
          final player = _playerFactory();
          _player = player;
          _subscriptions.add(
            player.onDurationChanged.listen(
              (value) {
                if (_current &&
                    identical(_player, player) &&
                    value > Duration.zero) {
                  duration = value;
                  _notify();
                }
              },
              // These derived streams also forward eventStream errors. The
              // single raw subscription below owns reporting and teardown.
              onError: (Object _) {},
            ),
          );
          _subscriptions.add(
            player.onPositionChanged.listen((value) {
              if (_current && identical(_player, player)) {
                position = value;
                _notify();
              }
            }, onError: (Object _) {}),
          );
          _subscriptions.add(
            player.onPlayerComplete.listen((_) {
              if (_current && identical(_player, player)) {
                playing = false;
                position = Duration.zero;
                _notify();
              }
            }, onError: (Object _) {}),
          );
          _subscriptions.add(
            player.eventStream.listen(
              (_) {},
              onError: (Object _) {
                if (_current && identical(_player, player)) {
                  errorMessage = 'Could not play the recording.';
                  unawaited(stop().catchError((Object _) {}));
                }
              },
            ),
          );
          await player.setAudioContext(AudioContext(iOS: AudioContextIOS()));
          if (!_active(epoch)) return;
          await player.setReleaseMode(ReleaseMode.stop);
          if (!_active(epoch)) return;
          await player.setSourceDeviceFile(
            _lease!.file.path,
            mimeType: 'audio/wav',
          );
          if (!_active(epoch)) return;
          final actual = await player.getDuration();
          if (!_active(epoch)) return;
          if (actual != null && actual > Duration.zero) duration = actual;
        }
        await _player!.resume();
        if (!_active(epoch)) return;
        playing = true;
      } catch (error) {
        if (_current && _epoch == epoch) {
          errorMessage = error is AppException
              ? error.message
              : 'Could not open the recording. Try again.';
        }
        // A button callback must not leak an unhandled teardown Future. Native
        // stop() still propagates failure so capture cannot ACK unsafe cleanup.
        try {
          await _stopDecoder();
        } catch (_) {
          if (_current) {
            errorMessage = 'Could not release the audio player. Try again.';
          }
        }
      } finally {
        if (_epoch == epoch) loading = false;
        _notify();
      }
    });
  }

  Future<void> seek(Duration value) => _seek(() => value);

  Future<void> seekBy(Duration delta) => _seek(() => position + delta);

  Future<void> _seek(Duration Function() target) {
    final epoch = _epoch;
    return _queue(() async {
      if (!_active(epoch) || _player == null || duration == null) return;
      final micros = target().inMicroseconds.clamp(0, duration!.inMicroseconds);
      try {
        await _player!.seek(Duration(microseconds: micros));
        if (_active(epoch)) position = Duration(microseconds: micros);
      } catch (_) {
        if (_active(epoch)) {
          errorMessage = 'Could not seek in the recording.';
        }
      }
      _notify();
    });
  }

  Future<void> _stopDecoder() async {
    final player = _player;
    // If native disposal fails, preserve ownership and lease for safe retry.
    if (player != null) {
      await player.stop();
      try {
        await player.dispose();
      } catch (_) {
        // audioplayers marks disposed only after stop/release settled. A final
        // plugin bookkeeping failure cannot make its released input live again.
        if (player.state != PlayerState.disposed) rethrow;
        if (!_closed) {
          errorMessage =
              'Playback stopped, but the player could not release all resources.';
        }
      }
      _player = null;
    }
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _coordinator?.release(_id);
    await _lease?.release();
    _lease = null;
    playing = false;
    duration = null;
    position = Duration.zero;
  }

  Future<void> stop() {
    ++_epoch;
    loading = false;
    return _queue(() async {
      try {
        await _stopDecoder();
      } catch (_) {
        if (!_closed) {
          errorMessage = 'Could not stop the recording playback. Try again.';
        }
        rethrow;
      } finally {
        _notify();
      }
    });
  }

  void _lifecycleChanged() {
    if (!_foreground) unawaited(stop().catchError((Object _) {}));
  }

  Future<void> close() {
    _closed = true;
    return stop();
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.removeListener(_lifecycleChanged);
    unawaited(close().catchError((Object _) {}));
    super.dispose();
  }
}

/// The same monochrome share affordance is used for audio and the active text pane.
class ResultShareButton extends StatelessWidget {
  const ResultShareButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.size = 40,
  });
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        disabledBackgroundColor: InkTone.elevated,
        disabledForegroundColor: InkTone.disabled,
        shape: const CircleBorder(),
        overlayColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        padding: EdgeInsets.zero,
      ),
      icon: const Icon(Icons.ios_share_rounded, size: 21),
    ),
  );
}

class ResultAudioPlayer extends ConsumerStatefulWidget {
  const ResultAudioPlayer({
    super.key,
    required this.session,
    required this.audioId,
    required this.jobId,
    this.available = true,
    this.onShare,
    this.durationHint,
    this.compact = false,
  });
  final BatchSession session;
  final String audioId;
  final String jobId;
  final bool available, compact;
  final VoidCallback? onShare;
  final Duration? durationHint;

  @override
  ConsumerState<ResultAudioPlayer> createState() => _ResultAudioPlayerState();
}

class _ResultAudioPlayerState extends ConsumerState<ResultAudioPlayer> {
  double? _scrub;

  @override
  void didUpdateWidget(covariant ResultAudioPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.audioId != oldWidget.audioId || widget.jobId != oldWidget.jobId)
      _scrub = null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = resultAudioControllerProvider((
      session: widget.session,
      audioId: widget.audioId,
      jobId: widget.jobId,
    ));
    final player = ref.watch(provider);
    final notices = SystemNoticeHost.of(context);
    ref.listen(provider.select((player) => player.errorMessage), (_, error) {
      if (error != null) notices?.show(error);
    });
    final duration = player.duration ?? widget.durationHint;
    final maximum = duration?.inMilliseconds.toDouble() ?? 0;
    final position = (_scrub ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, maximum);
    final canSeek =
        widget.available &&
        !player.loading &&
        player.duration != null &&
        maximum > 0;
    final side = widget.compact ? 40.0 : 48.0;
    final center = widget.compact ? 50.0 : 62.0;
    final pad = widget.compact ? 12.0 : 16.0;
    final secondary = SobranoType.caption.copyWith(
      fontFamily: 'Manrope',
      color: Colors.white,
      fontSize: 12,
      fontWeight: FontWeight.w500,
    );
    return Container(
      key: const ValueKey('result-audio-card'),
      padding: EdgeInsets.all(pad),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(28)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black, Color(0xff102f2b), Color(0xff4b8c80)],
          stops: [0, .45, 1],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox.square(
                dimension: widget.compact ? 40 : 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Audio',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              ResultShareButton(
                tooltip: 'Share audio',
                onPressed: widget.onShare,
              ),
            ],
          ),
          SizedBox(height: widget.compact ? 4 : 8),
          Row(
            children: [
              Text(
                _clock(Duration(milliseconds: position.round())),
                style: secondary,
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white38,
                    disabledActiveTrackColor: Colors.white54,
                    disabledInactiveTrackColor: Colors.white30,
                    thumbColor: Colors.white,
                    disabledThumbColor: Colors.white54,
                    overlayColor: Colors.transparent,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                      disabledThumbRadius: 5,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 13,
                    ),
                  ),
                  child: SizedBox(
                    height: 32,
                    child: Slider(
                      value: maximum > 0 ? position : 0,
                      max: maximum > 0 ? maximum : 1,
                      semanticFormatterCallback: (value) =>
                          '${(value / 1000).round()} seconds',
                      onChangeStart: canSeek
                          ? (value) => setState(() => _scrub = value)
                          : null,
                      onChanged: canSeek
                          ? (value) => setState(() => _scrub = value)
                          : null,
                      onChangeEnd: canSeek
                          ? (value) async {
                              await player.seek(
                                Duration(milliseconds: value.round()),
                              );
                              if (mounted) setState(() => _scrub = null);
                            }
                          : null,
                    ),
                  ),
                ),
              ),
              Text(
                duration == null
                    ? '–:––'
                    : '-${_clock(Duration(milliseconds: (maximum - position).round()))}',
                style: secondary,
              ),
            ],
          ),
          SizedBox(height: widget.compact ? 3 : 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _AudioControl(
                size: side,
                tooltip: 'Back 15 seconds',
                onPressed: canSeek
                    ? () => player.seekBy(const Duration(seconds: -15))
                    : null,
                icon: const Icon(Icons.fast_rewind_rounded, size: 25),
              ),
              SizedBox(width: widget.compact ? 20 : 28),
              _AudioControl(
                size: center,
                tooltip: player.playing ? 'Pause' : 'Play recording',
                onPressed:
                    (widget.available || player.playing) && !player.loading
                    ? player.toggle
                    : null,
                icon: AnimatedSwitcher(
                  duration: Pulse.time(context, Pulse.select),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: animation, child: child),
                  ),
                  child: player.loading
                      ? const SizedBox(
                          key: ValueKey('audio-loading'),
                          width: 23,
                          height: 23,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          player.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey(player.playing),
                          size: widget.compact ? 28 : 33,
                        ),
                ),
              ),
              SizedBox(width: widget.compact ? 20 : 28),
              _AudioControl(
                size: side,
                tooltip: 'Forward 15 seconds',
                onPressed: canSeek
                    ? () => player.seekBy(const Duration(seconds: 15))
                    : null,
                icon: const Icon(Icons.fast_forward_rounded, size: 25),
              ),
            ],
          ),
          if (player.errorMessage case final error? when notices == null)
            Semantics(liveRegion: true, child: Text(error, style: secondary)),
        ],
      ),
    );
  }
}

class _AudioControl extends StatelessWidget {
  const _AudioControl({
    required this.size,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
  });
  final double size;
  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: .26),
        disabledBackgroundColor: Colors.black12,
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white38,
        shape: const CircleBorder(),
        overlayColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        padding: EdgeInsets.zero,
      ),
      icon: icon,
    ),
  );
}

String _clock(Duration value) {
  final seconds = value.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
