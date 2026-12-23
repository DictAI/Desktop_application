---
id: TASK-FE-013.02
plan: PLAN-FE-013
title: Logo centre and header transition
status: review
owner: /root
depends_on: []
scope:
  - lib/features/auth/presentation/particle_logo.dart
  - lib/core/shell/main_shell.dart
  - test/features/auth/particle_logo_test.dart
  - test/core/router/ios_navigation_test.dart
planned_paths: []
---
## Acceptance criteria
Preserve authorization geometry and motion; exclude avatar and pencil throughout Profile cycle; synchronize header opacity with tab position and disable hidden actions.
## Verification
Flutter 3.50.1 / Dart 3.14 host: 114/115 checks PASS, one historical 401 navigation timeout reproduced against saved implementation. Dart analyzer: no errors/warnings, informational lints. Format verified for changed Dart files. iPhone 17 Pro iOS 26.1 simulator fixture: screenshots and full cycle video PASS. Logs, baseline, diff and captures: ../redesign/profile-preview-20261222.
## Result
Original authorization motion and 914 assembled strokes preserved; 241 Profile sample phases clear avatar and pencil. Shell opacity follows motion controller, cancellations and active state verified. Tab Bar and routes unchanged. Native video captured and decoded. Independent review /root/review_profile completed after fixes. Real user account restart and physical device smoke not exercised.
