import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/dto/canonical_transcript_dto.dart';

/// A sliver for a validated canonical transcript. Only visible text is laid out;
/// the original DTO owns the text, including for very large single segments.
class TranscriptView extends StatefulWidget {
  const TranscriptView({
    super.key,
    required this.transcript,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final CanonicalTranscriptDto transcript;
  final EdgeInsetsGeometry padding;

  /// A local layout bound, unrelated to the canonical artifact size limit.
  /// A boundary may move back one UTF-16 unit to retain a complete code point.
  static const textChunkLength = 4096;

  @override
  State<TranscriptView> createState() => _TranscriptViewState();
}

class _TranscriptViewState extends State<TranscriptView> {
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
    if (!identical(oldWidget.transcript, widget.transcript)) {
      _indexTranscript();
    }
  }

  void _indexTranscript() {
    final transcript = widget.transcript;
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
          segment.speakerId == segments[index - 1].speakerId;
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
    final label = _labels[segment.speakerId]!;
    final identity = label == segment.speakerId
        ? label
        : '$label (${segment.speakerId})';
    final interval = '${_time(segment.startUs)} — ${_time(run.endUs)}';
    final overlap = run.overlap;
    final lastChunk = row + 1 == _rowStarts[runIndex + 1];
    return Container(
      key: ValueKey('transcript-row-$segmentIndex-$chunk'),
      margin: EdgeInsets.only(bottom: lastChunk ? 8 : 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF211E32),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(chunk == 0 ? 16 : 0),
          bottom: Radius.circular(lastChunk ? 16 : 0),
        ),
        border: Border.all(color: const Color(0x338F7CCC)),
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
            ExcludeSemantics(
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (chunk == 0)
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: const Color(0xFFD1C2FF),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (chunk == 0 && label != segment.speakerId)
                    Text(
                      segment.speakerId,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  if (chunk == 0)
                    Text(
                      interval,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  if (chunk == 0 && overlap)
                    Text(
                      'Overlapping speech',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  if (chunk > 0)
                    Text(
                      'Continued',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              _slice(run, start, end),
              style: const TextStyle(color: AppColors.textPrimary, height: 1.5),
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

// Integer microseconds stay exact all the way to the UI, including large
// offsets. Never round through double, fabricate zero, or infer word timing.
String _time(int microseconds) {
  final hours = microseconds ~/ 3600000000;
  final minutes = microseconds ~/ 60000000 % 60;
  final seconds = microseconds ~/ 1000000 % 60;
  final remainder = microseconds % 1000000;
  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}.'
      '${remainder.toString().padLeft(6, '0')}';
}
