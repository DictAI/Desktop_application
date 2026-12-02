final class AccountProfile {
  const AccountProfile({required this.userId, required this.email});

  final String userId;
  final String email;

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
    return AccountProfile(userId: id, email: email);
  }
}
