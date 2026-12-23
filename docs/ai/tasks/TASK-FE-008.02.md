---
id: TASK-FE-008.02
plan: PLAN-FE-008
title: Workspaces two-sided interactive swipe actions and verification
status: review
owner: /root
depends_on: [TASK-FE-008.01]
scope:
  - lib/features/workspace/presentation/workspaces_screen.dart
  - test/features/workspace/workspace_crud_widget_test.dart
  - test/features/workspace/ios_workspace_test.dart
  - test/features/workspace/deletion_pending_test.dart
  - test/features/workspace/workspace_api_test.dart
planned_paths:
  - test/features/workspace/workspace_redesign_test.dart
---
## Goal
One open card at a time, interactive partial/full swipes, owner-only actions and safe confirmation, animated confirmed deletion, retained scroll and normal shell navigation.
## Acceptance criteria
- Partial gesture settles open and can be tapped, reversed or closed by other interactions.
- Full swipe opens the existing action dialog. Unchanged rename is a no-op; delete must be confirmed and retains rows on failure.
- Descendant horizontal recognizer wins over the shell, vertical scrolling and edge gestures remain available.
- Verify with existing and focused regression tests, independent review and screenshot/video.
## Verification
- PASS: 108 focused Flutter host checks (`frontend_server_aot.dart.snapshot` + `flutter_tester`, cwd frontend, isolated locked dependency cache). Includes actual shell gesture arena, fixed header, retained scroll, CRUD, member bytes/initials and conditional retry, recording screen and component regressions.
- PASS: Dart format, focused diff --check, Dart static analysis (no errors or warnings; existing SDK/style infos) and independent review.
- PASS: native iOS 26.1 simulator, iPhone 17 Pro, isolated preview bundle with actual app UI and fixture network. Screenshot 1206×2622, 10.445-second H.264 recording, both partial swipes, full delete, cancellation and confirmed deletion.
- NOT RUN: real production API/account or physical iPhone.
## Result
Local backup `../redesign/workspaces-before-20261222/`; simulator evidence `../redesign/workspaces-redesign-20261222/`; scoped delta `docs/ai/reviews/DIFF-FE-008.01.patch`. All management remains based on verified owner identity and existing server checks. No commit/push/deploy or user acceptance yet.
