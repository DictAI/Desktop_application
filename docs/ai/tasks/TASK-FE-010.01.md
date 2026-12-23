---
id: TASK-FE-010.01
plan: PLAN-FE-010
title: Workspace detail redesign
status: review
owner: /root
depends_on: []
scope:
  - lib/features/workspace/presentation/workspace_detail_screen.dart
  - lib/features/workspace/presentation/workspace_focus_screen.dart
  - lib/features/workspace/presentation/workspaces_screen.dart
  - lib/core/theme/sobrano_controls.dart
  - lib/features/results/presentation/results_screen.dart
  - lib/features/results/presentation/recording_status_pill.dart
  - lib/core/router/app_router.dart
  - test/features/workspace/workspace_focus_test.dart
  - test/features/workspace/workspace_redesign_test.dart
  - test/features/results/ios_results_library_test.dart
planned_paths:
  - lib/features/workspace/presentation/workspace_focus_screen.dart
  - lib/features/results/presentation/recording_status_pill.dart
  - test/features/workspace/workspace_focus_test.dart
---
## Goal
Workspace focus information, members, modal actions, recording list / filter / stack.
## Context
User selected all requested changes. No backend modifications. Backup in ../redesign/workspace-detail-before-20261222.
## Acceptance criteria
- Owner-only rename and invite; accurate member data; no Retry/Withdraw controls.
- Date/status cards, existing filters; preserve workspace state on return.
- Shared filter appearance; unchanged other sections and result detail.
- Focused tests, review, captures if environment supports them.
## Implementation notes
Reuse focus dialogs, fields/buttons, avatar, API and notifiers. Use stack-based detail presentation.
## Verification
- PASS: Scoped SDK Dart format (10 files / 0 changes) and git diff --check.
- PASS: cached Dart analyzer, no errors/warnings; SDK Material/Cupertino deprecations and lint infos only. Standard Flutter wrapper blocked by SDK write restrictions.
- PASS: Flutter host engine runner with no real network (frontend_server_aot + flutter_tester), 120 tests / 0 failures, including workspace focus, main Results, gestures/tab, workspace CRUD/API/deletion, and design controls. Final session race guard: focused test rerun 1 PASS.
- PASS: focus fixture verifies fixed invite button, profile/owner data, rename, invitation validation/failure/duplicate protection/success, filter request, date statuses, Back + simulated iOS edge swipe, filter and scroll retention, status refresh and failed filter recovery, joined permission restrictions.
- PASS: captured real host Flutter widget PNGs at 390×844 logical / 780×1688 PNG, 240 frames muxed to 10s QuickTime; AVFoundation metadata confirms 780×1688, 24 fps and 1 video track. Native decoder unavailable under sandbox.
- NOT RUN: native iOS simulator/device, live backend mutation or delivery; simulator service connection refused.
## Result
Workspace focus redesigned for owner and joined member; shared date-filter button on Results with previous picker, result detail unchanged. Existing direct route retains legacy meeting-contact CRUD and New recording workflow. Joined card tap now opens detail; long press preserves leave confirmation. Backend untouched: membership POST 204 is privacy-preserving and may be a no-op; durable in-app rows are transactional, no async email/push notification or delivery retries exist. Accepted-member emails, accepted owner email, full roster for non-owner, and other users' recordings not returned by existing API. No fabricated data. User acceptance pending. Independent review recorded in REVIEW-FE-010.01-01. Backup and evidence in ../redesign/workspace-detail-before-20261222 and ../redesign/workspace-detail-preview. No commit/push/deploy.
