---
id: TASK-FE-011.01
plan: PLAN-FE-011
title: Results redesign and shared workspace picker
status: review
owner: /root
depends_on: []
scope:
  - lib/features/results/presentation/results_screen.dart
  - lib/features/results/presentation/results_notifier.dart
  - lib/features/results/presentation/recording_card.dart
  - lib/features/record/presentation/record_screen.dart
  - lib/features/workspace/presentation/workspace_picker.dart
  - lib/features/workspace/presentation/workspace_focus_screen.dart
  - lib/features/workspace/presentation/workspaces_screen.dart
  - lib/core/theme/swipe_action_card.dart
  - test/features/results/ios_results_library_test.dart
  - test/features/results/results_redesign_test.dart
planned_paths:
  - lib/features/results/presentation/recording_card.dart
  - lib/features/workspace/presentation/workspace_picker.dart
  - lib/core/theme/swipe_action_card.dart
  - test/features/results/results_redesign_test.dart
---
## Goal
Match Workspaces header, reuse date/status/card design, fixed picker chrome and swipe actions, retain filters and scroll.
## Context
User selected all requested changes; backup ../redesign/results-before-20261222. Backend untouched.
## Acceptance criteria
Both picker modes; confirm/reset/cancel; filters independent; fixed header/footer; swipe partial/full and action confirmation; existing detail navigation.
## Verification
- PASS: Scoped Dart analyzer no errors/warnings, only existing SDK deprecations/lint infos; Dart format and git diff --check.
- PASS: 120/120 host Flutter regressions (Results including draft recovery, workspace focus and CRUD, tab/navigation and design).
- PASS: 1/1 actual shell integration with fixture data: fixed header and picker chrome, scroll, no search matches, keyboard inset, confirmation vs draft selection, independent date/reset, partial/full swipe, action confirmation/cancellation, real fixture PATCH/DELETE, route Back and simulated iOS edge swipe, filter and current scroll offset across tab/route, session invalidation.
- PASS: real host widget captures at 390×844 logical, 780×1688 PNG, fixture data.
- NOT RUN: native iOS simulator/device, live backend mutation; CoreSimulatorService connection refused.
## Result
Shared WorkspacePicker, RecordingCard, SwipeActionCard. Existing Workspaces appearance and focus navigation retained; Results displays only requested two lines (recording title stays in rename/detail and semantics). Existing main label “Use personal space” retained per preserve-only layout requirement. Results supports Personal workspace and existing owned workspace filter scope; backend unchanged. User acceptance pending. Backup ../redesign/results-before-20261222; evidence ../redesign/results-preview. No commit/push/deploy.

Visual evidence: five inspected PNGs; 243 verified embedded JPEG frames in 10.125 s QuickTime MOV at 24 FPS/780×1688. AVFoundation recognized container/track/metadata but sandbox-native playback decoding unavailable (sysctl permission). Tested source frames and movie structure. No real device playback claimed.
