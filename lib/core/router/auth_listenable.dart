import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/auth_notifier.dart';
import '../../shared/providers/providers.dart';
import '../../features/workspace/presentation/workspace_notifier.dart';

class AuthListenable extends ChangeNotifier {
  AuthListenable(Ref ref) {
    ref.listen<AuthState>(authNotifierProvider, (_, __) => notifyListeners());
    ref.listen(sessionNotifierProvider, (_, __) => notifyListeners());
    ref.listen(deletedWorkspaceIdsProvider, (_, __) => notifyListeners());
  }
}
