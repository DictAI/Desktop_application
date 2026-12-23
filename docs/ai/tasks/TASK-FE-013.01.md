---
id: TASK-FE-013.01
plan: PLAN-FE-013
title: Profile composition and account dialogs
status: review
owner: /root
depends_on: []
scope:
  - lib/features/auth/presentation/profile_screen.dart
  - lib/core/theme/sobrano_controls.dart
  - test/features/auth/profile_test.dart
planned_paths: []
---
## Acceptance criteria
Black responsive page with matching heading, user avatar and name, email, password and account actions; server-backed updates and confirmation preserved.
## Verification
Flutter 3.50.1 / Dart 3.14 host: 114/115 checks PASS, one historical 401 navigation timeout reproduced against saved implementation. Dart analyzer: no errors/warnings, informational lints. Format verified for changed Dart files. iPhone 17 Pro iOS 26.1 simulator fixture: screenshots and full cycle video PASS. Logs, baseline, diff and captures: ../redesign/profile-preview-20261222.
## Result
Profile composition, account dialogs, server-backed name, avatar chooser/crop/confirm/remove, Apple password availability, password validation, logout and deletion flows passed scripted API/widget checks. Small/large text and long emails passed. Native modal screenshots captured. Independent review /root/review_profile completed after fixes. Real user account restart and physical device smoke not exercised.
