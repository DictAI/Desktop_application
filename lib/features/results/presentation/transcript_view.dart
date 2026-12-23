import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/sobrano.dart';
import '../data/dto/canonical_transcript_dto.dart';

typedef TranscriptLabel = ({
  String name,
  String? membership,
  String? participant,
});
typedef TranscriptEditTarget = ({
  String speakerId,
  int firstSegment,
  int lastSegment,
  String name,
});

/// A sliver for a validated canonical transcript. Only visible text is laid out;
/// the original DTO owns the text, including for very large single segments.
class TranscriptView extends StatefulWidget {
  const TranscriptView({
    super.key,
    required this.transcript,
    this.names = const {},
    this.segmentLabels = const {},
    this.edit,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final CanonicalTranscriptDto transcript;
  final Map<String, String> names;
  final Map<int, TranscriptLabel> segmentLabels;
  final ValueChanged<TranscriptEditTarget>? edit;
  final EdgeInsetsGeometry padding;

  /// A local layout bound, unrelated to the canonical artifact size limit.
  /// A boundary may move back one UTF-16 unit to retain a complete code point.
  static const textChunkLength = 4096;

  @override
  State<TranscriptView> createState() => _TranscriptViewState();
}

class _TranscriptViewState extends State<TranscriptView> {
  static const _palette = [
    Color(0xff183932),
    Color(0xff3d2c28),
    Color(0xff293347),
    Color(0xff3a2b3a),
    Color(0xff3e3826),
  ];

  Color _speakerColor(String id) {
    final ordinal = int.tryParse(id.substring('speaker_'.length)) ?? 1;
    if (ordinal <= _palette.length) return _palette[ordinal - 1];
    return HSLColor.fromAHSL(1, (ordinal * 137.508) % 360, .26, .18).toColor();
  }

  late Map<String, Color> _colors;
  late Map<String, String> _labels;
  late List<int> _rowStarts;
  late List<_SpeakerRun> _runs;
  late List<int> _textStarts;

  @override
  void initState() {
    super.initState();
    _indexTranscript();
  }

  @override
  void didUpdateWidget(covariant TranscriptView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.transcript, widget.transcript) ||
        !mapEquals(oldWidget.segmentLabels, widget.segmentLabels)) {
      _indexTranscript();
    }
  }

  void _indexTranscript() {
    final transcript = widget.transcript;
    _colors = {
      for (final speaker in transcript.speakers)
        speaker.speakerId: _speakerColor(speaker.speakerId),
      CanonicalTranscriptDto.unknownSpeaker: InkTone.surface,
    };
    _labels = {
      for (final speaker in transcript.speakers)
        speaker.speakerId: speaker.label,
      CanonicalTranscriptDto.unknownSpeaker:
          CanonicalTranscriptDto.unknownSpeaker,
    };
    final segments = transcript.segments;
    _runs = [];
    _textStarts = List<int>.filled(segments.length, 0);
    var previousMaxEnd = 0;
    for (var index = 0; index < segments.length; index++) {
      final segment = segments[index];
      // UNKNOWN is not a person identity: adjacent unknown voices may differ.
      final sameSpeaker =
          index > 0 &&
          segment.speakerId != CanonicalTranscriptDto.unknownSpeaker &&
          segment.speakerId == segments[index - 1].speakerId &&
          widget.segmentLabels[index] == widget.segmentLabels[index - 1];
      if (!sameSpeaker) {
        _runs.add(_SpeakerRun(index, segment.endUs));
      }
      final run = _runs.last;
      if (sameSpeaker) {
        _textStarts[index] = run.textLength + 1;
        run.textLength++;
      }
      run.lastSegment = index;
      run.textLength += segment.text.length;
      if (segment.endUs > run.endUs) run.endUs = segment.endUs;
      if (segment.startUs < previousMaxEnd) run.overlap = true;
      if (segment.endUs > previousMaxEnd) previousMaxEnd = segment.endUs;
    }
    _rowStarts = [0];
    for (final run in _runs) {
      _rowStarts.add(
        _rowStarts.last +
            (run.textLength + TranscriptView.textChunkLength - 1) ~/
                TranscriptView.textChunkLength,
      );
    }
  }

