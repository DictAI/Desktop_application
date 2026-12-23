---
id: TASK-FE-005.01
plan: PLAN-FE-005
title: Auth UI and verification
status: review
owner: /root
depends_on: []
scope:
  - lib/features/auth/presentation/login_screen.dart
  - lib/features/auth/presentation/email_activation_screen.dart
  - lib/features/auth/presentation/auth_notifier.dart
  - lib/features/auth/presentation/auth_ui.dart
  - lib/features/auth/presentation/particle_logo.dart
  - lib/core/router/app_router.dart
  - lib/core/router/auth_listenable.dart
  - assets/auth/sobrano-logo-transparent.svg
  - assets/auth/sobrano-particles-transparent.svg
  - lib/features/auth/presentation/particle_logo_data.dart
  - tools/import_particle_logo.py
  - test/core/router/ios_navigation_test.dart
  - test/features/auth/profile_test.dart
  - test/widget_test.dart
  - test/features/auth/ios_login_layout_test.dart
  - test/features/auth/email_activation_screen_test.dart
planned_paths:
  - lib/features/auth/presentation/auth_ui.dart
  - lib/features/auth/presentation/particle_logo.dart
  - lib/features/auth/presentation/particle_logo_data.dart
---
## Goal
Welcome and reusable email overlays, exact particle motion when SVG is available.
## Acceptance criteria
- [x] Registration, login, verification and error/cooldown behavior.
- [x] Responsive auth-only design, lifecycle and reduce-motion.
- [x] Targeted checks and independent review.
## Verification
PASS: macOS Flutter engine via frontend_server + flutter_tester (local scratch runner): email activation notifier 45/45, activation overlay 13/13, iOS auth layout 11/11, real App widget regression suite 6/6. Six PNG states, procedural cycle GIF recorded separately.
PASS: targeted Dart analysis (no errors; existing lint info).
BLOCKED: flutter build ios --simulator --debug --no-pub; SDK cache writes denied and CoreSimulator unavailable. Device keyboard/native Apple and frame rate not measured.
## Result
Auth-only implementation ready for user review, not accepted. SVG source count 914 lines and 8 logo paths; generated exact geometry. Review: REVIEW-FE-005.01-01. No deployment/commit.
