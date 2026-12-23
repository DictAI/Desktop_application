import 'dart:convert';
import 'dart:typed_data';

final class AccountProfile {
  const AccountProfile({
    required this.userId,
    required this.email,
    this.avatar,
    this.hasPassword = true,
    this.displayName = "",
  });

  final bool hasPassword;
  final Uint8List? avatar;
  final String userId;
  final String email, displayName;
  String get label =>
      displayName.isEmpty ? email.split('@').first : displayName;

  factory AccountProfile.fromJson(Map<String, dynamic> json) {
    final id = json['user_id'];
    final email = json['email'];
    if (id is! String ||
        !RegExp(
          r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
        ).hasMatch(id) ||
        email is! String ||
        email.trim().isEmpty) {
      throw const FormatException('Invalid account profile');
    }
    return AccountProfile(
      userId: id,
      hasPassword: json['has_password'] != false,
      avatar: json['avatar_png'] == null
          ? null
          : base64Decode(json['avatar_png'] as String),
      email: email,
      displayName: (json["display_name"] as String?)?.trim() ?? "",
    );
  }
}
