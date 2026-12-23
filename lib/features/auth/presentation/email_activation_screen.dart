import 'package:flutter/material.dart';
import 'login_screen.dart';

/// Legacy deep link shares the welcome experience and its overlay.
class EmailActivationScreen extends StatelessWidget {
  const EmailActivationScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const LoginScreen(initialVerification: true);
}