  int _runForRow(int row) {
    var low = 0;
    var high = _runs.length;
    while (low + 1 < high) {
      final middle = (low + high) ~/ 2;
      if (_rowStarts[middle] <= row) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  // Materialize only the requested visible chunk, never an entire speaker run.
  String _slice(_SpeakerRun run, int start, int end) {
    var low = run.firstSegment;
    var high = run.lastSegment + 1;
    while (low + 1 < high) {
      final middle = (low + high) ~/ 2;
      if (_textStarts[middle] <= start) {
        low = middle;
      } else {
        high = middle;
      }
    }
    final buffer = StringBuffer();
    var cursor = start;
    for (var index = low; index <= run.lastSegment && cursor < end; index++) {
      final text = widget.transcript.segments[index].text;
      final localStart = cursor - _textStarts[index];
      if (localStart < text.length) {
        final localEnd = (end - _textStarts[index]).clamp(0, text.length);
        buffer.write(text.substring(localStart, localEnd));
        cursor += localEnd - localStart;
      }
      if (cursor < end && index < run.lastSegment) {
        buffer.write(' ');
        cursor++;
      }
    }
    return buffer.toString();
  }

  int _boundary(_SpeakerRun run, int offset) {
    if (offset >= run.textLength) return run.textLength;
    if (offset > 0) {
      final pair = _slice(run, offset - 1, offset + 1);
      final previous = pair.codeUnitAt(0);
      final current = pair.codeUnitAt(1);
      if (previous >= 0xD800 &&
          previous <= 0xDBFF &&
          current >= 0xDC00 &&
          current <= 0xDFFF) {
        return offset - 1;
      }
    }
    return offset;
  }

  Widget _row(BuildContext context, int row) {
    final runIndex = _runForRow(row);
    final run = _runs[runIndex];
    final segmentIndex = run.firstSegment;
    final segment = widget.transcript.segments[segmentIndex];
    final chunk = row - _rowStarts[runIndex];
    final start = _boundary(run, chunk * TranscriptView.textChunkLength);
    final end = _boundary(run, (chunk + 1) * TranscriptView.textChunkLength);
    final label =
        widget.segmentLabels[segmentIndex]?.name ??
        widget.names[segment.speakerId] ??
        _labels[segment.speakerId]!;
    final identity = label == segment.speakerId
        ? label
        : '$label (${segment.speakerId})';
    final interval = '${_time(segment.startUs)} – ${_time(run.endUs)}';
    final overlap = run.overlap;
    final lastChunk = row + 1 == _rowStarts[runIndex + 1];
    return Container(
      key: ValueKey('transcript-row-$segmentIndex-$chunk'),
      margin: EdgeInsets.only(bottom: lastChunk ? 8 : 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _colors[segment.speakerId],
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(chunk == 0 ? 16 : 0),
          bottom: Radius.circular(lastChunk ? 16 : 0),
        ),
      ),
      child: Semantics(
        container: true,
        label:
            '$identity. $interval.'
            '${overlap ? ' Overlapping speech.' : ''}'
            '${chunk > 0 ? ' Continued.' : ''}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (chunk == 0)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth,
                            ),
                            child: Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            interval,
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 12,
                              color: Color(0xffc7c7cb),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.edit != null &&
                      segment.speakerId !=
                          CanonicalTranscriptDto.unknownSpeaker) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => widget.edit!((
                        speakerId: segment.speakerId,
                        firstSegment: run.firstSegment,
                        lastSegment: run.lastSegment,
                        name: label,
                      )),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white),
                        shape: const StadiumBorder(),
                        minimumSize: const Size(64, 32),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        splashFactory: NoSplash.splashFactory,
                        overlayColor: Colors.transparent,
                        textStyle: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('Rename'),
                    ),
                  ],
                ],
              ),
            if (chunk == 0 && overlap)
              const Text(
                'Overlapping speech',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12,
                  color: Color(0xffc7c7cb),
                ),
              ),
            if (chunk > 0)
              const Text(
                'Continued',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12,
                  color: Color(0xffc7c7cb),
                ),
              ),
            const SizedBox(height: 8),
            SelectableText(
              _slice(run, start, end),
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                height: 1.5,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: widget.padding,
    sliver: widget.transcript.speechState == CanonicalSpeechState.noSpeech
        ? const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No speech detected.'),
            ),
          )
        : SliverList.builder(
            itemCount: _rowStarts.last,
            itemBuilder: _row,
            addAutomaticKeepAlives: false,
          ),
  );
}

class _SpeakerRun {
  _SpeakerRun(this.firstSegment, this.endUs) : lastSegment = firstSegment;

  final int firstSegment;
  int lastSegment;
  int endUs;
  int textLength = 0;
  bool overlap = false;
}

// Truncate only the displayed time. Original offsets remain in the DTO.
String _time(int microseconds) {
  final seconds = microseconds ~/ Duration.microsecondsPerSecond;
  String padded(int n) => n.toString().padLeft(2, '0');
  return [
    if (seconds >= 3600) padded(seconds ~/ 3600),
    padded(seconds ~/ 60 % 60),
    padded(seconds % 60),
  ].join(':');
}
