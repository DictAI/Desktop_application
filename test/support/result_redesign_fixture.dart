import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';

const resultOwner = '11111111-1111-4111-8111-111111111111';
const resultAudio = '22222222-2222-4222-8222-222222222222';
const resultJob = '33333333-3333-4333-8333-333333333333';
const resultWorkspace = '44444444-4444-4444-8444-444444444444';
const resultMember = '55555555-5555-4555-8555-555555555555';
const resultSummary = '''Meeting overview

The product team reviewed the latest prototype and agreed on the priorities for the next sprint.

Key decisions
• Simplify onboarding and shorten the first recording flow.
• Keep the shared workspace structure and improve permissions.
• Review the accessibility of the mobile experience.

Next steps
Maya will prepare the revised experience. Daniel will validate the implementation and share the findings with the team.

Follow-up
Schedule a short review next week to confirm the revised prototype and the release checklist.''';

String resultFixtureToken() {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': resultOwner, 'exp': DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture';
}

/// The preview uses a quiet generated PCM tone with real duration and WAV validation.
Uint8List resultFixtureWav() {
  const sampleRate = 8000, seconds = 95;
  final bytes = Uint8List(44 + seconds * sampleRate * 2);
  final data = ByteData.sublistView(bytes);
  void tag(int offset, String value) =>
      bytes.setRange(offset, offset + 4, ascii.encode(value));
  tag(0, 'RIFF');
  data.setUint32(4, bytes.length - 8, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, bytes.length - 44, Endian.little);
  for (var i = 0; i < seconds * sampleRate; i++) {
    data.setInt16(
      44 + i * 2,
      (math.sin(2 * math.pi * 220 * i / sampleRate) * 100).round(),
      Endian.little,
    );
  }
  return bytes;
}

Map<String, dynamic> resultFixtureCanonical() => {
  'schema_version': 'dictai-transcript/v1',
  'recording_id': resultAudio,
  'job_id': resultJob,
  'processing_version': 'fixture-v1',
  'access': {'owner_user_id': resultOwner, 'workspace_id': resultWorkspace},
  'duration_us': 95000000,
  'speech_state': 'speech',
  'language': 'en',
  'engines': [
    {
      'role': 'combined',
      'name': 'fixture',
      'model': 'fixture',
      'revision': 'v1',
    },
  ],
  'speakers': [
    {'speaker_id': 'speaker_1', 'label': 'Speaker 1'},
    {'speaker_id': 'speaker_2', 'label': 'Speaker 2'},
    {'speaker_id': 'speaker_3', 'label': 'Speaker 3'},
  ],
  'segments': [
    for (final (start, end, speaker, text) in <(int, int, String, String)>[
      (
        0,
        9,
        'speaker_1',
        'Good morning, everyone. Let’s start with the latest feedback on the product.',
      ),
      (
        9,
        17,
        'speaker_1',
        'We need to make the first recording easier to complete.',
      ),
      (
        17,
        29,
        'speaker_2',
        'I agree. The prototype can be simplified without changing the existing recording workflow.',
      ),
      (
        29,
        42,
        'speaker_1',
        'Let’s focus on the onboarding and the workspace experience for the next sprint.',
      ),
      (
        42,
        55,
        'speaker_3',
        'I will review the accessibility details and test the interaction on smaller screens.',
      ),
      (
        55,
        68,
        'speaker_2',
        'We can share the revised design with the team before the end of the week.',
      ),
      (
        68,
        80,
        'speaker_1',
        'Great. Please keep track of the feedback and update our next steps.',
      ),
      (
        80,
        95,
        'speaker_3',
        'I will prepare a checklist for the follow-up review and send it to the team.',
      ),
    ])
      {
        'start_us': start * 1000000,
        'end_us': end * 1000000,
        'speaker_id': speaker,
        'text': text,
        'confidence': null,
        'language': 'en',
        'word_timing': 'unavailable',
        'words': [],
      },
  ],
};

