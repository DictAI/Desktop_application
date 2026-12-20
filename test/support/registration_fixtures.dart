import 'dart:convert';

Map<String, dynamic> registrationFixture({
  DateTime? clock,
  String id = 'attempt-a',
  String challengeId = 'challenge-a',
  int lifetime = 1800,
  int codeTtl = 600,
  int wait = 60,
  DateTime? deadline,
}) {
  final now = clock ?? DateTime.now().toUtc();
  return {
    'registration_id': id,
    'registration_token': 'fixture-capability-$id',
    'registration_expires_at':
        (deadline ?? now.add(Duration(seconds: lifetime)))
            .toUtc()
            .toIso8601String(),
    'registration_expires_in': lifetime,
    'challenge_id': challengeId,
    'expires_in': codeTtl,
    'resend_after': wait,
  };
}

String registrationJwt(DateTime clock, {String owner = 'fixture-owner'}) {
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256'})}.${encode({'iss': 'dictai-auth-v2', 'aud': 'dictai-user', 'user_id': owner, 'exp': clock.add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000})}.fixture';
}

Map<String, dynamic> verifiedFixture(DateTime clock) => {
  'status': 'verified',
  'token': registrationJwt(clock),
  'token_type': 'Bearer',
};
