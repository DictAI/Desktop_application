class RegisterRequest {
  final String email;
  final String password, displayName;

  const RegisterRequest({
    this.displayName = "",
    required this.email,
    required this.password,
  });

  Map<String, dynamic> toJson() => {
    if (displayName.isNotEmpty) 'display_name': displayName,
    'email': email,
    'password': password,
  };
}
