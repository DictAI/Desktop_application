---
id: TASK-FE-007.01
plan: PLAN-FE-007
title: Recording composition and continuous state transitions
status: review
owner: /root
depends_on: []
scope:
  - lib/features/record/presentation/record_screen.dart
  - lib/features/record/presentation/record_button.dart
  - lib/features/record/presentation/record_notifier.dart
  - test/features/record/ios_record_flow_test.dart
  - test/features/record/anonymous_flow_test.dart
  - test/features/record/record_screen_capture_test.dart
planned_paths:
  - test/features/record/record_screen_capture_test.dart
---
## Goal
Compact idle settings, exclusive four-way speech mode, existing workspace/import behavior and a single centered animated recording composition.
## Context
Explicit user selection 2026-12-22. Preserve finish confirmation and captured options. Snapshot ../redesign/backups/record-screen-before-20261222.
## Acceptance criteria
- [x] Four exclusive modes retain wire meaning and no duplicate Mixed control.
- [x] Workspace and import reachable; compact adaptive idle layout.
- [x] Host-tested continuous start/pause/resume/sending/return, timer and retry/permission handling.
- [x] Relevant host tests and independent review recorded; two baseline failures and native limits below.
## Implementation notes
Use state-driven reveal and layout, reduced-motion support. Keep the upload modal untouched.
## Verification
- PASS: targeted SDK `dart format --output=none --set-exit-if-changed` (7 files) and `git diff --check`.
- PASS (no errors/warnings): direct SDK `dart analyze` for the modified Dart/test files; six informational pre-existing Material SDK deprecations. Flutter CLI itself cannot write engine stamp outside workspace.
- Host Flutter engine runner (Dart frontend server + flutter_tester; fixture native capture/network boundaries): 122 passed / 2 failed across record-flow, navigation, discard/confirmation, anonymous/ordinary, recovery, workspace/profile-free and workspace UI tests. Failures: workspace_record_start_test.dart:299, :378. Isolated previous-snapshot run 11 passed / same 2 failed. No new failing tests.
- PASS: record_screen_capture_test.dart (full shell, actual widget render, simulated record state, active midpoint, frozen pause geometry, quick retarget, selected language/workspace preservation). 390×844 logical px, output 780×1688 PNG, 167 frames / 30 fps MOV.
- NOT RUN: actual iPhone microphone, permission and native interruptions, device Files/network, simulator build/install; CoreSimulator connection refused. Native movie frame decode unavailable under host sandbox; QuickTime metadata opened and source rendered frames verified; equivalent GIF decoded successfully (167 frames, sampled six frames at 780×1688).
## Result
One state-driven composition with settings reveal, timer tied to recording state, retained capture/guard/upload path and separate exclusive Auto/Mixed parameters. Visual files ../redesign/preview/record-final; restore patch ../redesign/backups/record-screen-before-20261222/restore-before.patch (git apply --check PASS). Code-only forward diff in reviews/DIFF-FE-007.01.patch. Independent review resolved all findings; no user acceptance yet.
