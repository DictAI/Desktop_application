---
id: TASK-FE-005.03
plan: PLAN-FE-005
title: Auth UI and registration corrections
status: review
owner: /root
depends_on: []
scope:
  - lib/features/auth/presentation/login_screen.dart
  - lib/features/auth/presentation/auth_ui.dart
  - lib/features/auth/presentation/auth_notifier.dart
  - lib/features/auth/presentation/particle_logo.dart
  - test/features/auth/email_activation_screen_test.dart
  - test/features/auth/ios_login_layout_test.dart
planned_paths: []
---
## Goal
User-selected corrections to the existing auth implementation only. No deployment or changes to other screens.

## Acceptance criteria
- [x] Inline privacy link and no press backgrounds on the selected actions.
- [x] Faster, larger logo animation with coherent spatial motion; original geometry is untouched.
- [x] Handle server-confirmed conflict inline, clear it on edit, retain login navigation.
- [x] Reset pending registration directly using the existing cancellation capability and server quotas.
- [x] Black verification modal and requested capsule/button colors.
- [x] Targeted host runtime verification and independent review; native device visual proof remains outstanding.

## Verification
PASS: targeted Dart format and direct Dart analyze (17 informational lints; no errors or warnings).
PASS: native host flutter_tester frontend_server scratch runner, using the existing unit_test_assets; email_activation_screen_test, ios_login_layout_test and email_activation_notifier_test: 70 pass / 0 fail.
BLOCKED: standard Flutter CLI test runner cannot bind loopback socket within sandbox; SDK cache writes also restricted. No device build or runtime smoke.
Independent review and delta completed; see REVIEW-FE-005.03-01.

## Result
No other screens or native signing configuration changed. Native Apple button controls its font; Email text is visually matched without changing Apple's native control. Device visual evidence pending.
