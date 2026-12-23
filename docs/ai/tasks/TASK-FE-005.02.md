---
id: TASK-FE-005.02
plan: PLAN-FE-005
title: Native Apple sign in
status: review
owner: /root
depends_on: []
scope:
  - ios/Runner/AppDelegate.swift
  - ios/Runner/Apple.entitlements
  - ios/Runner.xcodeproj/project.pbxproj
  - lib/features/auth/data/auth_api.dart
  - lib/features/auth/presentation/auth_notifier.dart
  - lib/core/network/auth_interceptor.dart
planned_paths: []
---
## Goal
Native Apple flow and secure session with existing backend.
## Acceptance criteria
- [x] Apple sign-in and cancellation integrate with auth state.
- [x] Correct signing capability and configuration.
- [ ] Narrow verification and independent review.
## Verification
PASS: Dart analysis, Swift parser, entitlement/project plist lint. BLOCKED: iOS build and real Apple sign-in (SDK permission, signing/provisioning and server configuration required). Independent review completed, device validation pending.
## Result
Native button, challenge, credentials and cancellation integrated. Setup: redesign/documentation/APPLE_SIGN_IN_SETUP.md. Not accepted.
