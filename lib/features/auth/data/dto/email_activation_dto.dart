import 'login_response.dart';

/// Confidential registration-only capability, held in memory and sent unchanged.
final class EmailActivationChallenge {
  const EmailActivationChallenge({
    required this.registrationId,
    required this.registrationToken,
    required this.registrationExpiresAt,
    required this.registrationExpiresIn,
    required this.challengeId,
    required this.expiresIn,
    required this.resendAfter,
  });
  final String registrationId, registrationToken, challengeId;
  final DateTime registrationExpiresAt;
  final int registrationExpiresIn, expiresIn, resendAfter;

  factory EmailActivationChallenge.fromJson(Map<String, dynamic> json) {
    String reference(String name) {
      final value = json[name];
      if (value is! String || value.trim().isEmpty) {
        throw const FormatException('Invalid registration reference');
      }
      return value;
    }

    int seconds(String name) {
      final value = json[name];
      if (value is! int || value < 0 || value > 2147483647) {
        throw const FormatException('Invalid registration interval');
      }
      return value;
    }

    final rawDate = reference('registration_expires_at');
    if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(rawDate)) {
      throw const FormatException('Registration deadline requires a timezone');
    }
    final deadline = DateTime.tryParse(rawDate);
    if (deadline == null) {
      throw const FormatException('Invalid registration deadline');
    }
    return EmailActivationChallenge(
      registrationId: reference('registration_id'),
      registrationToken: reference('registration_token'),
      registrationExpiresAt: deadline.toUtc(),
      registrationExpiresIn: seconds('registration_expires_in'),
      challengeId: reference('challenge_id'),
      expiresIn: seconds('expires_in'),
      resendAfter: seconds('resend_after'),
    );
  }
}

final class RegistrationVerified {
  const RegistrationVerified(this.token);
  final String token;
  factory RegistrationVerified.fromJson(Map<String, dynamic> json) {
    if (json['status'] != 'verified' || json['token_type'] != 'Bearer') {
      throw const FormatException('Unconfirmed registration');
    }
    return RegistrationVerified(LoginResponse.fromJson(json).token);
  }
}
