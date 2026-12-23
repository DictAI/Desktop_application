import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/auth_notifier.dart';
import '../../shared/providers/providers.dart';
import '../../features/workspace/presentation/workspace_notifier.dart';

class AuthListenable extends ChangeNotifier {
  AuthListenable(Ref ref) {
    Timer? verifiedTransition;
    ref.onDispose(() => verifiedTransition?.cancel());
    ref.listen<AuthState>(authNotifierProvider, (_, next) {
      verifiedTransition?.cancel();
      if (next.phase == ActivationPhase.verified) {
        // Allow the auth overlay's exit animation before redirecting.
        verifiedTransition = Timer(
          const Duration(milliseconds: 350),
          notifyListeners,
        );
      } else {
        notifyListeners();
      }
    });
    ref.listen(sessionNotifierProvider, (_, __) => notifyListeners());
    ref.listen(deletedWorkspaceIdsProvider, (_, __) => notifyListeners());
  }
}
