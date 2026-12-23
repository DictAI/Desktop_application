---
id: TASK-FE-006.04
plan: PLAN-FE-006
title: Interactive branch swipe and filled mobile tab icons
status: review
owner: /root
depends_on: []
scope:
  - lib/core/shell/main_shell.dart
  - lib/core/shell/tab_transition.dart
  - lib/core/router/app_router.dart
  - test/core/router/ios_navigation_test.dart
planned_paths: []
---
## Goal
Retain GoRouter branch state and exit guards; coordinate content and indicator with a single fractional position. Use filled folder/person icons only in mobile tabs.
## Acceptance criteria
Interactive drag, cancel, tap, rapid changes, bounded motion, router exit guard, nested gestures/vertical scroll and system-edge gesture priority. Existing tab design and other screens unchanged.
## Verification
PASS Dart format and analysis; no errors/warnings, only pre-existing SDK informational lint. PASS git diff --check. PASS 83/83 host Flutter tests: navigation (20), record-discard, profile and result-ready-notice suites. Verified actual content/indicator geometry, color interpolation, cancellation (PointerCancelEvent and short release), bounds, both directions, rapid taps and consecutive swipes, guarded async refusal, lazy first-open preview, retained detail route, nested horizontal scroll and dismiss, vertical scroll, iOS edge exclusion, keyboard exclusion, filled icon endpoints. Initial attempt revealed Flutter accepted pointer cancel dispatches onEnd; fixed and reran. Independent review PASS. Native device/simulator not exercised.
## Result
GoRouter committed branch remains authoritative; one continuous TabMotionController controls viewport position, capsule and colors. Existing selected tab design unchanged; filled folder/person only on mobile. Horizontal gesture participates in normal gesture arena; reserve 24 logical px at either edge, disable during keyboard editing or deleting account, accept touch/stylus only. Very early drag during non-adjacent tap (>1 page from committed branch) does not capture gesture; adjacent rapid sequences supported. Nonadjacent taps now traverse the continuous ordered strip. GoRouter 13.2.5 lazily creates unvisited navigators: first swipe displays neutral loading indicator for incoming branch until router commit, avoiding preloading duplicate feature screens or bypassing guard. Previously visited branches follow finger with live retained state. Source snapshots in ../redesign/backups/tab-bar-vertical-v1. No commit/push/deploy; auth, logo, backend and feature contents unchanged.