class ResultRedesignTransport implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final speakers = <String, Map<String, Object?>>{};
  final segments = <String, Map<String, Object?>>{};
  int revision = 0;
  bool failNextRename = false, legacy = false;
  late final Uint8List wav = resultFixtureWav();
  Map<String, Object?> status() => {
    'job_id': resultJob,
    'processing_version': 'fixture-v1',
    'workspace_id': resultWorkspace,
    'job_status': 'completed',
    'transcript_status': 'ready',
    'summary_status': 'ready',
    'summary_error': null,
  };
  ResponseBody reply(
    int status,
    Object body, {
    String contentType = 'application/json',
  }) => body is Uint8List
      ? ResponseBody.fromBytes(
          body,
          status,
          headers: {
            Headers.contentTypeHeader: [contentType],
            Headers.contentLengthHeader: ['${body.length}'],
          },
        )
      : ResponseBody.fromString(
          contentType == 'application/json'
              ? jsonEncode(body)
              : body.toString(),
          status,
          headers: {
            Headers.contentTypeHeader: [contentType],
          },
        );
  String renderTranscript() => (resultFixtureCanonical()['segments'] as List)
      .indexed
      .map((entry) {
        final (index, segment) = entry;
        final id = segment['speaker_id'] as String;
        final label =
            segments['$index']?['display_name'] ??
            speakers[id]?['display_name'] ??
            'Speaker ${id.split('_').last}';
        return '$label\n${segment['text']}';
      })
      .join('\n\n');

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.method == 'PUT' && options.path.endsWith('/speakers')) {
      if (failNextRename) {
        failNextRename = false;
        return reply(503, {'error': 'unavailable'});
      }
      final body = Map<String, dynamic>.from(options.data as Map);
      final segmentScope = body['scope'] == 'segments';
      final id =
          (segmentScope ? body['segment_speaker_id'] : body['speaker_id'])
              as String;
      if ((speakers[id]?['revision'] ?? 0) != body['revision'])
        return reply(409, {});
      final name = body['membership_id'] == resultMember
          ? 'Maya Chen'
          : body['display_name'] as String;
      Map<String, Object?> label() => {
        'display_name': name,
        'membership_id': body['membership_id'],
        'participant_id': null,
        'revision': ++revision,
      };
      if (segmentScope) {
        final values = body['segments'] as List;
        for (final segment in values) {
          if ((segments['${segment['index']}']?['revision'] ?? 0) !=
              segment['revision'])
            return reply(409, {});
        }
        for (final segment in values) {
          segments['${segment['index']}'] = label();
        }
      } else {
        speakers[id] = label();
        final data = resultFixtureCanonical()['segments'] as List;
        segments.removeWhere(
          (index, _) => data[int.parse(index)]['speaker_id'] == id,
        );
      }
      return reply(200, {'revision': revision});
    }
    if (options.method != 'GET')
      throw StateError('Unexpected ${options.method}');
    if (options.path.endsWith('/original'))
      return reply(200, wav, contentType: 'audio/wav');
    if (options.path.endsWith('/documents/summary.txt'))
      return reply(200, resultSummary, contentType: 'text/plain');
    if (options.path.endsWith('/documents/transcript-current.txt'))
      return reply(200, renderTranscript(), contentType: 'text/plain');
    if (options.path.endsWith('/speech-status')) return reply(200, status());
    if (options.path.endsWith('/structured'))
      return reply(200, resultFixtureCanonical());
    if (options.path.endsWith('/speakers'))
      return reply(
        200,
        legacy ? speakers : {'speakers': speakers, 'segments': segments},
      );
    return reply(200, switch (options.path) {
      '/auth/me' => {
        'user_id': resultOwner,
        'email': 'alex@example.invalid',
        'display_name': 'Alex Miller',
      },
      '/workspaces/membership/inbox' => [
        {
          'id': resultMember,
          'workspace_id': resultWorkspace,
          'workspace_name': 'Product & Design',
          'display_name': 'Maya Chen',
          'role': 'member',
        },
        {
          'id': '66666666-6666-4666-8666-666666666666',
          'workspace_id': resultWorkspace,
          'workspace_name': 'Product & Design',
          'display_name': 'Daniel Ross',
          'role': 'member',
        },
      ],
      '/workspaces/' => {
        'data': [
          {
            'workspace_id': resultWorkspace,
            'owner_user_id': resultOwner,
            'name': 'Product & Design',
            'created_at': '2026-12-01T10:00:00Z',
          },
        ],
        'pagination': {'page': 1, 'limit': 20, 'total': 1, 'total_pages': 1},
      },
      '/meetings/results' => {
        'data': [
          {
            'result_id': resultJob,
            'audio_id': resultAudio,
            'workspace_id': resultWorkspace,
            'workspace_name': 'Product & Design',
            'upload_user_id': resultOwner,
            'summary_url': '',
            'transcript_url': '',
            'status': 'done',
            'created_at': '2026-12-20T14:00:00Z',
          },
        ],
        'pagination': {'page': 1, 'limit': 20, 'total': 1, 'total_pages': 1},
      },
      _ => throw StateError('Unexpected path ${options.path}'),
    });
  }

  @override
  void close({bool force = false}) {}
}
