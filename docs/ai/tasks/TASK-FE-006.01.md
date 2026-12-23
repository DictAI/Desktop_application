---
id: TASK-FE-006.01
plan: PLAN-FE-006
title: Mobile header and persistent sliding tabs
status: review
owner: /root
depends_on: []
scope:
  - lib/core/shell/main_shell.dart
  - lib/core/shell/tab_transition.dart
  - lib/core/router/app_router.dart
  - test/core/router/ios_navigation_test.dart
  - test/features/results/ios_ready_notice_test.dart
  - test/features/auth/profile_test.dart
  - test/features/record/record_discard_test.dart
planned_paths:
  - lib/core/shell/tab_transition.dart
---
## Goal
Implement the selected shell changes only.
## Acceptance criteria
- Symmetric header margins; long names and safe areas.
- One moving capsule; horizontal labels and no ripple.
- Directional retained section transitions; route guard and deep links preserved.
- Targeted checks, capture and independent review.
## Verification
- PASS: targeted Dart format and analyze (no errors/warnings; SDK material migration informational lints).
- PASS: git diff --check.
- Host Flutter tester with FLUTTER_TEST=true, compiled against repository SDK and assets: 76/77 final combined suite including capture; one rapid-transition test observed the exact duration prior to settled status; test-only correction awaits pumpAndSettle. PASS: 13/13 navigation tests on rerun including long name at 320px, full viewport coverage, inactive branch offstage, route guard, deep links, logout, and one Results GET across tab revisits. All 64 other host checks and capture passed.
- NOT RUN: native simulator/device; CoreSimulatorService connection refused in sandbox. Capture consists of 125 actual Flutter widget frames at 30 fps, 390x844 logical with fixture data, SF system font loaded for host-only feature content, 780x1688 PNG/MOV/GIF.
- The referenced Library WebP could not be retrieved (native pixels unavailable; DNS failure on authorized transfer). The explicit textual specification was used.
## Result
Header root margins 16, compact profile, ellipsis. Single mint capsule with width/position tween and hard-edged monochrome foreground mask; 280ms eased directional movement, retained lazy StatefulShellRoute branches and offstage isolation. Existing feature code, auth, logo, backend and desktop sidebar design unchanged. Retaining Results detail can keep existing audio playing offstage until stopped/session change/new recording; no feature behavior code modified. Extremely rapid re-targeting of a partly occluded branch may change overlap paint order. Native device visual verification is pending. No commit/push/deploy. Independent review: REVIEW-FE-006.01-01. Captures stored in ../redesign/preview/navigation-final.
